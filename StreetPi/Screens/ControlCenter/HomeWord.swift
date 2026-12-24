import StreetPiCore
import SwiftUI

/// Keep the word at its natural width, wrapping by character only when the line is too narrow.
enum HomeWord: View {
    case house(color: Color)
    case meter(HistoryKind, color: Color)
    case detail(HistoryKind, color: Color)

    var body: some View {
        switch self {
        case .house(let color):
            FittingText(
                text: "BetteriHome", color: color, style: .largeTitle, weight: .bold,
                identifier: "home-title", breaksWords: true
            )
        case .meter(let kind, let color):
            FittingText(
                text: kind.title, color: color, style: .headline, weight: .semibold,
                identifier: "home-name-\(kind.rawValue)", breaksWords: true
            )
        case .detail(let kind, let color):
            FittingText(
                text: kind.title, color: color, style: .title2, weight: .bold,
                identifier: "home-detail-title", breaksWords: true
            )
        }
    }
}
