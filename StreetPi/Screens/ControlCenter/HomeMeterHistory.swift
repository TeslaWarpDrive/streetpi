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
            HStack(alignment: .top) {
                VStack(spacing: 6) {
                    HomeTrend(meter: meter, color: palette.attention, detailed: true)
                        .reportsLayout("home-day-chart")
                    HStack {
                        Text("Earlier")
                        Spacer(minLength: 8)
                        Text("Later")
                    }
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
            .accessibilityHidden(true)
        } else {
            Text("No history for this meter yet.")
                .font(.subheadline)
                .foregroundStyle(palette.secondary)
        }
    }
}
