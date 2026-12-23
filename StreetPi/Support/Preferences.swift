import StreetPiCore
import SwiftUI

enum HouseScreen: Equatable {
    case ready(HouseholdSnapshot)
    case empty
    case failed
    case explained(PlainEnglishStatus, HouseholdSnapshot?)

    func status(now: Date) -> PlainEnglishStatus {
        switch self {
        case .ready(let snapshot):
            StatusNarrator.narrate(snapshot, now: now)
        case .explained(let status, _):
            status
        case .empty:
            PlainEnglishStatus(
                headline: HouseReadingCopy.emptyTitle,
                detail: HouseReadingCopy.emptyDetail,
                tone: .calm,
                linkLine: "No reading yet"
            )
        case .failed:
            PlainEnglishStatus(
                headline: HouseReadingCopy.unreachableTitle,
                detail: HouseReadingCopy.unreachableDetail,
                tone: .problem,
                linkLine: "Not connected"
            )
        }
    }

    var snapshot: HouseholdSnapshot? {
        switch self {
        case .ready(let snapshot):
            snapshot
        case .explained(_, let snapshot):
            snapshot
        case .empty, .failed:
            nil
        }
    }
}

enum AppSection: Hashable {
    case home
    case group(HouseGroup)
    case alerts
    case settings
}

private struct StreetStillKey: EnvironmentKey {
    static let defaultValue = false
}

private struct StreetAwayKey: EnvironmentKey {
    static let defaultValue = false
}

private struct StreetReachableKey: EnvironmentKey {
    static let defaultValue = true
}

private struct StreetHomeWritesKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    /// Snapshot stand-in for Reduce Motion. The system key is read-only in the iOS 26 SDK.
    var streetPiStill: Bool {
        get { self[StreetStillKey.self] }
        set { self[StreetStillKey.self] = newValue }
    }

    /// True while the app reads the mailbox. Writes and private pages stay home.
    var streetPiAway: Bool {
        get { self[StreetAwayKey.self] }
        set { self[StreetAwayKey.self] = newValue }
    }

    /// False while the badge says the Pi is out of reach. Pause, block, and allow wait.
    var streetPiReachable: Bool {
        get { self[StreetReachableKey.self] }
        set { self[StreetReachableKey.self] = newValue }
    }

    /// True only on the home network. Away gateway, mailbox, and offline hide these writes.
    var streetPiHomeWrites: Bool {
        get { self[StreetHomeWritesKey.self] }
        set { self[StreetHomeWritesKey.self] = newValue }
    }
}
