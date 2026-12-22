import Foundation
import StreetPiCore

struct ServiceReadings {
    enum Source: String {
        case home = "Home network"
        case gateway = "Live gateway"
        case mailbox = "Mailbox · view only"
        case offline = "Offline · last readings"

        var live: Bool { self == .home || self == .gateway }
    }

    enum Result: String {
        case changed = "Kuma returned newer checks."
        case unchanged = "Kuma answered. No newer checks yet."
        case missing = "House page not found. Check the address and slug in Settings."
        case failed = "Kuma did not answer. Previous readings are still shown."
        case interrupted = "The connection changed. Read the checks again."
    }

    let source: Source
    let board: HouseStatusBoard?
    let now: Date
    let machine: MachineReading?
    let dns: DNSSummary?
    let readKuma: @MainActor () async -> Result

    func report(_ service: PiService) -> ServiceReport {
        ServiceReport(service, board: board, now: now, mailbox: source == .mailbox)
    }

    func summary(_ report: ServiceReport) -> String {
        switch report.service {
        case .netdata:
            if let cpu = machine?.cpuUsedFraction { return "CPU \(ReadingText.percent(cpu))" }
            return "Pi readings"
        case .piHole:
            guard let dns else { return "Ad blocker" }
            return dns.blockingEnabled ? "Filtering on" : "Filtering off"
        case .letters, .site:
            return source.live ? "Test page" : "No live check"
        default:
            return report.summary
        }
    }
}

extension PiService {
    var symbol: String {
        switch self {
        case .piHole: "shield.lefthalf.filled"
        case .unbound: "network"
        case .address: "location.circle"
        case .netdata: "waveform.path.ecg"
        case .kuma: "checklist"
        case .backup: "externaldrive.badge.timemachine"
        case .streams: "play.tv"
        case .proxy: "arrow.left.arrow.right"
        case .metadata: "rectangle.stack"
        case .assistant: "house"
        case .homeKit: "homekit"
        case .matter: "sensor"
        case .rustDesk: "display.2"
        case .site: "globe"
        case .letters: "textformat.abc"
        }
    }
}
