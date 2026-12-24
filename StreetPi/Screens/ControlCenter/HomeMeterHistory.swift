import StreetPiCore
import SwiftUI

struct HomeMeterHistory: View {
    let meter: HomeMeter
    @Environment(\.afterglowPalette) private var palette
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        if let stats = meter.statistics {
            let figures = typeSize >= .xxLarge
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6))
                : AnyLayout(HStackLayout(spacing: 12))
            figures {
                Text("Avg \(meter.formatted(stats.average))")
                Text("Low \(meter.formatted(stats.low))")
                Text("Peak \(meter.formatted(stats.peak.value))")
                    .foregroundStyle(palette.attention)
                    .bold()
            }
            .font(.subheadline.monospacedDigit())
            .foregroundStyle(palette.secondary)
            .fixedSize(horizontal: false, vertical: true)
            .reportsLayout("home-day-stats")
            .padding(.bottom, typeSize.isAccessibilitySize ? AfterglowShape.line : 0)

            HStack(alignment: .top) {
                VStack(spacing: typeSize.isAccessibilitySize ? AfterglowShape.panelPadding : AfterglowShape.tight) {
                    HomeTrend(meter: meter, color: palette.attention, detailed: true)
                        .reportsLayout("home-day-chart")
                    timeLabels
                        .reportsLayout("home-day-times")
                }
                if !typeSize.isAccessibilitySize && stats.low < stats.peak.value {
                    VStack(alignment: .trailing) {
                        Text(meter.formatted(stats.peak.value))
                        Spacer()
                        Text(meter.formatted(stats.low))
                    }
                    .frame(height: 126)
                }
            }
            .font(.caption.monospacedDigit())
            .foregroundStyle(palette.secondary)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityHidden(true)
        } else {
            Text("No history for this meter yet.")
                .font(.subheadline)
                .foregroundStyle(palette.secondary)
        }
    }

    private var timeLabels: some View {
        ViewThatFits(in: .horizontal) {
            HStack {
                Text("Earlier").fixedSize()
                Spacer(minLength: 8)
                Text("Later").fixedSize()
            }
            VStack(spacing: AfterglowShape.tight) {
                Text("Earlier").frame(maxWidth: .infinity, alignment: .leading)
                Text("Later").frame(maxWidth: .infinity, alignment: .trailing)
            }
        }
    }
}
