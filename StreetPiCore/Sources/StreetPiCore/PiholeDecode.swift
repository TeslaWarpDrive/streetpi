import Foundation

public enum PiholeDecode {
    public static func summary(from data: Data) throws -> DNSSummary {
        let root = try object(data)
        guard let queries = root["queries"] as? [String: Any],
              let total = int(queries["total"]),
              let blocked = int(queries["blocked"])
        else { throw PiholeProblem.notUnderstood }
        return DNSSummary(blockingEnabled: true, queriesToday: total, blockedToday: blocked)
    }

    public static func history(from data: Data, ending: Date) throws -> [DayChartSample] {
        let root = try object(data)
        guard let rows = root["history"] as? [[String: Any]] else {
            throw PiholeProblem.notUnderstood
        }
        let points = rows.compactMap { row -> HistoryPoint? in
            guard let timestamp = double(row["timestamp"]),
                  let total = int(row["total"]),
                  let blocked = int(row["blocked"])
            else { return nil }
            return HistoryPoint(timestamp: timestamp, total: total, blocked: blocked)
        }
        return DayChartBuilder.hours(from: points, ending: ending)
    }

    public static func blocking(from data: Data, now: Date = Date()) throws -> DNSBlocking {
        let root = try object(data)
        let enabled = try blockingFlag(root["blocking"])
        if enabled {
            return DNSBlocking(enabled: true)
        }
        struct TimerReading: Decodable {
            let timer: Double?
        }
        let seconds = try? JSONDecoder().decode(TimerReading.self, from: data).timer
        let timer = seconds.flatMap { Int(exactly: $0.rounded(.down)) }
        let pause = timer.flatMap { PauseLength(seconds: $0) }
        return DNSBlocking(
            enabled: false,
            pause: pause,
            pauseEndsAt: pause.map { now.addingTimeInterval(TimeInterval($0.seconds)) }
        )
    }

    public static func acceptedDomain(from data: Data, sent name: String) throws -> String {
        if data.isEmpty { return name }
        let root: [String: Any]
        do {
            root = try object(data)
        } catch {
            throw PiholeProblem.notUnderstood
        }
        if let processed = root["processed"] as? [String: Any],
           let errors = processed["errors"] as? [Any],
           !errors.isEmpty {
            throw PiholeProblem.invalidDomain
        }
        if let domain = namedDomain(root["domain"]) { return domain }
        if let rows = root["domains"] as? [[String: Any]],
           let domain = rows.compactMap({ namedDomain($0["domain"]) }).first {
            return domain
        }
        if let processed = root["processed"] as? [String: Any],
           let success = processed["success"] as? [[String: Any]],
           let domain = success.compactMap({ namedDomain($0["item"]) }).first {
            return domain
        }
        return name
    }

    public static func gravity(from data: Data) throws -> GravityReport {
        guard let raw = String(bytes: data, encoding: .utf8) else {
            throw PiholeProblem.notUnderstood
        }
        let text = stripControls(raw)
        if text.contains("Gravity failed") {
            throw PiholeProblem.gravityFailed
        }
        if let count = gravityDomainCount(in: text) {
            return GravityReport(
                domainCount: count,
                detail: "The Pi is now using \(count) domains on the block lists."
            )
        }
        return GravityReport(
            domainCount: nil,
            detail: "The Pi finished updating the block lists."
        )
    }

    public static func namedCounts(
        from data: Data,
        listKey: String,
        nameKey: String,
        fallbackNameKey: String? = nil
    ) throws -> [DNSCount] {
        let root = try object(data)
        guard let rows = root[listKey] as? [[String: Any]] else { throw PiholeProblem.notUnderstood }
        return rows.compactMap { row in
            let name = text(row[nameKey]) ?? fallbackNameKey.flatMap { text(row[$0]) }
            guard let name, let count = int(row["count"]) else { return nil }
            return DNSCount(name: name, count: count)
        }
    }

    public static func textLog(from data: Data) throws -> TextLogPage {
        let root = try object(data)
        let next = int(root["nextID"]) ?? 0
        let pid = int(root["pid"])
        let file = root["file"] as? String
        return TextLogPage(
            lines: try logLines(root["log"]),
            nextID: next,
            pid: pid,
            fileEnabled: fileIsOn(file)
        )
    }

