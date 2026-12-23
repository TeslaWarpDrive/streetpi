import StreetPiCore
import SwiftUI

struct BackupBoardCard: View {
    var tile: BackupTile
    var onOpen: () -> Void

    @Environment(\.afterglowPalette) private var palette
    // Leave room for "unavailable" beside the chip, or put the chip above the words.
    @ScaledMetric(relativeTo: .subheadline) private var detailWidth: CGFloat = 84

    var body: some View {
        Button(action: onOpen) {
            BoardPanel {
                HouseGlance(title: "Backups", symbol: "externaldrive.badge.timemachine", detailWidth: detailWidth) {
                    FittingText(
                        text: detail,
                        color: palette.secondary,
                        style: .subheadline,
                        weight: .regular,
                        identifier: "backup-status",
                        breaksWords: false
                    )
                    .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Backups. \(detail)")
    }

    /// The sample sentence stays off the tile. Live copy uses the status line.
    private var detail: String {
        if tile.line.contains("succeeded") || tile.figure == "Copied" {
            return "Copy time unavailable"
        }
        if tile.line.isEmpty {
            return tile.figure
        }
        return tile.line
    }
}
