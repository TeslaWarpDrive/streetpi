import StreetPiCore
import SwiftUI

struct HomeMeterRow: View {
    let meter: HomeMeter
    let selected: Bool
    let select: () -> Void

    @Environment(\.afterglowPalette) private var palette
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        Button(action: select) {
            Group {
                if typeSize.isAccessibilitySize {
                    stacked
                } else {
                    compact
                }
            }
            .foregroundStyle(ink)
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

    private var ink: Color { selected ? .black : palette.ink }

    private var compact: some View {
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
            stacked
        }
    }

    private var stacked: some View {
        VStack(alignment: .leading, spacing: AfterglowShape.line) {
            name
                .frame(maxWidth: .infinity, alignment: .leading)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: AfterglowShape.tight) {
                    thumbnail
                    Spacer(minLength: 0)
                    reading.fixedSize()
                    chevron
                }
                VStack(alignment: .leading, spacing: AfterglowShape.tight) {
                    HStack {
                        thumbnail
                        Spacer()
                        chevron
                    }
                    reading
                }
            }
            .imageScale(.small)
            .reportsLayout("home-reading-\(meter.id.rawValue)")
            if !meter.points.isEmpty {
                trend
                    .reportsLayout("home-trend-\(meter.id.rawValue)")
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private var thumbnail: some View {
        PiHousing(kind: meter.id)
            .frame(width: meter.id == .disk ? 24 : 32, height: meter.id == .temperature ? 32 : 27)
            .frame(width: 34)
    }

    private var name: some View {
        HStack(spacing: 5) {
            HomeWord.meter(meter.id, color: ink)
                .reportsLayout("home-name-\(meter.id.rawValue)")
            check
        }
    }

    @ViewBuilder
    private var check: some View {
        if selected {
            Image(systemName: "checkmark.circle")
                .font(.body.bold())
                .fixedSize()
                .accessibilityHidden(true)
                .reportsLayout("home-check-\(meter.id.rawValue)")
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