    public static func queries(from data: Data) throws -> [DNSQuery] {
        let root = try object(data)
        guard let rows = root["queries"] as? [[String: Any]] else { throw PiholeProblem.notUnderstood }
        return rows.compactMap { row in
            guard let domain = row["domain"] as? String else { return nil }
            let status = row["status"] as? String ?? ""
            let identifier = int(row["id"]).map(String.init) ?? domain
            let time = double(row["time"]) ?? 0
            return DNSQuery(
                id: identifier,
                domain: domain,
                client: clientName(row["client"]),
                outcome: QueryOutcomeMap.outcome(status: status),
                at: Date(timeIntervalSince1970: time)
            )
        }
    }

    public static func clients(from data: Data) throws -> [NamedRow] {
        try clientRecords(from: data).map { record in
            NamedRow(id: record.client, name: record.title, detail: record.comment ?? "Known")
        }
    }

    public static func clientRecords(from data: Data) throws -> [DNSClientRecord] {
        try rows(from: data, key: "clients") { row, _ in
            let client = text(row["client"]) ?? text(row["ip"]) ?? "device"
            return DNSClientRecord(
                client: client,
                name: text(row["name"]),
                comment: text(row["comment"]),
                groups: ints(row["groups"])
            )
        }
    }

    public static func groups(from data: Data) throws -> [NamedRow] {
        try groupRecords(from: data).map(\.row)
    }

    public static func groupRecords(from data: Data) throws -> [DNSGroupRecord] {
        try rows(from: data, key: "groups") { row, index in
            let name = text(row["name"]) ?? "Group"
            return DNSGroupRecord(
                id: "\(int(row["id"]) ?? index)",
                name: name,
                comment: text(row["comment"]),
                enabled: (row["enabled"] as? Bool) ?? true,
                groupID: int(row["id"]) ?? index
            )
        }
    }

    public static func lists(from data: Data) throws -> [DNSListRow] {
        try rows(from: data, key: "lists") { row, index in
            let address = row["address"] as? String ?? "fixture.local"
            let comment = text(row["comment"])
            let name = comment ?? address
            let enabled = (row["enabled"] as? Bool) ?? true
            let kind = text(row["type"]) ?? "block"
            return DNSListRow(
                id: "\(index)",
                name: name,
                host: host(from: address),
                enabled: enabled,
                address: address,
                kind: kind,
                comment: comment,
                groups: ints(row["groups"])
            )
        }
    }

    public static func hosts(from data: Data) throws -> [NamedRow] {
        try hostRecords(from: data).map(\.row)
    }

    public static func hostRecords(from data: Data) throws -> [DNSHostRecord] {
        try stringList(data, keys: ["hosts"]).map { line in
            let parts = line.split(separator: " ", maxSplits: 1).map(String.init)
            let address = parts.first ?? line
            let hostname = parts.count > 1 ? parts[1] : line
            return DNSHostRecord(record: line, address: address, hostname: hostname)
        }
    }

    public static func domainRows(from data: Data, detail: String) throws -> [NamedRow] {
        try domainRules(from: data, denied: detail == "Blocked").map(\.row)
    }

    public static func domainRules(from data: Data, denied: Bool) throws -> [DNSDomainRule] {
        try rows(from: data, key: "domains") { row, index in
            let kind = text(row["kind"]) ?? "exact"
            guard let name = ruleName(row, kind: kind) else { return nil }
            return DNSDomainRule(
                id: "\(denied ? "deny" : "allow")-\(index)",
                name: name,
                denied: denied,
                exact: kind == "exact",
                enabled: (row["enabled"] as? Bool) ?? true,
                comment: text(row["comment"]),
                groups: ints(row["groups"])
            )
        }
    }

    private static func ruleName(_ row: [String: Any], kind: String) -> String? {
        if kind == "exact" { return text(row["domain"]) ?? text(row["unicode"]) }
        // A regex is also the item key. Only use trimming to detect blank keys.
        guard let domain = row["domain"] as? String, text(domain) != nil else { return nil }
        return domain
    }

