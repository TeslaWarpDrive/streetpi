import StreetPiCore
import SwiftUI

struct ServiceRefresh: View {
    let readings: ServiceReadings
    @State private var checking = false
    @State private var result: ServiceReadings.Result?
    @Environment(\.afterglowPalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        VStack(alignment: .leading, spacing: Rhythm.tight) {
            let layout = type.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: Rhythm.line))
                : AnyLayout(HStackLayout(spacing: Rhythm.line))
            layout {
                VStack(alignment: .leading, spacing: Rhythm.tight) {
                    Text(readings.source.rawValue)
                        .font(.headline)
                        .foregroundStyle(palette.ink)
                    Text(status)
                        .font(.subheadline.monospacedDigit())
                        .foregroundStyle(palette.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if readings.source.live {
                    readButton
                        .disabled(checking)
                }
            }
            if let result, readings.source.live {
                Text(result.rawValue)
                    .foregroundStyle(palette.secondary)
                    .font(.footnote)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .task(id: checking) {
            guard checking else { return }
            let reply = await readings.readKuma()
            if !Task.isCancelled { result = reply }
            checking = false
        }
        .onChange(of: readings.source) {
            checking = false
            result = nil
        }
    }

    private var status: String {
        guard readings.source.live else { return "Pull down to refresh the connection." }
        if readings.board?.isMissing == true { return StatusPageCopy.notSetUpDetail }
        guard let readAt = readings.board?.readAt else { return "No status page reading yet." }
        return "Kuma read \(readAt.formatted(date: .abbreviated, time: .standard))"
    }

    @ViewBuilder
    private var readButton: some View {
        if #available(iOS 26, *) {
            button.buttonStyle(.glass)
        } else {
            button.buttonStyle(.bordered)
        }
    }

    private var button: some View {
        Button {
            result = nil
            checking = true
        } label: {
            Label {
                Text(checking ? "Reading…" : "Read Kuma")
                    .fixedSize(horizontal: false, vertical: true)
            } icon: {
                Image(systemName: "arrow.clockwise")
                    .symbolEffect(.rotate, options: .repeating, isActive: checking && !reduceMotion)
                    .accessibilityHidden(true)
            }
            .font(.subheadline.bold())
            .frame(minHeight: 44)
        }
        .accessibilityHint("Reads the latest results. Kuma runs checks on its own schedule.")
    }
}
