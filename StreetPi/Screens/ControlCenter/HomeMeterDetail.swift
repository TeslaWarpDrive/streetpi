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
                    title.fixedSize()
                    Spacer(minLength: 8)
                    range.fixedSize()
                }
                VStack(alignment: .leading) {
                    title
                    range
                }
            }
            current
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

    @ViewBuilder
    private var current: some View {
        if meter.id == .temperature, let value = meter.reading {
            let warmth = PiWarmth.word(celsius: value)
            ViewThatFits(in: .horizontal) {
                Label("\(meter.figure) · \(warmth)", systemImage: "waveform.path.ecg")
                    .fixedSize()
                VStack(alignment: .leading, spacing: AfterglowShape.tight) {
                    Label(meter.figure, systemImage: "waveform.path.ecg")
                    Text(warmth)
                }
            }
        } else {
            Label(meter.figure, systemImage: "waveform.path.ecg")
        }
    }

    private var title: some View {
        HomeWord.detail(meter.id, color: palette.ink)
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
        let layout = typeSize >= .xxLarge
            ? AnyLayout(VStackLayout(spacing: 10))
            : AnyLayout(HStackLayout(spacing: 10))
        let shape = RoundedRectangle(cornerRadius: 16)
        return layout {
            Button(action: onOpenPi) {
                actionLabel("Pi health", symbol: "cpu")
                    .frame(maxWidth: .infinity, minHeight: 50)
                    .foregroundStyle(Color.black)
                    .background(palette.attention, in: shape)
            }
            Button(action: onAlerts) {
                actionLabel(alertCount > 0 ? "Alerts (\(alertCount))" : "Alerts", symbol: "bell")
                    .frame(maxWidth: .infinity, minHeight: 50)
                    .overlay { shape.strokeBorder(palette.secondary.opacity(0.6)) }
                    .contentShape(shape)
            }
        }
        .buttonStyle(.plain)
        .font(.headline)
        .reportsLayout("home-meter-actions")
    }

    private func actionLabel(_ title: String, symbol: String) -> some View {
        let label = Label(title, systemImage: symbol)
        return ViewThatFits(in: .horizontal) {
            label.fixedSize()
            label.labelStyle(.titleOnly)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(typeSize.isAccessibilitySize ? AfterglowShape.line : 0)
    }
}
