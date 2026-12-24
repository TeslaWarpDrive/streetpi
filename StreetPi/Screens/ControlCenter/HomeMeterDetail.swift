import StreetPiCore
import SwiftUI

struct HomeMeterDetail: View {
    let meter: HomeMeter
    let chartNote: String?
    let alertCount: Int
    let onOpenPi: () -> Void
    let onAlerts: () -> Void

    @Environment(\.afterglowPalette) private var palette
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 26)
        VStack(alignment: .leading, spacing: 12) {
            ViewThatFits(in: .horizontal) {
                HStack {
                    title
                    Spacer(minLength: 8)
                    range
                }
                VStack(alignment: .leading) {
                    title
                    range
                }
            }
            Label(current, systemImage: "waveform.path.ecg")
                .font(.headline.monospacedDigit())
                .foregroundStyle(palette.ink)
            if let chartNote {
                Text(chartNote)
                    .font(.subheadline)
                    .foregroundStyle(palette.secondary)
            }
            HomeMeterHistory(meter: meter)
            actions
        }
        .fixedSize(horizontal: false, vertical: true)
        .foregroundStyle(palette.ink)
        .padding(AfterglowShape.panelPadding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(StreetColor.rgb(0x192332), in: shape)
        .overlay { shape.strokeBorder(palette.hairlineInteractive) }
    }

    private var current: String {
        if meter.id == .temperature, let value = meter.reading {
            return "\(meter.figure) · \(PiWarmth.word(celsius: value))"
        }
        return meter.figure
    }

    private var title: some View {
        Text(meter.id.title)
            .font(.title2.bold())
            .accessibilityAddTraits(.isHeader)
    }

    private var range: some View {
        Text("Last 24 hours")
            .font(.subheadline.weight(.medium))
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(.black.opacity(0.3), in: Capsule())
    }

    private var actions: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: 10))
            : AnyLayout(HStackLayout(spacing: 10))
        let shape = RoundedRectangle(cornerRadius: 16)
        return layout {
            Button(action: onOpenPi) {
                Label("Pi health", systemImage: "cpu")
                    .frame(maxWidth: .infinity, minHeight: 50)
                    .foregroundStyle(Color.black)
                    .background(palette.attention, in: shape)
            }
            Button(action: onAlerts) {
                Label(alertCount > 0 ? "Alerts (\(alertCount))" : "Alerts", systemImage: "bell")
                    .frame(maxWidth: .infinity, minHeight: 50)
                    .overlay { shape.strokeBorder(palette.secondary.opacity(0.6)) }
                    .contentShape(shape)
            }
        }
        .buttonStyle(.plain)
        .font(.headline)
        .reportsLayout("home-meter-actions")
    }
}
