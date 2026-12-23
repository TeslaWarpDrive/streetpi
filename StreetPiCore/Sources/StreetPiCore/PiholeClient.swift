import Foundation

/// Cloudflare Access, or the gate behind it, refused the login probe.
/// This is not a missing ad blocker. Callers should show `message`.
public enum AwayKeyProblem: Error, Sendable, Equatable, LocalizedError {
    case rejected

    public var message: String {
        switch self {
        case .rejected:
            "Away key was rejected – replace it in Settings"
        }
    }

    public var errorDescription: String? { message }
}

/// Remembers the session id so the next call, and the next client, can reuse it.
public protocol FTLSessionStoring: Sendable {
    func loadSID() -> String?
    func saveSID(_ sid: String)
    func clearSID()
}

public actor PiholeClient {
    private let transport: any PiholeTransport
    private let password: @Sendable () -> String
    private let now: @Sendable () -> Date
    private let sessions: (any FTLSessionStoring)?
    private var session: SID?
    private var pendingLogin: Task<SID, any Error>?

    public init(
        transport: any PiholeTransport,
        password: @escaping @Sendable () -> String,
        now: @escaping @Sendable () -> Date = { Date() },
        sessions: (any FTLSessionStoring)? = nil
    ) {
        self.transport = transport
        self.password = password
        self.now = now
        self.sessions = sessions
    }

    public func pause(seconds: Int) async throws -> DNSBlocking {
        guard let request = PiholeWrites.pause(seconds: seconds) else {
            throw PiholeProblem.invalidPause
        }
        let response = try await perform(request)
        return try PiholeDecode.blocking(from: response.body)
    }

    public func resume() async throws -> DNSBlocking {
        let response = try await perform(PiholeWrites.resume())
        return try PiholeDecode.blocking(from: response.body)
    }

    public func block(domain: String) async throws -> String {
        guard let request = PiholeWrites.block(domain: domain) else {
            throw PiholeProblem.invalidDomain
        }
        let response = try await perform(request, badRequest: .invalidDomain)
        let sent = DomainName.normalized(domain) ?? domain
        return try PiholeDecode.acceptedDomain(from: response.body, sent: sent)
    }

    public func allow(domain: String) async throws -> String {
        guard let request = PiholeWrites.allow(domain: domain) else {
            throw PiholeProblem.invalidDomain
        }
        let response = try await perform(request, badRequest: .invalidDomain)
        let sent = DomainName.normalized(domain) ?? domain
        return try PiholeDecode.acceptedDomain(from: response.body, sent: sent)
    }

    public func updateGravity() async throws -> GravityReport {
        let response = try await perform(PiholeWrites.gravity())
        return try PiholeDecode.gravity(from: response.body)
    }

    public func blocking() async throws -> DNSBlocking {
        let data = try await get("/api/dns/blocking")
        return try PiholeDecode.blocking(from: data, now: now())
    }

    func hasEnabledExactRule(_ name: String, denied: Bool) async throws -> Bool {
        let type = denied ? "deny" : "allow"
        let data = try await get("/api/domains/\(type)/exact")
        let rules = try JSONDecoder().decode(RuleList.self, from: data)
        return rules.domains.contains { rule in
            rule.enabled && (rule.kind ?? "exact") == "exact" && (rule.type ?? type) == type
                && (DomainName.normalized(rule.domain) == name || rule.unicode.flatMap(DomainName.normalized) == name)
        }
    }

    /// No password and no session id. A 200 with `dns: true` means the ad blocker is there.
    /// A 403 on this probe is the edge rejecting the away key. Other failures stay `notSetUp`.
    public func reachability() async throws -> PiholeLoginState {
        let response = try await sendPlain(
            PiholeRequest(method: "GET", path: "/api/info/login", headers: [:], body: nil)
        )
        if response.status == 403 {
            throw AwayKeyProblem.rejected
        }
        guard (200...299).contains(response.status) else { throw PiholeProblem.notSetUp }
        switch PiholeDecode.loginProbe(from: response.body) {
        case .answering:
            return .answering
        case .dnsOff:
            return .dnsOff
        case .notThisService:
            throw PiholeProblem.notSetUp
        }
    }

    public func summary() async throws -> DNSSummary {
        try PiholeDecode.summary(from: try await get("/api/stats/summary"))
    }

    public func summaryFacts() async throws -> PiholeSummaryFacts {
        try PiholeDecode.summaryFacts(from: try await get("/api/stats/summary"))
    }

    public func gravityMark() async throws -> GravityMark {
        try GravityMark.decode(from: try await get("/api/stats/summary"))
    }

    public func history(ending: Date) async throws -> [DayChartSample] {
        let until = Int(ending.timeIntervalSince1970)
        let from = until - 86_400
        let path = "/api/history?from=\(from)&until=\(until)"
        return try PiholeDecode.history(from: try await get(path), ending: ending)
    }

    public func topDomains() async throws -> [DNSCount] {
        try await topDomains(blocked: false)
    }

    public func topDomains(blocked: Bool) async throws -> [DNSCount] {
        let path = blocked
            ? "/api/stats/top_domains?blocked=true&count=10"
            : "/api/stats/top_domains?count=10"
        return try PiholeDecode.namedCounts(
            from: try await get(path),
            listKey: "domains",
            nameKey: "domain"
        )
    }

    public func topClients() async throws -> [DNSCount] {
        try PiholeDecode.namedCounts(
            from: try await get("/api/stats/top_clients?count=10"),
            listKey: "clients",
            nameKey: "name",
            fallbackNameKey: "ip"
        )
    }

    public func queries() async throws -> [DNSQuery] {
        try PiholeDecode.queries(from: try await get("/api/queries?length=50"))
    }

    public func domains() async throws -> [NamedRow] {
        let rules = try await domainRules()
        return rules.map(\.row)
    }

    public func domainRules() async throws -> [DNSDomainRule] {
        let denied = try PiholeDecode.domainRules(from: try await get("/api/domains/deny"), denied: true)
        let allowed = try PiholeDecode.domainRules(from: try await get("/api/domains/allow"), denied: false)
        return denied + allowed
    }

    public func exactRule(named: String, denied: Bool) async throws -> DNSDomainRule? {
        try await domainRule(named: named, denied: denied, exact: true)
    }

    public func domainRule(
        named: String, denied: Bool, exact: Bool, forEdit: Bool = false
    ) async throws -> DNSDomainRule? {
        guard let path = PiholeHomeWrites.readRule(named: named, denied: denied, exact: exact) else {
            throw PiholeProblem.invalidDomain
        }
        let response = try await perform(
            PiholeRequest(method: "GET", path: path, headers: [:], body: nil),
            missingOK: true
        )
        if response.status == 404 { return nil }
        guard let rule = try PiholeDecode.exactRule(from: response.body, denied: denied, forEdit: forEdit) else {
            return nil
        }
        guard PiholeHomeWrites.readRule(named: rule.name, denied: rule.denied, exact: rule.exact) == path else {
            throw PiholeProblem.notUnderstood
        }
        return rule
    }

    public func queryLogging() async throws -> Bool {
        try PiholeDecode.queryLogging(from: try await get("/api/config/dns/queryLogging"))
    }

    /// Newest lookups. The caller polls this and folds the rows into `LiveLogFeed`.
    public func liveQueries() async throws -> [DNSQuery] {
        let rows = try PiholeDecode.queries(from: try await get("/api/queries?length=40"))
        return rows.sorted { $0.at > $1.at }
    }

    /// Dnsmasq text log. Pass the previous `nextID` to read only the new lines.
    public func textLog(after nextID: Int?) async throws -> TextLogPage {
        let path = nextID.map { "/api/logs/dnsmasq?nextID=\($0)" } ?? "/api/logs/dnsmasq"
        return try PiholeDecode.textLog(from: try await get(path))
    }

    /// Metrics clients are devices making lookups. /api/clients contains rule assignments instead.
    public func activeClients(count: Int) async throws -> [NamedRow] {
        try PiholeDecode.activeClients(from: try await get("/api/stats/top_clients?count=\(max(1, count))"))
    }

    public func clients() async throws -> [NamedRow] {
        try PiholeDecode.clients(from: try await get("/api/clients"))
    }

    public func clientRecords() async throws -> [DNSClientRecord] {
        try PiholeDecode.clientRecords(from: try await get("/api/clients"))
    }

    public func groups() async throws -> [NamedRow] {
        try PiholeDecode.groups(from: try await get("/api/groups"))
    }

    public func groupRecords() async throws -> [DNSGroupRecord] {
        try PiholeDecode.groupRecords(from: try await get("/api/groups"))
    }

    public func lists() async throws -> [DNSListRow] {
        try PiholeDecode.lists(from: try await get("/api/lists"))
    }

    // Display rows have fallback names and states. A write needs the actual fields from Pi-hole.
    func managedLists() async throws -> [ManagedList] {
        struct Reply: Decodable { let lists: [ManagedList] }
        return try await managementRead("/api/lists", as: Reply.self).lists
    }

    func managedGroups() async throws -> [ManagedGroup] {
        struct Reply: Decodable { let groups: [ManagedGroup] }
        return try await managementRead("/api/groups", as: Reply.self).groups
    }

    func managedClients() async throws -> [ManagedClient] {
        struct Reply: Decodable { let clients: [ManagedClient] }
        return try await managementRead("/api/clients", as: Reply.self).clients
    }

    private func managementRead<Value: Decodable>(_ path: String, as type: Value.Type) async throws -> Value {
        let data = try await get(path)
        guard let value = try? JSONDecoder().decode(type, from: data) else { throw PiholeProblem.notUnderstood }
        return value
    }

    public func hosts() async throws -> [NamedRow] {
        try PiholeDecode.hosts(from: try await get("/api/config/dns/hosts"))
    }

    public func hostLines() async throws -> [String] {
        try PiholeDecode.hostLines(from: try await get("/api/config/dns/hosts"))
    }

    public func hostRecords() async throws -> [DNSHostRecord] {
        try PiholeDecode.hostRecords(from: try await get("/api/config/dns/hosts"))
    }

    public func cnames() async throws -> [NamedRow] {
        try PiholeDecode.cnames(from: try await get("/api/config/dns/cnameRecords"))
    }

    public func cnameLines() async throws -> [String] {
        try PiholeDecode.cnameLines(from: try await get("/api/config/dns/cnameRecords"))
    }

    public func cnameRecords() async throws -> [DNSCnameRecord] {
        try PiholeDecode.cnameRecords(from: try await get("/api/config/dns/cnameRecords"))
    }

    public func appSudo() async throws -> Bool? {
        PiholeDecode.appSudo(from: try await get("/api/config"))
    }

    public func sendHome(_ request: PiholeRequest) async throws {
        _ = try await perform(request, badRequest: .notUnderstood, missingOK: request.method == "DELETE")
    }

    /// Reuse a session id this phone already holds. A 401 still signs in again.
    public func restoreSession(id: String, expiresAt: Date) {
        guard session == nil else { return }
        let trimmed = id.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.isEmpty == false else { return }
        session = SID(value: trimmed, expiresAt: expiresAt)
    }

    public func signOut() async {
        if session == nil, let stored = sessions?.loadSID(), !stored.isEmpty {
            session = SID(value: stored, expiresAt: now())
        }
        // A sign-in still on the wire finishes its own call but is not kept.
        pendingLogin = nil
        guard let current = session else {
            sessions?.clearSID()
            return
        }
        session = nil
        sessions?.clearSID()
        let request = PiholeRequest(
            method: "DELETE",
            path: "/api/auth",
            headers: [FTLSessionPolicy.sidHeader: current.value],
            body: nil
        )
        _ = try? await transport.send(request)
    }

    /// The away gravity deadline also bounds a sign-in that a summary request is awaiting.
    public func cancelPendingAuthentication() {
        pendingLogin?.cancel()
    }

    public func appDidEnterBackground() async {
        await signOut()
    }

    private func get(_ path: String) async throws -> Data {
        let response = try await perform(PiholeRequest(method: "GET", path: path, headers: [:], body: nil))
        return response.body
    }

    private func sendPlain(_ request: PiholeRequest) async throws -> PiholeResponse {
        do {
            let response = try await transport.send(request)
            guard response.status != 401 else { throw PiholeProblem.notSetUp }
            return response
        } catch let problem as PiholeProblem {
            throw problem
        } catch {
            throw PiholeProblem.offline
        }
    }

    /// A 401 on a read or write means the session id went stale, not the password. Pi-hole drops
    /// sessions on its own, and a sign-out from the background can land while a call is in flight.
    /// So the client signs in again with the saved password and retries. Only a 401 from the
    /// sign-in itself becomes `needsSignIn`.
    private func perform(
        _ request: PiholeRequest,
        badRequest: PiholeProblem = .notUnderstood,
        missingOK: Bool = false
    ) async throws -> PiholeResponse {
        var sid = try await validSID()
        var response = try await send(request, sid: sid)
        var renewals = 0
        while response.status == 401, renewals < Self.maximumRenewals {
            renewals += 1
            sid = try await renewedSID(rejecting: sid)
            response = try await send(request, sid: sid)
        }
        if response.status == 401 {
            // The password worked and the Pi still turned the new session away. Try again later.
            throw PiholeProblem.offline
        }
        try accept(response, badRequest: badRequest, missingOK: missingOK)
        return response
    }

    private static let maximumRenewals = 2

    private func send(_ request: PiholeRequest, sid: String) async throws -> PiholeResponse {
        var headers = request.headers
        headers[FTLSessionPolicy.sidHeader] = sid
        let authed = PiholeRequest(
            method: request.method,
            path: request.path,
            headers: headers,
            body: request.body,
            timeout: request.timeout
        )
        do {
            return try await transport.send(authed)
        } catch let problem as PiholeProblem {
            throw problem
        } catch {
            throw PiholeProblem.offline
        }
    }

    private func validSID() async throws -> String {
        if let session, session.expiresAt > now() {
            return session.value
        }
        if session == nil, let stored = sessions?.loadSID(), !stored.isEmpty {
            session = SID(
                value: stored,
                expiresAt: now().addingTimeInterval(TimeInterval(FTLSessionPolicy.validitySeconds))
            )
            return stored
        }
        return try await signIn()
    }

    /// Another call may already have replaced the rejected id. Reuse that one instead of
    /// opening yet another session on the Pi.
    private func renewedSID(rejecting rejected: String) async throws -> String {
        if let session, session.value != rejected, session.expiresAt > now() {
            return session.value
        }
        if session?.value == rejected {
            session = nil
        }
        if sessions?.loadSID() == rejected {
            sessions?.clearSID()
        }
        return try await signIn()
    }

    /// One sign-in at a time. Calls that arrive while it runs wait for the same session.
    private func signIn() async throws -> String {
        let login: Task<SID, any Error>
        if let pendingLogin {
            login = pendingLogin
        } else {
            login = Task { try await self.authenticate() }
            pendingLogin = login
        }
        do {
            let fresh = try await login.value
            if pendingLogin == login {
                pendingLogin = nil
                session = fresh
                sessions?.saveSID(fresh.value)
            }
            return fresh.value
        } catch {
            if pendingLogin == login {
                pendingLogin = nil
            }
            throw error
        }
    }

    private func authenticate() async throws -> SID {
        let secret = password()
        guard !secret.isEmpty else { throw PiholeProblem.needsPassword }
        let body = try JSONEncoder().encode(AuthRequest(password: secret))
        let request = PiholeRequest(method: "POST", path: "/api/auth", headers: [:], body: body)
        let response: PiholeResponse
        do {
            response = try await transport.send(request)
        } catch let problem as PiholeProblem {
            throw problem
        } catch {
            throw PiholeProblem.offline
        }
        if response.status == 401 { throw PiholeProblem.needsSignIn }
        if response.status == 403 { throw PiholeProblem.refused }
        guard (200...299).contains(response.status) else { throw PiholeProblem.notUnderstood }
        let wire = try JSONDecoder().decode(AuthWire.self, from: response.body)
        let validity = wire.session.validity ?? FTLSessionPolicy.validitySeconds
        return SID(value: wire.session.sid, expiresAt: now().addingTimeInterval(TimeInterval(validity)))
    }

    private func accept(_ response: PiholeResponse, badRequest: PiholeProblem, missingOK: Bool) throws {
        switch response.status {
        case 200...299:
            return
        case 400:
            throw badRequest
        case 401:
            throw PiholeProblem.needsSignIn
        case 403:
            throw PiholeProblem.refused
        case 404 where missingOK:
            return
        case 409:
            throw PiholeProblem.busy
        default:
            throw PiholeProblem.notUnderstood
        }
    }
}

private struct RuleList: Decodable {
    struct Rule: Decodable {
        let domain: String
        let unicode: String?
        let enabled: Bool
        let kind: String?
        let type: String?
    }
    let domains: [Rule]
}

private struct SID: Sendable {
    var value: String
    var expiresAt: Date
}

private struct AuthWire: Decodable {
    struct Session: Decodable {
        var sid: String
        var validity: Int?
    }

    var session: Session
}
