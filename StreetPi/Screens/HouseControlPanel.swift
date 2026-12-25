import StreetPiCore
import SwiftUI

struct HouseControlPanel: View {
    let service: PiService
    let readings: ServiceReadings
    let onAction: (HouseholdAction) -> Void
    @Environment(SecureConnections.self) private var connections: SecureConnections?
    @State private var selected: HouseMonitor?

    var body: some View {
        let actions = HouseControl.actions(for: service)
        if readings.source == .home, connections?.addresses[.houseControl] != nil, !actions.isEmpty {
            VStack(alignment: .leading, spacing: Rhythm.tight) {
                if let result = connections?.result, applies(result.control, actions: actions) {
                    ActionNoticeBanner(notice: result.notice, theme: .house)
                }
                ForEach(actions, id: \.title) { action in
                    HomeActionButton(title: action.title, theme: .house) { onAction(.houseControl(action)) }
                }
                if service == .kuma {
                    let monitors = HouseMonitor.available(on: readings.board)
                    if !monitors.isEmpty {
                        Menu("Choose a monitor", systemImage: "checklist") {
                            ForEach(monitors) { monitor in
                                Button("\(monitor.section) · \(monitor.name)") { selected = monitor }
                            }
                        }
                        .frame(minHeight: 44)
                        if let selected, monitors.contains(selected) {
                            Text("\(selected.section) · \(selected.name)")
                                .font(.headline)
                            ForEach(MonitorOperation.allCases, id: \.self) { operation in
                                HomeActionButton(title: operation.title, theme: .house) {
                                    onAction(.houseControl(.monitor(selected, operation)))
                                }
                            }
                        }
                    }
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .controlPlate(theme: .house)
            .disabled(connections?.result?.notice.pending == true)
        }
    }

    private func applies(_ control: HouseControl, actions: [HouseControl]) -> Bool {
        if case .monitor = control { return service == .kuma }
        return actions.contains(control)
    }
}
