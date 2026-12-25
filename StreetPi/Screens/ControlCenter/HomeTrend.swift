import StreetPiCore
import SwiftUI

/// Both charts use the same 24 hourly slots. Break the line across gaps in a partial report.
struct HomeTrend: View {
    let meter: HomeMeter
    let color: Color
    var detailed = false

    var body: some View {
        Canvas { context, size in
            guard let stats = meter.statistics else { return }
            let inset: CGFloat = detailed ? 6 : 2
            let height = size.height - inset * 2
            let width = size.width - inset * 2
            let span = stats.peak.value - stats.low
            func position(_ point: MetricPoint) -> CGPoint {
                let fraction = span > 0 ? (point.value - stats.low) / span : 0.5
                return CGPoint(
                    x: inset + width * (CGFloat(point.hour) + 0.5) / 24,
                    y: inset + height * (1 - CGFloat(fraction))
                )
            }

            if detailed {
                for row in 0...3 {
                    let y = inset + height * CGFloat(row) / 3
                    var grid = Path()
                    grid.move(to: CGPoint(x: 0, y: y))
                    grid.addLine(to: CGPoint(x: size.width, y: y))
                    context.stroke(grid, with: .color(.white.opacity(0.15)), lineWidth: 0.8)
                }
                let peak = position(stats.peak)
                var guide = Path()
                guide.move(to: peak)
                guide.addLine(to: CGPoint(x: peak.x, y: size.height - inset))
                context.stroke(guide, with: .color(color.opacity(0.7)), style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
            }

            var trace = Path()
            var previous: MetricPoint?
            for point in meter.points {
                let next = position(point)
                if let previous, point.hour == previous.hour + 1 {
                    trace.addLine(to: next)
                    if detailed {
                        let start = position(previous)
                        var fill = Path()
                        fill.move(to: start)
                        fill.addLine(to: next)
                        fill.addLine(to: CGPoint(x: next.x, y: size.height - inset))
                        fill.addLine(to: CGPoint(x: start.x, y: size.height - inset))
                        fill.closeSubpath()
                        context.fill(fill, with: .color(color.opacity(0.13)))
                    }
                } else {
                    trace.move(to: next)
                }
                let radius: CGFloat = detailed ? 2 : 1
                let dot = CGRect(x: next.x - radius, y: next.y - radius, width: radius * 2, height: radius * 2)
                context.fill(Path(ellipseIn: dot), with: .color(color))
                previous = point
            }
            let style = StrokeStyle(lineWidth: detailed ? 2.6 : 1.7, lineCap: .round, lineJoin: .round)
            context.stroke(trace, with: .color(color), style: style)
            if detailed {
                let peak = position(stats.peak)
                let ring = Path(ellipseIn: CGRect(x: peak.x - 4, y: peak.y - 4, width: 8, height: 8))
                context.fill(ring, with: .color(.black))
                context.stroke(ring, with: .color(color), lineWidth: 2.5)
            }
        }
        .frame(height: detailed ? 126 : 22)
        .accessibilityHidden(true)
    }
}
