import StreetPiCore
import SwiftUI

/// The percent explainer is separate from both the tap and the hold-to-pause control.
struct BlockerCard: View {
    let tile: BlockerTile
    let onOpen: () -> Void
    let onHold: () -> Void
    let onInfo: () -> Void

    @Environment(\.afterglowPalette) private var palette
    @Environment(\.dynamicTypeSize) private var typeSize

    private var status: String {
        if tile.percentText == "—" {
            return tile.stateWord == "—" ? "Unavailable" : tile.stateWord
        }
        return "\(tile.stateWord) · \(tile.percentText) in the last 24 hours"
    }

    var body: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading))
            : AnyLayout(HStackLayout())
        layout {
            Button(action: onOpen) {
                VStack(alignment: .leading, spacing: 6) {
                    Label("Ad blocker", systemImage: "shield.lefthalf.filled")
                        .font(.headline)
                    Text(status)
                        .font(.subheadline.bold())
                        .foregroundStyle(palette.accent)
                    FittingText(
                        text: tile.fractionLine, color: palette.secondary, style: .subheadline,
                        weight: .regular, identifier: "blocker-plain", breaksWords: false
                    )
                }
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .contentShape(Rectangle())
            }
            .highPriorityGesture(
                LongPressGesture(minimumDuration: 0.5).onEnded { _ in onHold() },
                isEnabled: tile.canPause
            )
            .accessibilityLabel("Ad blocker, \(status). \(tile.fractionLine)")
            .accessibilityHint(tile.canPause ? "Opens the ad blocker. Hold to pause it." : "Opens the ad blocker.")
            .modifier(PauseBlockerAction(enabled: tile.canPause, action: onHold))

            Button(action: onInfo) {
                Label("About this percent", systemImage: "info.circle")
                    .labelStyle(.iconOnly)
                    .font(.title2)
                    .foregroundStyle(palette.accent)
                    .frame(minWidth: 44, minHeight: 44)
            }
        }
        .buttonStyle(.plain)
        .padding(AfterglowShape.line)
        .background(palette.panel, in: .rect(cornerRadius: AfterglowShape.tile))
    }
}
