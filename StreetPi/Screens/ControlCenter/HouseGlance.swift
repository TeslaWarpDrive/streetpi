import SwiftUI

/// Icon in a round chip, bold title, and a muted detail. Used by the lower Home tiles.
/// At accessibility sizes the chip sits above the words, so the words keep the full width.
struct HouseGlance<Detail: View>: View {
    var title: String
    var symbol: String
    @ViewBuilder var detail: () -> Detail

    @Environment(\.afterglowPalette) private var palette
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let row = HStack(spacing: AfterglowShape.line) {
            GlanceChip(symbol: symbol)
            words
        }
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                stacked
            } else {
                row
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    private var stacked: some View {
        VStack(alignment: .leading, spacing: AfterglowShape.tight) {
            GlanceChip(symbol: symbol)
            words
        }
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.subheadline.bold())
                .foregroundStyle(palette.ink)
                .fixedSize(horizontal: false, vertical: true)
            detail()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
