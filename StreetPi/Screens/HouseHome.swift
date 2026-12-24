import StreetPiCore
import SwiftUI

struct HouseHome: View {
    let board: ControlBoard
    let machine: MachineDesk
    let machineReading: MachineReading?
    let wide: Bool
    let onRefresh: @MainActor () async -> Void
    let onAlerts: () -> Void
    let onSettings: () -> Void
    let onOpen: (HouseGroup) -> Void
    let onOpenBlocker: () -> Void
    let onPauseBlocker: () -> Void
    let onOpenDevices: () -> Void
    let onOpenMonitors: () -> Void
    let actionNotice: ActionNotice?

    @Environment(\.afterglowPalette) private var palette
    @Environment(\.dynamicTypeSize) private var typeSize

    // Follow the first available reading as data arrives, until a person chooses a meter.
    @State private var choice: HistoryKind?

    var body: some View {
        let compact = !wide && typeSize < .xxLarge
        ScrollView {
            FitOfferedWidth(maxWidth: wide ? 1024 : nil) {
                VStack(alignment: .leading, spacing: compact ? AfterglowShape.tight : 10) {
                    HouseTitleBar(alertCount: machine.alerts.count, onAlerts: onAlerts, onSettings: onSettings)
                    if let actionNotice {
                        ActionNoticeBanner(notice: actionNotice, theme: .house)
                    }
                    StatusPill(title: board.headline, checkedLine: board.checkedLine, tone: board.tone)
                    HouseStatusChips(
                        monitors: board.monitors, backups: board.backups, compact: compact,
                        onMonitors: onOpenMonitors, onBackups: { onOpen(.backups) }
                    )
                    if machineReading == nil {
                        Text(board.pi.line)
                            .font(.subheadline)
                            .foregroundStyle(palette.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    HomeBench(
                        machine: machine, reading: machineReading,
                        selected: choice ?? HomeMeter.defaultSelection(for: machineReading),
                        select: { choice = $0 },
                        onOpenPi: { onOpen(.piHealth) }, onAlerts: onAlerts
                    )
                    HouseDestinations(
                        board: board, machine: machine, wide: wide, onOpen: onOpen,
                        onOpenBlocker: onOpenBlocker, onPauseBlocker: onPauseBlocker,
                        onOpenDevices: onOpenDevices
                    )
                }
                .padding(.horizontal, wide ? AfterglowShape.page : 16)
                .padding(.top, compact ? 0 : AfterglowShape.tight)
                .padding(.bottom, AfterglowShape.block)
            }
        }
        .scrollIndicators(.hidden)
        .background {
            if !wide {
                Color.clear.endsAboveTabBar()
            }
        }
        .refreshable { await refresh() }
        .containerBackground(palette.ground, for: .navigation)
        .background(palette.ground.ignoresSafeArea())
    }

    private func refresh() async {
        await onRefresh()
    }
}
