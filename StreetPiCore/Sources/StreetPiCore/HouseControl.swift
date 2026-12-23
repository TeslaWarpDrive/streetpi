import Foundation

public enum HouseService: String, CaseIterable, Sendable {
    case pihole, unbound, duckdns, netdata, kuma, aiostreams, mediaflow, aiometadata
    case homeassistant, homekit, matter, rustdesk

    public var page: PiService {
        switch self {
        case .pihole: .piHole
        case .unbound: .unbound
        case .duckdns: .address
        case .netdata: .netdata
        case .kuma: .kuma
        case .aiostreams: .streams
        case .mediaflow: .proxy
        case .aiometadata: .metadata
        case .homeassistant: .assistant
        case .homekit: .homeKit
        case .matter: .matter
        case .rustdesk: .rustDesk
        }
    }
}

public enum HouseContainer: String, CaseIterable, Sendable {
    case updater = "mediaflow-duckdns"
    case aiostreams, mediaflow
    case caddy = "mediaflow-caddy"
    case aiometadata
    case redis = "aiometadata_redis"
    case homeassistant
    case matter = "matter-server"
    case rustID = "rustdesk-hbbs-1"
    case rustRelay = "rustdesk-hbbr-1"

    var checkName: String { "Container: " + rawValue }
}

/// Only the known section/name pairs have routes. Numeric IDs belong to one page read.
public struct HouseMonitor: Hashable, Sendable, Identifiable {
    public let section: String
    public let name: String
    private let kind: ServiceKind

    private init(_ kind: ServiceKind, _ name: String) {
        self.kind = kind
        self.name = name
        switch kind {
        case .internet: section = "Internet"
        case .media: section = "Streaming"
        case .homeAutomation: section = "Smart home"
        case .remoteHelp: section = "Remote help"
        case .backup: section = StatusPageCopy.backupSection
        default: preconditionFailure("No house section")
        }
    }

    public var id: String {
        (section + "-" + name).lowercased()
            .split { !$0.isLetter && !$0.isNumber && $0 != "_" }
            .joined(separator: "-")
    }

    static func checks(_ page: PiService) -> [Self] {
        page.monitors.map { Self($0.kind, $0.name) }
    }

    public static let catalog = PiService.allCases.flatMap { HouseMonitor.checks($0) }
        + [HouseMonitor(.internet, "Internet")]

    public static func available(on board: HouseStatusBoard?) -> [Self] {
        guard let board, !board.isMissing else { return [] }
        return catalog.filter { $0.monitorID(in: board) != nil }
    }

    func monitorID(in board: HouseStatusBoard) -> Int? {
        let matches = board.services.filter { $0.kind == kind && StatusNames.same($0.name, name) }
        guard matches.count == 1, let match = matches.first,
              board.services.filter({ $0.id == match.id }).count == 1 else { return nil }
        return Int(match.id)
    }
}

public enum MonitorOperation: String, Sendable, CaseIterable {
    case pause, resume
    case forceCheck = "force-check"

    public var title: String {
        switch self {
        case .pause: "Pause monitor"
        case .resume: "Resume monitor"
        case .forceCheck: "Run one check"
        }
    }
}

public enum HouseControl: Equatable, Sendable {
    case restartService(HouseService)
    case restartContainer(HouseContainer)
    case startBackup
    case monitor(HouseMonitor, MonitorOperation)

    public static func actions(for page: PiService) -> [Self] {
        if page == .backup { return [.startBackup] }
        guard let service = HouseService.allCases.first(where: { $0.page == page }) else { return [] }
        let checks = page.monitors.map(\.name)
        let containers = HouseContainer.allCases.filter { checks.contains($0.checkName) }
        return [.restartService(service)] + containers.map { .restartContainer($0) }
    }

    public var title: String {
        switch self {
        case .restartService(let service): "Restart \(service.page.rawValue)"
        case .restartContainer(let container): "Restart container \(container.rawValue)"
        case .startBackup: "Start weekly SD backup"
        case .monitor(_, let operation): operation.title
        }
    }

    var confirmation: String {
        switch self {
        case .restartService, .restartContainer:
            "\(title)? The service may stop working briefly for everyone in the house."
        case .startBackup:
            "Start the weekly SD backup now? The Pi may slow down while it copies the card."
        case .monitor(let monitor, let operation):
            switch operation {
            case .pause: "Pause checks for \(monitor.name)? Kuma will stop reporting problems until checks resume."
            case .resume: "Resume regular checks for \(monitor.name)?"
            case .forceCheck: "Ask Kuma to check \(monitor.name) once now?"
            }
        }
    }

    var statePath: String {
        switch self {
        case .restartService(let service): "/house-control/services/\(service.rawValue)"
        case .restartContainer(let container): "/house-control/containers/\(container.rawValue)"
        case .startBackup: "/house-control/backup"
        case .monitor(let monitor, _): "/house-control/monitors/\(monitor.id)"
        }
    }

    var writePath: String {
        switch self {
        case .restartService, .restartContainer: statePath + "/restart"
        case .startBackup: statePath + "/start"
        case .monitor(_, let operation): statePath + "/" + operation.rawValue
        }
    }

    var monitors: [HouseMonitor] {
        switch self {
        case .restartService(.pihole), .restartService(.netdata), .restartService(.kuma): []
        case .restartService(let service): HouseMonitor.checks(service.page)
        case .restartContainer(let container): HouseMonitor.catalog.filter { $0.name == container.checkName }
        case .startBackup: HouseMonitor.checks(.backup)
        case .monitor(let monitor, _): [monitor]
        }
    }
}
