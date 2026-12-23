import StreetPiCore
import SwiftUI

/// Give service names the full line at accessibility sizes, including inside links.
struct ServiceLabel: View {
    let title: String
    let symbol: String

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        if dynamicTypeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: Rhythm.tight) {
                Image(systemName: symbol)
                    .accessibilityHidden(true)
                accessibleTitle
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel(title)
        } else {
            Label(title.replacingOccurrences(of: ".", with: ".\u{200B}"), systemImage: symbol)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityLabel(title)
        }
    }

    @ViewBuilder
    private var accessibleTitle: some View {
        if title.split(separator: " ").count == 2 {
            let lines = title.replacingOccurrences(of: " ", with: "\n")
            ViewThatFits(in: .horizontal) {
                Text(title).fixedSize()
                Text(lines).fixedSize()
                // Keep the word boundary even when a single word needs another line.
                Text(LargeTypeWrap.allowingWrap(lines) { _ in false })
                    .fixedSize(horizontal: false, vertical: true)
            }
        } else {
            Text(LargeTypeWrap.allowingWrap(title))
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
