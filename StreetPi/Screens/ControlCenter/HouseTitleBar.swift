import SwiftUI

struct HouseTitleBar: View {
    let alertCount: Int
    let onAlerts: () -> Void
    let onSettings: () -> Void

    @Environment(\.afterglowPalette) private var palette
    @Environment(\.afterglowGate) private var gate

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack {
                title.fixedSize()
                Spacer()
                more
            }
            VStack(alignment: .leading, spacing: 4) {
                title
                more
            }
        }
        .foregroundStyle(palette.ink)
    }

    private var title: some View {
        HomeWord.house(color: palette.ink)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
            .reportsLayout("home-title")
    }

    @ViewBuilder
    private var more: some View {
        let menu = Menu {
            Button(alertCount > 0 ? "Alerts (\(alertCount))" : "Alerts", systemImage: "bell", action: onAlerts)
            Button("Settings", systemImage: "gearshape", action: onSettings)
        } label: {
            Label("More", systemImage: "ellipsis")
                .labelStyle(.iconOnly)
                .font(.headline)
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Circle())
        }
        .reportsLayout("home-more")
        if gate.usesSolidPlate {
            menu.background(palette.panelRaised, in: Circle())
        } else if #available(iOS 26, *) {
            menu.glassEffect(.regular.interactive(), in: Circle())
        } else {
            menu.background(.ultraThinMaterial, in: Circle())
        }
    }
}
