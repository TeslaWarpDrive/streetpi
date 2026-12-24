import StreetPiCore
import SwiftUI

struct HouseDestinations: View {
    let board: ControlBoard
    let machine: MachineDesk
    let wide: Bool
    let onOpen: (HouseGroup) -> Void
    let onOpenBlocker: () -> Void
    let onPauseBlocker: () -> Void
    let onOpenDevices: () -> Void

    @Environment(\.afterglowPalette) private var palette
    @State private var showMeaning = false

    var body: some View {
        VStack(spacing: 10) {
            BlockerCard(
                tile: board.blocker, onOpen: onOpenBlocker, onHold: onPauseBlocker,
                onInfo: { showMeaning = true }
            )
            .reportsLayout("home-blocker-card")
            .sheet(isPresented: $showMeaning) {
                PercentMeaningSheet(title: "About this percent", text: board.blocker.explainer) {
                    showMeaning = false
                }
            }
            SquareRow(squares: board.squares, onOpen: onOpen)
            BoardColumns(wide: wide) {
                RunningBoardCard(tile: board.running) {
                    onOpen(.piHealth)
                }
                .reportsLayout("home-running-card")
            } trailing: {
                DevicesBoardCard(tile: board.devices, onOpen: onOpenDevices)
                    .reportsLayout("home-devices-card")
            }
            NavigationLink(value: HomeDestination.machine(.containers)) {
                HouseLinkLabel(title: containerTitle, symbol: "shippingbox", identifier: "home-containers-title")
            }
            .reportsLayout("home-containers")
            NavigationLink(value: HomeDestination.services) {
                HouseLinkLabel(
                    title: "Manage Pi services", symbol: "square.grid.2x2",
                    identifier: "home-services-title"
                )
            }
            .accessibilityIdentifier("house-services")
            .reportsLayout("house-services")
            HouseFooter(canPause: board.blocker.canPause)
        }
        .buttonStyle(.plain)
        .foregroundStyle(palette.ink)
    }

    private var containerTitle: String {
        guard machine.containerNote == nil, !machine.containers.isEmpty else { return "Containers" }
        return "Running containers (\(machine.containers.count))"
    }
}
