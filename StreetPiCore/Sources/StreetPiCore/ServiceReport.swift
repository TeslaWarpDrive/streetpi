import Foundation

public struct ServiceCheck: Identifiable, Equatable, Sendable {
    public enum Role: Sendable { case local, external, service, component }

    public let id: String
    public let name: String
    public let role: Role
    public let state: Reachability
    public let beat: StatusBeat?
    public let lastSuccess: Date?
    public let lastFailure: Date?
    public let stale: Bool

    public var word: String {
        if stale { return "Old reading" }
        switch state {
        case .responding: return "Up"
        case .notResponding: return "Down"
        case .degraded: return "Trouble"
        case .maintenance: return "Maintenance"
        case .unknown: return beat == nil ? "No reading" : "Pending"
        }
    }

    public var tone: PlainEnglishStatus.Tone {
        switch state {
        case .responding: .calm
        case .notResponding: .problem
        case .degraded, .maintenance, .unknown: .attention
        }
    }

    init(name: String, role: Role, reading: ServiceHealth?, history: StatusHistory?, now: Date) {
        id = name + ":" + (reading?.id ?? "")
        self.name = name
        self.role = role
        let key = reading.flatMap { Int($0.id) }
        let latest = key.flatMap { history?.latest[$0] }
        beat = latest
        lastSuccess = key.flatMap { history?.successes[$0]?.time }.flatMap { $0 <= now ? $0 : nil }
        lastFailure = key.flatMap { history?.failures[$0] }.flatMap { $0 <= now ? $0 : nil }
        // The weekly push has its own eight-day deadline in the status board.
        let expired = latest.map {
            let age = now.timeIntervalSince($0.time)
            return age < -120 || (age > 300 && reading?.kind != .backup)
        } ?? false
        stale = expired
        let overdue = lastSuccess.map { now.timeIntervalSince($0) >= StatusPageCopy.backupLimit } ?? false
        if expired {
            state = .unknown
        } else if reading?.kind == .backup, latest?.status == 0 || overdue {
            state = .notResponding
        } else {
            state = reading?.state ?? .unknown
        }
    }
}

public struct ServiceReport: Equatable, Sendable {
    public let service: PiService
    public let checks: [ServiceCheck]

    public init(_ service: PiService, board: HouseStatusBoard?, now: Date, mailbox: Bool = false) {
        self.service = service
        let readings = board?.services ?? []
        if service == .kuma {
            var seen = Set<String>()
            checks = readings.compactMap { reading in
                guard seen.insert(reading.id).inserted else { return nil }
                return ServiceCheck(
                    name: reading.name, role: .service, reading: reading,
                    history: mailbox ? nil : board?.history, now: now
                )
            }
        } else if mailbox {
            let names = service.monitors.map(\.name) + service.mailboxNames
            checks = names.compactMap { name in
                let matches = readings.filter { StatusNames.same(name, $0.name) }
                guard matches.count == 1 else { return nil }
                return ServiceCheck(name: name, role: .service, reading: matches.first, history: nil, now: now)
            }
        } else {
            checks = service.monitors.map { expected in
                let matches = readings.filter {
                    $0.kind == expected.kind && StatusNames.same($0.name, expected.name)
                }
                return ServiceCheck(
                    name: expected.name, role: expected.role, reading: matches.count == 1 ? matches.first : nil,
                    history: board?.history, now: now
                )
            }
        }
    }

    public var summary: String {
        guard !checks.isEmpty else { return "No check reported" }
        let down = checks.filter { $0.state == .notResponding }.count
        if down > 0 { return "\(down) down" }
        let up = checks.filter { $0.state == .responding }.count
        return "\(up) of \(checks.count) up"
    }

    public var streamingAdvice: String? {
        guard let local = checks.first(where: { $0.role == .local }),
              let external = checks.first(where: { $0.role == .external }) else { return nil }
        switch (local.state, external.state) {
        case (.responding, .responding):
            return "Both routes answered Kuma. This does not test playback or the path from your device."
        case (.responding, .notResponding):
            return "The Pi answered locally. Check the public address and reverse proxy before changing the service."
        case (.notResponding, .responding):
            return "Only the public route answered. Check the local listener and compare the check times."
        case (.notResponding, .notResponding):
            return "Neither route answered. Check the container on the Pi first."
        default:
            return "Both routes need recent results. Read Kuma again after its next check."
        }
    }
}

private extension PiService {
    var mailboxNames: [String] {
        switch self {
        case .streams: ["AIOStreams"]
        case .proxy: ["MediaFlow proxy", "Streaming proxy"]
        case .metadata: ["AIOMetadata"]
        case .rustDesk: ["RustDesk relay", "RustDesk ID server"]
        default: []
        }
    }
}
