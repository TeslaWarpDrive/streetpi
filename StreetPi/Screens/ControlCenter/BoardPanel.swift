import SwiftUI

/// A solid Aurora panel.
/// It fills the height its row offers, so two panels side by side end on the same line.
struct BoardPanel<Content: View>: View {
    var inset: CGFloat = AfterglowShape.line
    @ViewBuilder var content: Content

    @Environment(\.afterglowPalette) private var palette

    var body: some View {
        content
            .padding(inset)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background {
                RoundedRectangle(cornerRadius: AfterglowShape.panel, style: .continuous)
                    .fill(palette.panel)
            }
            .overlay {
                RoundedRectangle(cornerRadius: AfterglowShape.panel)
                    .strokeBorder(palette.hairline, lineWidth: 1)
            }
    }
}
