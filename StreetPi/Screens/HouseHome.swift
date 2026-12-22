import StreetPiCore
import SwiftUI

/// House control center. The tiles read a `ControlBoard`, so a later source can replace the fixture.
struct HouseHome: View {
    var board: ControlBoard
    var alertCount: Int
    var wide: Bool
    var onRefresh: @MainActor () async -> Void
    var onAlerts: () -> Void
    var onSettings: () -> Void
    var onOpen: (HouseGroup) -> Void
    var onOpenBlocker: () -> Void
    var onPauseBlocker: () -> Void
    var onOpenDevices: () -> Void
    var onOpenMonitors: () -> Void = {}
    var actionNotice: ActionNotice?

    @Environment(\.afterglowPalette) private var palette
    @State private var showMeaning = false

    var body: some View {
        scrolling
            .refreshable {
                await refresh()
            }
        .sheet(isPresented: $showMeaning) {
            PercentMeaningSheet(title: "About this percent", text: board.blocker.explainer) {
                showMeaning = false
            }
        }
        .containerBackground(palette.ground, for: .navigation)
        .background(palette.ground.ignoresSafeArea())
    }

    private var column: some View {
        VStack(alignment: .leading, spacing: gap) {
            HouseTitleBar(alertCount: alertCount, onAlerts: onAlerts, onSettings: onSettings)
            if let actionNotice {
                ActionNoticeBanner(notice: actionNotice, theme: .house)
            }
            StatusPill(
                title: board.headline,
                accentWord: HeadlineAccent.word(in: board.headline),
                checkedLine: board.checkedLine,
                tone: board.tone
            )
            .padding(.bottom, AfterglowShape.tight)
            BoardColumns(wide: wide) {
                BlockerCard(
                    tile: board.blocker,
                    onOpen: onOpenBlocker,
                    onHold: onPauseBlocker,
                    onInfo: { showMeaning = true }
                )
                .reportsLayout("home-blocker-card")
            } trailing: {
                PiBoardCard(tile: board.pi) {
                    onOpen(.piHealth)
                }
                .reportsLayout("home-pi-card")
            }
            SquareRow(squares: board.squares, onOpen: onOpen)
            NavigationLink(value: HomeDestination.services) {
                HStack {
                    Label("Manage Pi services", systemImage: "square.grid.2x2")
                        .font(.headline)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: AfterglowShape.tight)
                    Image(systemName: "chevron.forward")
                        .accessibilityHidden(true)
                }
                .foregroundStyle(palette.accent)
                .padding(.horizontal, AfterglowShape.panelPadding)
                .padding(.vertical, AfterglowShape.tight)
                .frame(minHeight: 44)
                .background(palette.panelRaised, in: .rect(cornerRadius: AfterglowShape.tile))
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("house-services")
            .reportsLayout("house-services")
            BoardColumns(wide: wide) {
                MonitorBoardCard(tile: board.monitors, onOpen: onOpenMonitors)
                    .reportsLayout("home-monitor-card")
            } trailing: {
                BackupBoardCard(tile: board.backups) {
                    onOpen(.backups)
                }
                .reportsLayout("home-backup-card")
            }
            BoardColumns(wide: wide) {
                RunningBoardCard(tile: board.running) {
                    onOpen(.piHealth)
                }
                .reportsLayout("home-running-card")
            } trailing: {
                DevicesBoardCard(tile: board.devices, onOpen: onOpenDevices)
                    .reportsLayout("home-devices-card")
            }
            HouseFooter()
        }
    }

    private var scrolling: some View {
        ScrollView {
            FitOfferedWidth(maxWidth: wide ? 880 : nil) {
                column
                    .padding(.horizontal, wide ? AfterglowShape.page : edge)
                    .padding(.top, AfterglowShape.tight)
                    .padding(.bottom, AfterglowShape.block)
            }
        }
        .scrollIndicators(.hidden)
        .background {
            if wide == false {
                Color.clear.endsAboveTabBar()
            }
        }
    }

    /// The phone page edge from the mock. The iPad keeps the wider page margin.
    private let edge: CGFloat = 16

    /// One even gutter between every row, the same as between tiles in a row.
    private var gap: CGFloat {
        wide ? AfterglowShape.line : BoardColumns<EmptyView, EmptyView>.phoneGap
    }

    private func refresh() async {
        await onRefresh()
    }
}

/// The word in a headline that takes the Aurora sheen.
enum HeadlineAccent {
    static func word(in title: String) -> String {
        let folded = title.lowercased()
        let keys = [
            "good", "look", "down", "hot", "paused", "full", "memory",
            "answering", "trouble", "warmer", "yet",
        ]
        for key in keys where folded.contains(key) {
            return key
        }
        return ""
    }
}
