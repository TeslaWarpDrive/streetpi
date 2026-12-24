import StreetPiCore
import SwiftUI

struct HomeLocator: View {
    let model: String
    let meters: [HomeMeter]
    let selected: HistoryKind
    let select: (HistoryKind) -> Void
    let onOpenPi: () -> Void
    @Binding var expanded: Bool
    @Environment(\.afterglowPalette) private var palette

    var body: some View {
        let board = PiLocatorBoard(meters: meters, selected: selected, select: select)
        VStack(spacing: 0) {
            if expanded {
                ScrollView(.horizontal) {
                    board.containerRelativeFrame(.horizontal) { length, _ in max(length * 1.35, 560) }
                }
                .defaultScrollAnchor(.center)
            } else {
                board
            }
            HStack {
                Button(action: onOpenPi) {
                    Label(model, systemImage: "cpu")
                        .font(.subheadline.weight(.medium))
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(minHeight: 44)
                }
                .buttonStyle(.plain)
                .accessibilityHint("Opens Pi health.")
                Spacer(minLength: 6)
                IconChromeButton(
                    title: expanded ? "Shrink board" : "Expand board",
                    systemImage: expanded ? "minus.magnifyingglass" : "viewfinder"
                ) { expanded.toggle() }
            }
            .foregroundStyle(palette.secondary)
            .padding(.horizontal, 8)
        }
        .reportsLayout("home-pi-card")
    }
}
