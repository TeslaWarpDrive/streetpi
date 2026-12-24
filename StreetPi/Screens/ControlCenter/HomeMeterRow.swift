import StreetPiCore
import SwiftUI

struct HomeMeterRow: View {
    let meter: HomeMeter
    let selected: Bool
    let select: () -> Void

    @Environment(\.afterglowPalette) private var palette

    var body: some View {
        Button(action: select) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) {
                    thumbnail
                    name.fixedSize().frame(minWidth: 128, alignment: .leading)
                    trend.frame(minWidth: 36, idealWidth: 40, maxWidth: .infinity)
                    reading.fixedSize().frame(minWidth: 58, alignment: .trailing)
                    chevron
                }
                HStack(spacing: 6) {
                    thumbnail
                    VStack(alignment: .leading, spacing: 3) {
                        HStack {
                            name.fixedSize()
                            Spacer(minLength: 6)
                            reading.fixedSize()
                        }
                        trend
                    }
                    chevron
                }
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        thumbnail
                        Spacer()
                        chevron
                    }
                    name
                    trend
                    reading
                }
            }
            .foregroundStyle(selected ? Color.black : palette.ink)
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
            .background(selected ? StreetColor.rgb(0xFFF6E4) : Color.clear, in: .rect(cornerRadius: 16))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(meter.id.title)
        .accessibilityValue(meter.figure)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityHint("Shows this meter’s history.")
        .reportsLayout("home-meter-\(meter.id.rawValue)")
    }

    private var thumbnail: some View {
        PiHousing(kind: meter.id)
            .frame(width: meter.id == .disk ? 24 : 32, height: meter.id == .temperature ? 32 : 27)
            .frame(width: 34)
    }

    private var name: some View {
        HStack(spacing: 5) {
            Text(meter.id.title)
                .font(.headline)
                .fixedSize(horizontal: false, vertical: true)
            if selected {
                Image(systemName: "checkmark.circle")
                    .font(.body.bold())
                    .accessibilityHidden(true)
            }
        }
    }

    private var reading: some View {
        Text(meter.figure)
            .font(meter.reading == nil ? .subheadline : .title3.bold().monospacedDigit())
            .fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder
    private var trend: some View {
        if meter.points.isEmpty {
            Color.clear.frame(height: 0)
        } else {
            HomeTrend(meter: meter, color: selected ? .black : palette.accent)
        }
    }

    private var chevron: some View {
        Image(systemName: "chevron.forward")
            .font(.subheadline.bold())
            .foregroundStyle(selected ? Color.black : palette.tertiary)
            .accessibilityHidden(true)
    }
}
