import Foundation

/// The control credential is only available to the control transport. All other reads use
/// their own clients, including when the public Kuma and Netdata endpoints are plain HTTP.
public struct HouseControlClient: Sendable {
    public enum Result: Equatable, Sendable {
        case verified, unconfirmed, refused, busy, unavailable
    }

    private let store: any SecretStoring
    private let send: SecureSend
    private let kuma: any StatusPageTransport
    private let netdata: any NetdataTransport
    private let pi: any PiholeTransport
    private let now: @Sendable () -> Date

    public init(
        store: any SecretStoring, send: @escaping SecureSend,
        kuma: any StatusPageTransport, netdata: any NetdataTransport,
        pi: any PiholeTransport,
        now: @escaping @Sendable () -> Date = { Date() }
    ) {
        self.store = store
        self.send = send
        self.kuma = kuma
        self.netdata = netdata
        self.pi = pi
        self.now = now
    }

    private struct State: Decodable {
        let running: Bool?
        let paused: Bool?
    }

    private func state(_ action: HouseControl, at endpoint: SecureEndpoint) async throws -> State {
        let reply = try await send(endpoint.request(action.statePath))
        guard reply.status == 200 else { throw SecureServiceError.refused }
        return try JSONDecoder().decode(State.self, from: reply.body)
    }

    /// One POST at most. A changed connection or removed credential invalidates the confirmation.
    public func perform(
        _ action: HouseControl, mode: ConnectionMode, faceID: FaceIDPrompt,
        current: @Sendable () async -> Bool,
        wait: (@Sendable () async throws -> Void)? = nil
    ) async -> Result {
        guard ActionPolicy.confirmStep(.houseControl(action), mode: mode, faceID: faceID) == .allow,
              let endpoint = SecureService.houseControl.load(from: store), await current() else { return .unavailable }
        if case .awayLive(let gateway) = mode, !gateway.isGateway(endpoint.origin) { return .unavailable }

        let before: [HouseMonitor: Baseline]
        do {
            if action == .startBackup {
                guard let running = try await state(action, at: endpoint).running else { return .unavailable }
                if running { return .busy }
            }
            before = try await baseline(action)
        } catch {
            return .unavailable
        }

        guard !Task.isCancelled, await current(), SecureService.houseControl.load(from: store) == endpoint else {
            return .unavailable
        }
        do {
            let reply = try await send(endpoint.request(action.writePath, post: true))
            if reply.status == 409, action == .startBackup { return .busy }
            guard (200..<300).contains(reply.status) else { return .refused }
            // Retry reads only. Allow time for a service to return or a heartbeat to arrive.
            for attempt in 0..<(wait == nil ? 1 : 7) {
                if attempt > 0 { try await wait?() }
                guard !Task.isCancelled, await current(),
                      SecureService.houseControl.load(from: store) == endpoint else { return .unconfirmed }
                if (try? await verify(action, before: before, at: endpoint)) == true {
                    guard !Task.isCancelled, await current(),
                          SecureService.houseControl.load(from: store) == endpoint else { return .unconfirmed }
                    return .verified
                }
            }
        } catch {
            return .unconfirmed
        }
        return .unconfirmed
    }

    private func page() async throws -> StatusPageDocument {
        let response = try await kuma.get(path: "/api/status-page/house")
        guard response.status == 200 else { throw StatusPageProblem.offline }
        let document = try StatusPageDocument.decode(response.body)
        guard document.published else { throw StatusPageProblem.notUnderstood }
        return document
    }

    private func board(_ document: StatusPageDocument) async throws -> HouseStatusBoard {
        let response = try await kuma.get(path: "/api/status-page/heartbeat/house")
        guard response.status == 200 else { throw StatusPageProblem.offline }
        return HouseStatusBoard.make(document: document, history: try StatusHistory.decode(response.body), now: now())
    }

    private struct Baseline {
        let key: Int
        let time: Date
    }

    private func baseline(_ action: HouseControl) async throws -> [HouseMonitor: Baseline] {
        let checks = action.monitors
        guard !checks.isEmpty else {
            switch action {
            case .restartService(.pihole), .restartService(.netdata), .restartService(.kuma): return [:]
            default: throw StatusPageProblem.notUnderstood
            }
        }
        let document = try await page()
        let needsBeat: Bool
        switch action {
        case .monitor(_, .pause), .monitor(_, .resume): needsBeat = false
        default: needsBeat = true
        }
        let readings = needsBeat ? try await board(document) : HouseStatusBoard.make(
            document: document, history: StatusHistory(latest: [:], successes: [:]), now: now()
        )
        var stamps: [HouseMonitor: Baseline] = [:]
        for check in checks {
            guard let key = check.monitorID(in: readings) else { throw StatusPageProblem.notUnderstood }
            if needsBeat {
                guard let beat = readings.history?.latest[key] else { throw StatusPageProblem.notUnderstood }
                stamps[check] = Baseline(key: key, time: beat.time)
            }
        }
        return stamps
    }

    private func verify(
        _ action: HouseControl, before: [HouseMonitor: Baseline], at endpoint: SecureEndpoint
    ) async throws -> Bool {
        let state = try await self.state(action, at: endpoint)
        switch action {
        case .monitor(_, .pause): return state.paused == true
        case .monitor(_, .resume): return state.paused == false
        case .monitor(_, .forceCheck): guard state.paused != nil else { return false }
        case .startBackup: guard state.running == false else { return false }
        case .restartContainer, .restartService: guard state.running == true else { return false }
        }

        switch action {
        case .restartService(.pihole):
            let request = PiholeRequest(method: "GET", path: "/api/info/login", headers: [:], body: nil)
            let reply = try await pi.send(request)
            return reply.status == 200 && PiholeDecode.loginProbe(from: reply.body) == .answering
        case .restartService(.netdata):
            for path in ["/api/v1/info", "/api/v2/info"] {
                if let reply = try? await netdata.get(path), reply.status == 200,
                   (try? NetdataDecode.hostName(from: reply.body)) != nil { return true }
            }
            return false
        case .restartService(.kuma):
            let document = try await page()
            return !document.sections.isEmpty
        case .restartContainer(let container):
            let charts = try await netdata.get("/api/v1/charts")
            guard try NetdataHistory.hasDockerGroup(container.rawValue, in: charts) else { return false }
        default: break
        }

        let document = try await page()
        let readings = try await board(document)
        return action.monitors.allSatisfy { check in
            guard let key = check.monitorID(in: readings), let previous = before[check], previous.key == key,
                  let beat = readings.history?.latest[key], beat.time > previous.time else { return false }
            let age = now().timeIntervalSince(beat.time)
            guard age >= -120, age < (action == .startBackup ? StatusPageCopy.backupLimit : 300) else { return false }
            if case .monitor(_, .forceCheck) = action { return true }
            return beat.status == 1
        }
    }
}
