import StreetPiCore
import SwiftUI

struct HomeBench: View {
    let machine: MachineDesk
    let reading: MachineReading?
    let selected: HistoryKind
    let select: (HistoryKind) -> Void
    let onOpenPi: () -> Void
    let onAlerts: () -> Void

    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var expanded = false

    var body: some View {
        let meters = HomeMeter.order.map { HomeMeter($0, reading: reading, series: machine.series) }
        VStack(spacing: 12) {
            AfterglowTileGrid(
                spacing: 10, minimumColumnWidth: 270,
                maximumColumns: expanded || typeSize.isAccessibilitySize ? 1 : 2
            ) {
                HomeLocator(
                    model: machine.modelName, meters: meters, selected: selected,
                    select: select, onOpenPi: onOpenPi, expanded: $expanded
                )
                VStack(spacing: 0) {
                    ForEach(meters) { meter in
                        HomeMeterRow(meter: meter, selected: meter.id == selected) {
                            select(meter.id)
                        }
                        .overlay(alignment: .bottom) {
                            if meter.id != .disk && meter.id != selected {
                                Divider().padding(.leading, 52)
                            }
                        }
                    }
                }
            }
            if let meter = meters.first(where: { $0.id == selected }) {
                HomeMeterDetail(
                    meter: meter, chartNote: machine.chartNote, alertCount: machine.alerts.count,
                    onOpenPi: onOpenPi, onAlerts: onAlerts
                )
            }
        }
    }
}
