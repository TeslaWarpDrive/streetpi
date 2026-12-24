import StreetPiCore
import SwiftUI

/// The artwork and controls share one coordinate system, including the tilt.
struct PiLocatorBoard: View {
    let meters: [HomeMeter]
    let selected: HistoryKind
    let select: (HistoryKind) -> Void

    var body: some View {
        GeometryReader { proxy in
            let scale = proxy.size.width / 360
            ZStack(alignment: .topLeading) {
                PiCircuitBoard()
                    .frame(width: 310 * scale, height: 170 * scale)
                    .offset(x: -5 * scale, y: -10 * scale)
                ForEach(meters) { meter in
                    let rect = housing(meter.id)
                    Button {
                        select(meter.id)
                    } label: {
                        Label {
                            Text(meter.id.title)
                        } icon: {
                            PiHousing(kind: meter.id, selected: selected == meter.id)
                                .frame(width: rect.width * scale, height: rect.height * scale)
                        }
                        .labelStyle(.iconOnly)
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(meter.id.title)
                    .accessibilityValue(meter.figure)
                    .accessibilityAddTraits(selected == meter.id ? .isSelected : [])
                    .accessibilityHint("Shows this meter’s history.")
                    .position(x: rect.midX * scale, y: rect.midY * scale)
                }
            }
            .frame(width: 300 * scale, height: 150 * scale, alignment: .topLeading)
            .transformEffect(CGAffineTransform(a: 1, b: 0.10, c: -0.24, d: 1, tx: 45 * scale, ty: 9 * scale))
        }
        .aspectRatio(360 / 198, contentMode: .fit)
    }

    private func housing(_ kind: HistoryKind) -> CGRect {
        switch kind {
        case .temperature: CGRect(x: 26, y: 25, width: 88, height: 88)
        case .processor: CGRect(x: 130, y: 21, width: 60, height: 50)
        case .memory: CGRect(x: 130, y: 83, width: 60, height: 50)
        case .disk: CGRect(x: 205, y: 41, width: 50, height: 68)
        }
    }
}
