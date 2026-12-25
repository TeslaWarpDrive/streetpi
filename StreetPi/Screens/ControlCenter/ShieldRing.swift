import SwiftUI

/// A full ring with a shield in the middle. On the lavender card the arc is the ground color, as in the mock.
struct ShieldRing: View {
    var fraction: Double

    @Environment(\.afterglowPalette) private var palette

    var body: some View {
        GeometryReader { proxy in
            let line = max(3, proxy.size.width * 0.1)
            ZStack {
                Circle()
                    .stroke(palette.ground.opacity(0.22), lineWidth: line)
                Circle()
                    .trim(from: 0, to: clamped)
                    .stroke(palette.ground, style: StrokeStyle(lineWidth: line, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Image(systemName: "checkmark.shield.fill")
                    .font(.body)
                    .foregroundStyle(palette.ground)
                    .accessibilityHidden(true)
            }
            .padding(line / 2)
        }
        .accessibilityHidden(true)
    }

    private var clamped: Double {
        min(max(fraction, 0), 1)
    }
}
