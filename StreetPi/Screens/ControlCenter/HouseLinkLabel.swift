import SwiftUI

struct HouseLinkLabel: View {
    let title: String
    let symbol: String
    let identifier: String
    @Environment(\.afterglowPalette) private var palette

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack {
                Label {
                    name
                } icon: {
                    icon
                }
                .fixedSize()
                Spacer(minLength: AfterglowShape.tight)
                chevron
            }
            .padding(.horizontal, AfterglowShape.panelPadding)

            // Leave the entire text line available to words like “containers”.
            VStack(alignment: .leading, spacing: AfterglowShape.tight) {
                HStack {
                    icon
                    Spacer()
                    chevron
                }
                name
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, AfterglowShape.tight)
        }
        .foregroundStyle(palette.accent)
        .padding(.vertical, AfterglowShape.tight)
        .frame(minHeight: 56)
        .background(palette.panel, in: .rect(cornerRadius: AfterglowShape.tile))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
    }

    private var name: some View {
        FittingText(
            text: title, color: palette.accent, style: .headline, weight: .semibold,
            identifier: identifier
        )
    }

    private var icon: some View {
        Image(systemName: symbol)
            .font(.headline)
            .accessibilityHidden(true)
    }

    private var chevron: some View {
        Image(systemName: "chevron.forward")
            .accessibilityHidden(true)
    }
}
