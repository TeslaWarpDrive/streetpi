import SwiftUI

struct HouseLinkLabel: View {
    let title: String
    let symbol: String
    @Environment(\.afterglowPalette) private var palette

    var body: some View {
        HStack {
            Label(title, systemImage: symbol)
                .font(.headline)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: AfterglowShape.tight)
            Image(systemName: "chevron.forward")
                .accessibilityHidden(true)
        }
        .foregroundStyle(palette.accent)
        .padding(.horizontal, AfterglowShape.panelPadding)
        .padding(.vertical, AfterglowShape.tight)
        .frame(minHeight: 56)
        .background(palette.panel, in: .rect(cornerRadius: AfterglowShape.tile))
    }
}
