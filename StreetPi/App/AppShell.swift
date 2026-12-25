import SwiftUI
import StreetPiCore

struct AppShell: View {
    var section: AppSection
    var screen: HouseScreen
    var now: Date
    var onSection: (AppSection) -> Void
    var desk: DNSDesk = .houseFixture
    var dnsPage: DNSPage?
    var machine: MachineDesk = .houseFixture
    var machinePage: MachinePage?
    var pendingAction: HouseholdAction?
    var actionNotice: ActionNotice?
    var passwordSaved: Bool = true
    var showsSetup: Bool = false
    var dnsProblem: PiholeProblem?
    var sessionActive: Bool = false
    var trustNote: String?
    var onTrustNewCertificate: () -> Void = {}
    var onKeepSavedPin: () -> Void = {}
    var onSettingsSaved: () -> Void = {}
    var onDNSPage: (DNSPage?) -> Void = { _ in }
    var onMachinePage: (MachinePage?) -> Void = { _ in }
    var onPending: (HouseholdAction?) -> Void = { _ in }
    var onConfirm: (HouseholdAction) -> Void = { _ in }
    var onSavePassword: () -> Void = {}
    var onSetupSave: (String) -> Void = { _ in }
    var onSetupCancel: () -> Void = {}
    var onRefresh: @MainActor () async -> Void = {}
    var onReadKuma: @MainActor () async -> ServiceReadings.Result
    var piHost: Binding<String> = .constant(LiveEndpoints.house.netdata.absoluteString)
    var hostNote: String?
    var onCommitHost: () -> Void = {}
    var piNotice: String?
    var machineReading: MachineReading?
    var statusBoard: HouseStatusBoard?
    var statusAddress: String = LiveEndpoints.house.uptimeKuma.absoluteString
    var statusSlug: String = "house"
    var onStatusPage: (String, String) -> Void = { _, _ in }
    var awayStatus: AwayStatus?
    var mailboxAddress: String = ""
    var mailboxTokenSaved: Bool = false
    var onSaveMailbox: (String, String) -> MailboxSaveResult = { _, _ in .failed }
    var onRemoveMailbox: () -> MailboxSaveResult = { .failed }
    var awayLive = false
    var gatewayForm = AwayGatewayForm()

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.streetPiStill) private var still
    @State private var sidebarVisibility: NavigationSplitViewVisibility = .all
    @State private var showAlerts: Bool
    @State private var roomPath: [HomeDestination]
    @State private var showBlocker = false
    @State private var blockerAction: HouseholdAction?

    init(
        section: AppSection,
        screen: HouseScreen,
        now: Date,
        onSection: @escaping (AppSection) -> Void,
        desk: DNSDesk = .houseFixture,
        dnsPage: DNSPage? = nil,
        machine: MachineDesk = .houseFixture,
        machinePage: MachinePage? = nil,
        pendingAction: HouseholdAction? = nil,
        actionNotice: ActionNotice? = nil,
        passwordSaved: Bool = true,
        showsSetup: Bool = false,
        dnsProblem: PiholeProblem? = nil,
        sessionActive: Bool = false,
        trustNote: String? = nil,
        onTrustNewCertificate: @escaping () -> Void = {},
        onKeepSavedPin: @escaping () -> Void = {},
        onSettingsSaved: @escaping () -> Void = {},
        onDNSPage: @escaping (DNSPage?) -> Void = { _ in },
        onMachinePage: @escaping (MachinePage?) -> Void = { _ in },
        onPending: @escaping (HouseholdAction?) -> Void = { _ in },
        onConfirm: @escaping (HouseholdAction) -> Void = { _ in },
        onSavePassword: @escaping () -> Void = {},
        onSetupSave: @escaping (String) -> Void = { _ in },
        onSetupCancel: @escaping () -> Void = {},
        onRefresh: @escaping @MainActor () async -> Void = {},
        onReadKuma: @escaping @MainActor () async -> ServiceReadings.Result = { .unchanged },
        piHost: Binding<String> = .constant(LiveEndpoints.house.netdata.absoluteString),
        hostNote: String? = nil,
        onCommitHost: @escaping () -> Void = {},
        piNotice: String? = nil,
        machineReading: MachineReading? = nil,
        statusBoard: HouseStatusBoard? = nil,
        statusAddress: String = LiveEndpoints.house.uptimeKuma.absoluteString,
        statusSlug: String = "house",
        onStatusPage: @escaping (String, String) -> Void = { _, _ in },
        awayStatus: AwayStatus? = nil,
        mailboxAddress: String = "",
        mailboxTokenSaved: Bool = false,
        onSaveMailbox: @escaping (String, String) -> MailboxSaveResult = { _, _ in .failed },
        onRemoveMailbox: @escaping () -> MailboxSaveResult = { .failed },
        awayLive: Bool = false,
        gatewayForm: AwayGatewayForm = AwayGatewayForm(),
        initialRoom: HouseGroup? = nil,
        initialHomePath: [HomeDestination] = []
    ) {
        self.section = section
        self.screen = screen
        self.now = now
        self.onSection = onSection
        self.desk = desk
        self.dnsPage = dnsPage
        self.machine = machine
        self.machinePage = machinePage
        self.pendingAction = pendingAction
        self.actionNotice = actionNotice
        self.passwordSaved = passwordSaved
        self.showsSetup = showsSetup
        self.dnsProblem = dnsProblem
        self.sessionActive = sessionActive
        self.trustNote = trustNote
        self.onTrustNewCertificate = onTrustNewCertificate
        self.onKeepSavedPin = onKeepSavedPin
        self.onSettingsSaved = onSettingsSaved
        self.onDNSPage = onDNSPage
        self.onMachinePage = onMachinePage
        self.onPending = onPending
        self.onConfirm = onConfirm
        self.onSavePassword = onSavePassword
        self.onSetupSave = onSetupSave
        self.onSetupCancel = onSetupCancel
        self.onRefresh = onRefresh
        self.onReadKuma = onReadKuma
        self.piHost = piHost
        self.hostNote = hostNote
        self.onCommitHost = onCommitHost
        self.piNotice = piNotice
        self.machineReading = machineReading
        self.statusBoard = statusBoard
        self.statusAddress = statusAddress
        self.statusSlug = statusSlug
        self.onStatusPage = onStatusPage
        self.awayStatus = awayStatus
        self.mailboxAddress = mailboxAddress
        self.mailboxTokenSaved = mailboxTokenSaved
        self.onSaveMailbox = onSaveMailbox
        self.onRemoveMailbox = onRemoveMailbox
        self.awayLive = awayLive
        self.gatewayForm = gatewayForm
        _showAlerts = State(initialValue: section == .alerts)
        // Snapshot entry: opens House on one room page.
        _roomPath = State(initialValue: initialHomePath.isEmpty
            ? initialRoom.map { [.room($0)] } ?? []
            : initialHomePath)
    }

    private var theme: StreetTheme { .house }

    private var wide: Bool {
        horizontalSizeClass == .regular
    }

    private var selectedTab: HouseTab {
        HouseTab(section: section)
    }

    private var tabBinding: Binding<HouseTab> {
        Binding(get: { selectedTab }, set: { select($0) })
    }

    private func select(_ tab: HouseTab) {
        if tab == .house {
            roomPath = []
        }
        onSection(tab.section)
    }

    var body: some View {
        // The ground bleeds behind the bar. A sibling that ignores the safe area
        // also pulls the tab pages out of it, and the last line then slides under the bar.
        AfterglowScope(paintsGround: false) { tabShell }
            .background { theme.background.ignoresSafeArea() }
            .overlay {
                if let pendingAction {
                    ActionConfirm(
                        action: pendingAction,
                        theme: theme,
                        onCancel: { onPending(nil) },
                        onConfirm: { onConfirm(pendingAction) }
                    )
                }
            }
            .tint(theme.accent)
            .environment(\.streetPiAway, isAway)
            .environment(\.streetPiReachable, canReachPi)
            .environment(\.streetPiHomeWrites, canReachPi && !isAway)
            .sheet(
                isPresented: Binding(
                    get: { showAlerts && still == false },
                    set: { showAlerts = $0 }
                )
            ) {
                alerts
            }
    }

    /// Compact width uses one system tab bar. Regular width opens directly on the sidebar.
    @ViewBuilder
    private var tabShell: some View {
        if wide {
            NavigationSplitView(columnVisibility: $sidebarVisibility) {
                ShellSidebar(selection: sidebarBinding, theme: theme)
                    .navigationSplitViewColumnWidth(
                        min: dynamicTypeSize.isAccessibilitySize ? 300 : 200,
                        ideal: dynamicTypeSize.isAccessibilitySize ? 380 : 240,
                        max: dynamicTypeSize.isAccessibilitySize ? 440 : 320
                    )
            } detail: {
                page(selectedTab)
            }
            .navigationSplitViewStyle(.balanced)
        } else {
            TabView(selection: tabBinding) {
                ForEach(HouseTab.allCases) { tab in
                    Tab(tab.title, systemImage: tab.symbol, value: tab) {
                        page(tab)
                    }
                }
            }
            .tabViewStyle(.sidebarAdaptable)
        }
    }

    private var sidebarBinding: Binding<HouseTab?> {
        Binding(get: { selectedTab }, set: { tab in
            if let tab { select(tab) }
        })
    }

    private var isAway: Bool {
        awayStatus?.isAway == true
    }

    /// The saved password and the ask decide the form. Callers cannot pass a contradictory offer.
    private var setupCover: SetupCover {
        SetupCover(passwordSaved: passwordSaved, userAsked: showsSetup)
    }

    private var offersSetup: Bool {
        SetupCover.offersSetup(passwordSaved: passwordSaved)
    }

    /// The badge says the Pi is out of reach. Pause, block, and allow wait.
    private var canReachPi: Bool {
        guard let awayStatus else { return true }
        switch awayStatus {
        case .unreachable, .notSetUp:
            return false
        case .reading(_, _, _):
            return true
        }
    }

    private func page(_ tab: HouseTab) -> some View {
        VStack(spacing: 0) {
            if let awayStatus {
                AwayBadgeBar(status: awayStatus, now: now) { select(.settings) }
            }
            if awayLive {
                AwayChip()
            }
            tabPage(tab)
        }
        .background { theme.background.ignoresSafeArea() }
    }

    @ViewBuilder
    private func tabPage(_ tab: HouseTab) -> some View {
        switch tab {
        case .house:
            house(wide: wide)
        case .adBlocker:
            adBlocker(wide: wide)
        case .pi:
            pi(wide: wide)
        case .settings:
            settings
        }
    }

    private func house(wide: Bool) -> some View {
        AfterglowScope {
            NavigationStack(path: $roomPath) {
                houseBody(wide: wide)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                    .toolbar(.hidden, for: .navigationBar)
                    .navigationDestination(for: HomeDestination.self) { destination in
                        homeDetail(destination, wide: wide)
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                            .background(theme.background.ignoresSafeArea())
                            .navigationBarTitleDisplayMode(.inline)
                            .toolbar(.visible, for: .navigationBar)
                    }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .sheet(isPresented: $showBlocker, onDismiss: finishBlockerSheet) {
            blockerSheet()
        }
        .overlay {
            if still && showAlerts {
                alerts
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(theme.background)
            }
        }
    }

    @ViewBuilder
    private func houseBody(wide: Bool) -> some View {
        HouseHome(
            board: houseBoard,
            machine: machine,
            machineReading: machineReading ?? screen.snapshot?.machine,
            wide: wide,
            onRefresh: onRefresh,
            onAlerts: { showAlerts = true },
            onSettings: { roomPath.append(.settings) },
            onOpen: openRoom,
            onOpenBlocker: openBlockerDetail,
            onPauseBlocker: pauseBlocker,
            onOpenDevices: openDevices,
            onOpenMonitors: { openMonitors() },
            actionNotice: isAway ? nil : actionNotice
        )
    }

    /// The Home card opens the shared ad blocker view as a sheet over House.
    private func openBlockerDetail() {
        showBlocker = true
    }

    /// A pause from the sheet closes the sheet first, so the confirm shows on top.
    private func blockerSheet() -> some View {
        AfterglowScope {
            AdBlockerOverview(
                desk: desk,
                theme: theme,
                wide: false,
                onAction: { action in
                    blockerAction = action
                    showBlocker = false
                },
                onClose: { showBlocker = false }
            )
        }
        .presentationDragIndicator(.visible)
    }

    private func finishBlockerSheet() {
        guard let blockerAction else { return }
        self.blockerAction = nil
        onPending(blockerAction)
    }

    /// Away, a hold opens the overview, which says why pausing waits for home.
    private func pauseBlocker() {
        if isAway {
            showBlocker = true
            return
        }
        let board = HouseBoard.make(screen: screen, desk: desk, now: now, piNotice: piNotice)
        guard canReachPi, board.blocker.canPause else { return }
        onPending(.pauseAdBlocking(.thirtySeconds))
    }

    private func openMonitors() {
        roomPath.append(.room(.monitors))
    }

    private func openDevices() {
        roomPath.append(.devices)
    }

    /// Settings and Clients open the Ad blocker tab. That tab is the only setup presenter.
    private func askForSetup(from ask: SetupCover.Ask) {
        let request = SetupCover.request(from: ask)
        if request.openAdBlockerTab {
            onSection(.group(.adBlockerAndDNS))
        }
        if request.showForm {
            onSavePassword()
        }
    }

    @ViewBuilder
    private func homeDetail(_ destination: HomeDestination, wide: Bool) -> some View {
        switch destination {
        case .services:
            ServiceHub(readings: serviceReadings, wide: wide)
                .refreshable { await onRefresh() }
        case .service(let service):
            ServiceDetail(
                service: service, readings: serviceReadings, wide: wide, desk: desk,
                problem: dnsProblem, passwordSaved: passwordSaved, notice: actionNotice,
                onAction: { onPending($0) }, openDNS: openDNS
            )
            .refreshable { await onRefresh() }
        case .devices:
            if let dnsProblem {
                DNSProblemView(
                    problem: dnsProblem,
                    theme: theme,
                    wide: wide,
                    offersSetup: offersSetup,
                    onSavePassword: { askForSetup(from: .clients) },
                    onTrustNewCertificate: onTrustNewCertificate,
                    onKeepSavedPin: onKeepSavedPin
                )
                .navigationTitle("Clients")
            } else {
                DNSPageBody(page: .clients, desk: desk, theme: theme, wide: wide, now: now, onAction: { onPending($0) })
                    .navigationTitle("Clients")
                    .refreshable { await onRefresh() }
            }
        case .settings:
            settingsBody
                .navigationTitle("Settings")
        case .room(.piHealth):
            homeMachinePage(.dashboard, wide: wide)
        case .machine(let page):
            homeMachinePage(page, wide: wide)
        case .room(let group):
            let brief = HouseGuide.detail(group, snapshot: screen.snapshot, status: statusBoard)
            GroupDashboard(
                theme: theme, brief: brief,
                machine: machineReading ?? screen.snapshot?.machine, wide: wide
            )
            .navigationTitle(brief.title)
            .refreshable { await onRefresh() }
        }
    }

    private func homeMachinePage(_ page: MachinePage, wide: Bool) -> some View {
        MachinePageBody(
            page: page, desk: piDesk, machine: machineReading ?? screen.snapshot?.machine,
            theme: theme, wide: wide, piNotice: piNotice,
            onPage: { roomPath.append(.machine($0)) }
        )
        .navigationTitle(page.title)
        .refreshable { await onRefresh() }
    }

    private func openRoom(_ group: HouseGroup) {
        roomPath.append(.room(group))
    }

    private func adBlocker(wide: Bool) -> some View {
        NavigationStack {
            VStack(spacing: 0) {
                if wide == false, dnsPage != nil, setupCover.isShowing == false, dnsProblem == nil {
                    NestedBack(title: "Ad blocker") { onDNSPage(nil) }
                }
                DNSDeskDetail(
                    wide: wide,
                    splits: splitsDesk,
                    desk: desk,
                    page: dnsPage,
                    theme: theme,
                    now: now,
                    passwordSaved: passwordSaved,
                    sessionActive: sessionActive,
                    cover: setupCover,
                    problem: dnsProblem,
                    trustNote: trustNote,
                    onTrustNewCertificate: onTrustNewCertificate,
                    onKeepSavedPin: onKeepSavedPin,
                    actionNotice: actionNotice,
                    onPage: onDNSPage,
                    onPending: onPending,
                    onSavePassword: { askForSetup(from: .adBlockerTab) },
                    onSetupSave: onSetupSave,
                    onSetupCancel: onSetupCancel
                )
                .refreshable { await onRefresh() }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(theme.background.ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
        }
    }

    private func pi(wide: Bool) -> some View {
        NavigationStack {
            VStack(spacing: 0) {
                if wide == false, machinePage != nil {
                    NestedBack(title: "Pi") { onMachinePage(nil) }
                }
                MachineDeskDetail(
                    wide: wide,
                    splits: splitsDesk,
                    desk: piDesk,
                    page: machinePage,
                    machine: machineReading ?? screen.snapshot?.machine,
                    theme: theme,
                    piNotice: piNotice,
                    onPage: onMachinePage
                )
                .refreshable { await onRefresh() }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(theme.background.ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
        }
    }

    private var houseBoard: ControlBoard {
        var board = HouseBoard.make(screen: screen, desk: desk, now: now, piNotice: piNotice)
        if let statusBoard {
            board = HouseBoard.applying(status: statusBoard, to: board)
        }
        if isAway || canReachPi == false {
            board.blocker.canPause = false
        }
        if let quiet = awayStatus?.quietHeadline(now: now) {
            board.headline = quiet
            board.tone = .attention
        }
        return board
    }

    /// The drill-down lists the same checks and status words as the Home monitor tile.
    var piDesk: MachineDesk {
        var next = machine
        next.services = houseBoard.monitors.marks.map { mark in
            NamedRow(id: mark.id, name: mark.name, detail: mark.word)
        }
        return next
    }

    private var alerts: some View {
        AlertsSheet(alerts: machine.alerts, note: machine.alertNote, theme: theme, wide: false) {
            showAlerts = false
        }
    }

    private var splitsDesk: Bool {
        dynamicTypeSize.isAccessibilitySize == false
    }
}

/// Back control for a phone page that already has its own title.
private struct NestedBack: View {
    var title: String
    var action: () -> Void

    var body: some View {
        HStack {
            IconChromeButton(title: title, systemImage: "chevron.backward", action: action)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, Rhythm.page)
        .padding(.top, Rhythm.tight)
    }
}

private extension AppShell {
    var serviceReadings: ServiceReadings {
        let source: ServiceReadings.Source
        if isAway {
            source = .mailbox
        } else if !canReachPi {
            source = .offline
        } else {
            source = awayLive ? .gateway : .home
        }
        return ServiceReadings(
            source: source, board: statusBoard, now: still ? now : Date(),
            machine: machineReading ?? screen.snapshot?.machine, dns: screen.snapshot?.dns, readKuma: onReadKuma
        )
    }

    func openDNS(_ page: DNSPage) {
        select(.adBlocker)
        onDNSPage(page)
    }

    var settings: some View {
        NavigationStack {
            settingsBody
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .background(theme.background.ignoresSafeArea())
                .toolbar(.hidden, for: .navigationBar)
        }
    }

    var settingsBody: some View {
        SettingsView(
            theme: theme,
            passwordSaved: passwordSaved,
            onPasswordSetup: { askForSetup(from: .settings) },
            onSignOut: { onPending(.signOutOfAdBlocker) },
            piHost: piHost,
            hostNote: hostNote,
            onCommitHost: onCommitHost,
            onSaved: onSettingsSaved,
            statusAddress: statusAddress,
            statusSlug: statusSlug,
            onStatusPage: onStatusPage,
            mailboxAddress: mailboxAddress,
            mailboxTokenSaved: mailboxTokenSaved,
            onSaveMailbox: onSaveMailbox,
            onRemoveMailbox: onRemoveMailbox,
            gatewayForm: gatewayForm
        )
    }
}