    public static func exactRule(from data: Data, denied: Bool = true, forEdit: Bool = false) throws -> DNSDomainRule? {
        let root = try object(data)
        guard let list = root["domains"] as? [[String: Any]] else { throw PiholeProblem.notUnderstood }
        guard let row = list.first else { return nil }
        let type = text(row["type"]) ?? (denied ? "deny" : "allow")
        let kind = text(row["kind"]) ?? "exact"
        let groups = row["groups"] as? [Int]
        guard list.count == 1, let name = ruleName(row, kind: kind), let enabled = row["enabled"] as? Bool,
              ["allow", "deny"].contains(type), ["exact", "regex"].contains(kind),
              !forEdit || groups != nil else { throw PiholeProblem.notUnderstood }
        return DNSDomainRule(
            id: name,
            name: name,
            denied: type == "deny",
            exact: kind == "exact",
            enabled: enabled,
            comment: row["comment"] as? String,
            groups: groups ?? [0]
        )
    }

    public static func hostLines(from data: Data) throws -> [String] {
        try stringList(data, keys: ["hosts"])
    }

    public static func cnameLines(from data: Data) throws -> [String] {
        try stringList(data, keys: ["cnameRecords"])
    }

    /// Nil when the config body does not say. False means the app password cannot write settings.
    public static func appSudo(from data: Data) -> Bool? {
        guard let root = try? object(data) else { return nil }
        if let flag = root["app_sudo"] as? Bool { return flag }
        let config = root["config"] as? [String: Any]
        let web = config?["webserver"] as? [String: Any]
        let api = web?["api"] as? [String: Any]
        return api?["app_sudo"] as? Bool
    }

    public static func queryLogging(from data: Data) throws -> Bool {
        let wire = try JSONDecoder().decode(QueryLoggingWire.self, from: data)
        if let value = wire.queryLogging ?? wire.config?.dns?.queryLogging {
            return value
        }
        throw PiholeProblem.notUnderstood
    }

    public static func summaryFacts(from data: Data) throws -> PiholeSummaryFacts {
        let root = try object(data)
        guard let queries = root["queries"] as? [String: Any],
              let total = int(queries["total"]),
              let blocked = int(queries["blocked"])
        else { throw PiholeProblem.notUnderstood }
        let clients = root["clients"] as? [String: Any]
        let active = int(clients?["active"]) ?? 0
        let gravity = root["gravity"] as? [String: Any]
        let stamp = double(gravity?["last_update"]) ?? 0
        let updated = stamp > 0 ? Date(timeIntervalSince1970: stamp) : nil
        return PiholeSummaryFacts(total: total, blocked: blocked, activeClients: active, listsUpdatedAt: updated)
    }

    public static func loginProbe(from data: Data) -> PiholeLoginProbe {
        guard let wire = try? JSONDecoder().decode(LoginWire.self, from: data),
              let dns = wire.dns
        else { return .notThisService }
        return dns ? .answering : .dnsOff
    }

    public static func cnames(from data: Data) throws -> [NamedRow] {
        try cnameRecords(from: data).map(\.row)
    }

    public static func cnameRecords(from data: Data) throws -> [DNSCnameRecord] {
        try stringList(data, keys: ["cnameRecords"]).map { line in
            let parts = line.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
            let alias = parts.first ?? line
            let target = parts.count > 1 ? parts[1] : "Another name"
            return DNSCnameRecord(record: line, alias: alias, target: target)
        }
    }

    private static func rows<Row>(
        from data: Data,
        key: String,
        map: ([String: Any], Int) -> Row?
    ) throws -> [Row] {
        let root = try object(data)
        guard let list = root[key] as? [[String: Any]] else { throw PiholeProblem.notUnderstood }
        return list.enumerated().compactMap { map($1, $0) }
    }

    private static func stringRows(
        from data: Data,
        keys: [String],
        map: (String, Int) -> NamedRow
    ) throws -> [NamedRow] {
        let lines = try stringList(data, keys: keys)
        return lines.enumerated().map { map($1, $0) }
    }

