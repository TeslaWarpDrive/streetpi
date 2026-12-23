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
                Text(LargeTypeWrap.allowingWrap(title))
                    .fixedSize(horizontal: false, vertical: true)
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel(title)
        } else {
            Label(title.replacingOccurrences(of: ".", with: ".\u{200B}"), systemImage: symbol)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityLabel(title)
        }
    }
}
