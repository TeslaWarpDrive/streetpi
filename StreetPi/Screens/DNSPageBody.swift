import SwiftUI
import StreetPiCore

struct DNSPageBody: View {
    var page: DNSPage
    var desk: DNSDesk
    var theme: StreetTheme
    var wide: Bool
    var now: Date
    var onAction: (HouseholdAction) -> Void

    @Environment(\.streetPiAway) private var away
    @Environment(\.streetPiReachable) private var reachable

    var body: some View {
        if away, AwayGate.allows(page) == false {
            OnlyAtHomePage(title: page.title, line: page.blurb, theme: theme, wide: wide)
        } else {
            reading
        }
    }

    @ViewBuilder
    private var reading: some View {
        switch page {
        case .today:
            DNSToday(desk: desk, theme: theme, wide: wide, onAction: onAction)
        case .statistics:
            DNSStatistics(desk: desk, theme: theme, wide: wide)
        case .queryLog:
            logScreen(
                page.logHeading(offersAllow: reachable),
                queries: desk.queries,
                rules: desk.domains,
                onAllow: { onAction(.allowDomain(named: $0)) },
                onBlock: { onAction(.blockDomain(named: $0)) }
            )
        case .liveLog:
            logScreen(
                page.logHeading(offersAllow: false),
                queries: desk.liveQueries,
                rules: desk.domains,
                onAllow: { _ in },
                onBlock: { _ in }
            )
        case .services:
            DNSServices(theme: theme, wide: wide)
        case .clients:
            ClientManageScreen(
                activity: desk.clients,
                records: desk.clientRecords,
                notice: desk.clients.isEmpty
                    ? (desk.clientsNote ?? "No devices have made lookups yet. Pull down to refresh.")
                    : nil,
                theme: theme,
                wide: wide,
                onAction: onAction
            )
        case .groups:
            GroupManageScreen(
                groups: desk.groupRecords,
                fallback: desk.groups,
                theme: theme,
                wide: wide,
                onAction: onAction
            )
        case .domains:
            DomainScreen(
                rules: desk.domainRules,
                fallback: desk.domains,
                theme: theme,
                wide: wide,
                onAction: onAction
            )
        case .lists:
            ListScreen(lists: desk.lists, theme: theme, wide: wide, onAction: onAction)
        case .localNames:
            LocalNamesScreen(
                hosts: desk.hostRecords,
                cnames: desk.cnameRecords,
                writable: desk.localNamesWritable,
                theme: theme,
                wide: wide,
                onAction: onAction
            )
        case .upkeep:
            DNSUpkeep(desk: desk, theme: theme, wide: wide, now: now, onAction: onAction)
        }
    }

    private func logScreen(
        _ heading: DNSLogHeading,
        queries: [DNSQuery],
        rules: [NamedRow],
        onAllow: @escaping (String) -> Void,
        onBlock: @escaping (String) -> Void
    ) -> some View {
        let kept = page == .queryLog
        return DNSLogScreen(
            title: page.title,
            line: heading.line,
            queries: queries,
            rules: rules,
            emptyTitle: kept ? DNSCopy.emptyQueriesTitle : DNSCopy.emptyLiveTitle,
            emptyDetail: kept ? DNSCopy.emptyQueriesDetail : DNSCopy.emptyLiveDetail,
            offersWrites: heading.offersAllow,
            failureNote: kept ? nil : desk.liveReadNote,
            theme: theme,
            wide: wide,
            now: now,
            onAllow: onAllow,
            onBlock: onBlock
        )
    }
}
