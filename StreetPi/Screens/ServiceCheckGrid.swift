import StreetPiCore
import SwiftUI

struct ServiceCheckGrid: View {
    let report: ServiceReport
    let now: Date
    @State private var troubleOnly = false
    @Environment(\.afterglowPalette) private var palette
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        VStack(alignment: .leading, spacing: Rhythm.line) {
            if report.service == .kuma {
                Toggle("Hide passing checks", isOn: $troubleOnly)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(minHeight: 44)
            }
            KickerLabel(text: report.summary)
                .accessibilityAddTraits(.isHeader)
            let checks = troubleOnly ? report.checks.filter { $0.state != .responding } : report.checks
            if checks.isEmpty && !report.checks.isEmpty {
                Text("All reported checks passed.")
                    .foregroundStyle(palette.secondary)
            }
            AfterglowTileGrid(
                spacing: Rhythm.line, minimumColumnWidth: 145,
                maximumColumns: type.isAccessibilitySize ? 1 : 3
            ) {
                ForEach(checks) { check in
                    card(check)
                }
            }
        }
    }

    private func card(_ check: ServiceCheck) -> some View {
        VStack(alignment: .leading, spacing: Rhythm.tight) {
            if check.role == .local || check.role == .external {
                KickerLabel(text: check.role == .local ? "Local" : "Public")
            }
            Label(check.word, systemImage: AfterglowSymbol.status(check.tone))
                .font(.headline)
                .foregroundStyle(palette.tone(check.tone))
            Text(check.name)
                .font(.subheadline)
                .foregroundStyle(palette.ink)
            if let beat = check.beat {
                if let milliseconds = beat.milliseconds, beat.status == 1 {
                    Text("\(milliseconds) ms")
                        .font(.headline.monospacedDigit())
                }
                Text(beat.time.formatted(date: .abbreviated, time: .standard))
                    .monospacedDigit()
                if check.state == .responding, let missed = check.lastFailure, missed < beat.time {
                    Text("Back up. Last down \(AgePhrase.english(from: missed, to: now)).")
                } else if check.state != .responding, let success = check.lastSuccess {
                    Text("Last up \(AgePhrase.english(from: success, to: now)).")
                }
            }
        }
        .font(.footnote)
        .foregroundStyle(palette.secondary)
        .fixedSize(horizontal: false, vertical: true)
        .controlPlate(theme: .house)
        .accessibilityElement(children: .combine)
    }
}
