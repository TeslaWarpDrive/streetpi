import StreetPiCore
import SwiftUI

/// Give service names the full line at accessibility sizes, including inside links.
struct ServiceLabel: View {
    let title: String
    let symbol: String
    var isDetailTitle = false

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

    private var accessibleTitle: some View {
        let words = title.replacingOccurrences(of: " ", with: "\n")
        let runs = words.replacingOccurrences(of: ".", with: ".\n")
            .replacingOccurrences(of: "-", with: "-\n")
        return ViewThatFits(in: .horizontal) {
            Text(title).fixedSize()
            if words != title {
                Text(words).fixedSize()
            }
            if runs != words {
                Text(runs).fixedSize()
            }
            // Each style is its own child so ViewThatFits can compare ideal widths.
            // At accessibility5 even headline is close to title in size.
            if isDetailTitle {
                Text(runs).font(.system(.title2, design: .rounded).bold()).fixedSize()
            }
            if isDetailTitle {
                Text(runs).font(.system(.title3, design: .rounded).bold()).fixedSize()
            }
            if isDetailTitle {
                Text(runs).font(.system(.headline, design: .rounded).bold()).fixedSize()
            }
            if isDetailTitle {
                Text(runs).font(.system(.callout, design: .rounded).bold()).fixedSize()
            }
            if isDetailTitle {
                Text(runs).font(.system(.subheadline, design: .rounded).bold()).fixedSize()
            }
            if isDetailTitle {
                Text(runs).font(.system(.footnote, design: .rounded).bold()).fixedSize()
            }
            if isDetailTitle {
                Text(runs).font(.system(.caption, design: .rounded).bold()).fixedSize()
            }
            if isDetailTitle {
                Text(runs).font(.system(.caption2, design: .rounded).bold()).fixedSize()
            }
            // Keep the hard breaks so a short suffix never joins the tail of an oversized run.
            Text(LargeTypeWrap.allowingWrap(runs) { _ in false })
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