    private static func stringList(_ data: Data, keys: [String]) throws -> [String] {
        let value = try JSONSerialization.jsonObject(with: data)
        if let lines = value as? [String] {
            return lines
        }
        guard let root = value as? [String: Any] else { throw PiholeProblem.notUnderstood }
        for key in keys {
            if let lines = root[key] as? [String] {
                return lines
            }
        }
        if let config = root["config"] as? [String: Any],
           let dns = config["dns"] as? [String: Any] {
            for key in keys {
                if let lines = dns[key] as? [String] {
                    return lines
                }
            }
        }
        throw PiholeProblem.notUnderstood
    }

    private static func logLines(_ value: Any?) throws -> [String] {
        if let rows = value as? [String] {
            return rows.map(cleanLine).filter { !$0.isEmpty }
        }
        guard let rows = value as? [[String: Any]] else { throw PiholeProblem.notUnderstood }
        return rows.compactMap { row in
            guard let message = row["message"] as? String else { return nil }
            let cleaned = cleanLine(message)
            return cleaned.isEmpty ? nil : cleaned
        }
    }

    private static func cleanLine(_ line: String) -> String {
        line.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func fileIsOn(_ file: String?) -> Bool {
        guard let file else { return false }
        let word = file.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if word.isEmpty || word == "none" || word == "null" || word == "/dev/null" {
            return false
        }
        return true
    }

    private static func object(_ data: Data) throws -> [String: Any] {
        let value: Any
        do {
            value = try JSONSerialization.jsonObject(with: data)
        } catch {
            throw PiholeProblem.notUnderstood
        }
        guard let root = value as? [String: Any] else { throw PiholeProblem.notUnderstood }
        return root
    }

    private static func text(_ value: Any?) -> String? {
        guard let value = value as? String else { return nil }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    private static func clientName(_ value: Any?) -> String {
        if let name = value as? String, !name.isEmpty {
            return name
        }
        if let object = value as? [String: Any], let name = object["name"] as? String, !name.isEmpty {
            return name
        }
        return "A device"
    }

    private static func host(from address: String) -> String {
        if let url = URL(string: address), let host = url.host {
            return host
        }
        return address
    }

    private static func blockingFlag(_ value: Any?) throws -> Bool {
        if let word = value as? String {
            if word == "enabled" { return true }
            if word == "disabled" { return false }
            throw PiholeProblem.notUnderstood
        }
        if let flag = value as? Bool { return flag }
        throw PiholeProblem.notUnderstood
    }

    private static func namedDomain(_ value: Any?) -> String? {
        guard let name = value as? String else { return nil }
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    private static func gravityDomainCount(in text: String) -> Int? {
        let folded = text.lowercased()
        guard let found = folded.range(of: "gravity domains:") else { return nil }
        var digits = ""
        var started = false
        for character in text[found.upperBound...] {
            if character.isNumber {
                digits.append(character)
                started = true
            } else if character == "," && started {
                continue
            } else if started {
                break
            } else if character == " " || character == "\t" {
                continue
            } else {
                break
            }
        }
        return Int(digits)
    }

    private static func stripControls(_ text: String) -> String {
        var output = ""
        var skipping = false
        for character in text {
            if character == "\u{1B}" {
                skipping = true
                continue
            }
            if skipping {
                if character.isLetter { skipping = false }
                continue
            }
            let printable = character.isNewline || character == "\t" || character.unicodeScalars.allSatisfy {
                !CharacterSet.controlCharacters.contains($0)
            }
            if printable { output.append(character) }
        }
        return output
    }

    private static func ints(_ value: Any?) -> [Int] {
        guard let list = value as? [Any] else { return [0] }
        let numbers = list.compactMap(int)
        return numbers.isEmpty ? [0] : numbers
    }

    private static func int(_ value: Any?) -> Int? {
        if let value = value as? Int { return value }
        if let value = value as? Double { return Int(value) }
        if let value = value as? NSNumber { return value.intValue }
        return nil
    }

    private static func double(_ value: Any?) -> Double? {
        if let value = value as? Double { return value }
        if let value = value as? Int { return Double(value) }
        if let value = value as? NSNumber { return value.doubleValue }
        return nil
    }
}

private struct LoginWire: Decodable {
    var dns: Bool?
}

private struct QueryLoggingWire: Decodable {
    struct DNS: Decodable {
        var queryLogging: Bool?
    }

    struct Config: Decodable {
        var dns: DNS?
    }

    var queryLogging: Bool?
    var config: Config?
}
