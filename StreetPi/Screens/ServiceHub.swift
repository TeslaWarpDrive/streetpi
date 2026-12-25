import StreetPiCore
import SwiftUI

struct ServiceHub: View {
    let readings: ServiceReadings
    let wide: Bool
    @State private var needsAttention = false
    @Environment(\.afterglowPalette) private var palette
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        let flagged = needsAttention ? servicesNeedingAttention : []
        ControlScreen(wide: wide) {
            ServiceRefresh(readings: readings)
            Toggle("Only checks needing attention", isOn: $needsAttention)
                .font(.subheadline)
                .fixedSize(horizontal: false, vertical: true)
                .frame(minHeight: 44)
            if needsAttention && flagged.isEmpty {
                Text("No matching checks. Services without a monitor are not included.")
                    .foregroundStyle(palette.secondary)
            }
            ForEach(PiService.Section.allCases) { section in
                let members = needsAttention ? section.services.filter(flagged.contains) : section.services
                if !members.isEmpty {
                    KickerLabel(text: section.rawValue)
                        .accessibilityAddTraits(.isHeader)
                        .padding(.top, Rhythm.tight)
                    AfterglowTileGrid(
                        spacing: Rhythm.line, minimumColumnWidth: 145,
                        maximumColumns: type.isAccessibilitySize ? 1 : 3
                    ) {
                        ForEach(members) { service in
                            entry(service)
                        }
                    }
                }
            }
        }
        .navigationTitle("Pi services")
    }

    private var servicesNeedingAttention: Set<PiService> {
        Set(PiService.allCases.filter { service in
            readings.report(service).checks.contains { $0.state != .responding }
        })
    }

    private func entry(_ service: PiService) -> some View {
        let report = readings.report(service)
        let trouble = report.checks.contains { $0.state == .notResponding }
        let waiting = report.checks.contains { $0.state != .responding }
        let summary = waiting ? report.summary : readings.summary(report)
        return NavigationLink(value: HomeDestination.service(service)) {
            VStack(alignment: .leading, spacing: Rhythm.tight) {
                HStack {
                    Image(systemName: service.symbol)
                        .foregroundStyle(palette.accent)
                    Spacer()
                    Image(systemName: "chevron.forward")
                        .font(.footnote)
                        .foregroundStyle(palette.tertiary)
                }
                .accessibilityHidden(true)
                Text(service.rawValue)
                    .font(.headline)
                    .foregroundStyle(palette.ink)
                Text(summary)
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(trouble ? palette.problem : waiting ? palette.attention : palette.secondary)
            }
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            .controlPlate(theme: .house)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(service.rawValue)
        .accessibilityValue(summary)
        .accessibilityIdentifier("service-\(service.rawValue)")
    }
}
