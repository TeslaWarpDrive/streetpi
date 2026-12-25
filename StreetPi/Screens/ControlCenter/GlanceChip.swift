import SwiftUI

/// A round icon chip on the panel. It grows with the text size.
struct GlanceChip: View {
    var symbol: String

    @Environment(\.afterglowPalette) private var palette
    @ScaledMetric(relativeTo: .body) private var side: CGFloat = 40

    var body: some View {
        Image(systemName: symbol)
            .font(.body)
            .foregroundStyle(palette.accent)
            .frame(width: side, height: side)
            .background(palette.panelRaised, in: Circle())
            .accessibilityHidden(true)
    }
}
