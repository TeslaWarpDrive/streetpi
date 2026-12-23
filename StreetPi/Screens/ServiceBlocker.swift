import StreetPiCore
import SwiftUI

struct ServiceBlocker: View {
    let readings: ServiceReadings
    let desk: DNSDesk
    let problem: PiholeProblem?
    let passwordSaved: Bool
    let notice: ActionNotice?
    let onAction: (HouseholdAction) -> Void
    let openDNS: (DNSPage) -> Void

    @State private var draft = ""
    @FocusState private var editingName: Bool
    @Environment(\.afterglowPalette) private var palette

    var body: some View {
        if readings.source.live, let notice {
            ActionNoticeBanner(notice: notice, theme: .house)
        }
        if let dns = readings.dns {
            PlainTile(
                title: dns.blockingEnabled ? "Filtering on" : "Filtering off",
                line: counts(dns),
                theme: .house
            )
        }
        if readings.source.live {
            if let problem {
                LinkTile(title: problem.title, line: "Open Ad blocker", symbol: "shield", theme: .house) {
                    openDNS(.today)
                }
            } else if !passwordSaved || readings.dns == nil {
                LinkTile(title: "Open Ad blocker", line: "Check the connection.", symbol: "shield", theme: .house) {
                    openDNS(.today)
                }
            } else {
                PausePills(enabled: desk.blocking.enabled, onAction: onAction)
                if let end = desk.blocking.pauseEndsAt {
                    PauseCountdown(endsAt: end, now: readings.now)
                }
                lookup
                AfterglowTileGrid(spacing: Rhythm.line, minimumColumnWidth: 225, maximumColumns: 2) {
                    ForEach([DNSPage.queryLog, .domains, .clients, .upkeep]) { page in
                        LinkTile(title: page.title, line: page.blurb, symbol: page.symbolName, theme: .house) {
                            openDNS(page)
                        }
                    }
                }
            }
        } else {
            Text("Pi-hole changes and private lookups need a live connection.")
                .foregroundStyle(palette.secondary)
        }
    }

    private func counts(_ dns: DNSSummary) -> String {
        guard let blocked = dns.blockedToday, let total = dns.queriesToday else {
            return "No lookup totals yet."
        }
        return "\(blocked.formatted()) of \(total.formatted()) lookups blocked"
    }

    private var lookup: some View {
        VStack(alignment: .leading, spacing: Rhythm.line) {
            Text("Check or change a name")
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
            TextField("Domain name", text: $draft, axis: .vertical)
                .focused($editingName)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
                .keyboardType(.URL)
                .font(.body.monospaced())
                .padding(Rhythm.line)
                .frame(minHeight: 44)
                .background(palette.panelRaised, in: .rect(cornerRadius: AfterglowShape.tile))
                .accessibilityLabel("Domain name")
            if let offer = DomainRuleOffer.decide(named: draft, rules: desk.domainRules) {
                let rules = desk.domainRules.filter { $0.exact && DomainName.normalized($0.name) == offer.name }
                let current = rules.map(\.detail).joined(separator: ", ")
                Text(rules.isEmpty ? "No matching rule in the last read." : "Matching rules: \(current)")
                Text(latestLookup(offer.name))
                    .foregroundStyle(palette.secondary)
                Text("Try the site, then pull down to read the latest lookups.")
                    .foregroundStyle(palette.secondary)
                if let note = offer.note {
                    Text(note)
                        .foregroundStyle(palette.secondary)
                }
                if offer.canBlock {
                    Pill(title: "Review block", spoken: "Review blocking \(offer.name)") {
                        reviewBlock(offer.name)
                    }
                }
                if offer.canAllow {
                    Pill(title: "Review allow", spoken: "Review allowing \(offer.name)") {
                        reviewAllow(offer.name)
                    }
                }
            } else if !draft.isEmpty {
                Text(PiholeProblem.invalidDomain.detail)
                    .foregroundStyle(palette.attention)
            }
        }
        .font(.subheadline)
        .fixedSize(horizontal: false, vertical: true)
        .controlPlate(theme: .house)
    }

    private func reviewBlock(_ name: String) {
        editingName = false
        onAction(.blockDomain(named: name))
    }

    private func reviewAllow(_ name: String) {
        editingName = false
        onAction(.allowDomain(named: name))
    }

    private func latestLookup(_ name: String) -> String {
        guard let query = desk.queries.filter({ DomainName.normalized($0.domain) == name })
            .max(by: { $0.at < $1.at }) else { return "No match in recent lookups." }
        return "Last lookup: \(query.outcome.word) · \(query.at.formatted(date: .abbreviated, time: .standard))"
    }
}
