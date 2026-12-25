import SwiftUI
import StreetPiCore

struct ReadOnlyRows: View {
    var title: String
    var intro: String
    var rows: [NamedRow]
    var notice: String?
    var theme: StreetTheme
    var wide: Bool

    var body: some View {
        ControlScreen(wide: wide) {
            ControlTitle(title: title, line: intro, theme: theme)
            if let notice {
                Text(notice)
                    .font(.subheadline)
                    .foregroundStyle(theme.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            ControlGrid {
                ForEach(rows) { row in
                    PlainTile(title: row.name, line: row.detail, theme: theme)
                }
            }
        }
    }
}

struct DomainScreen: View {
    var rules: [DNSDomainRule]
    var fallback: [NamedRow]
    var theme: StreetTheme
    var wide: Bool
    var onAction: (HouseholdAction) -> Void

    @State private var editing = false
    @Environment(\.streetPiReachable) private var reachable
    @Environment(\.streetPiHomeWrites) private var homeWrites

    var body: some View {
        ControlScreen(wide: wide) {
            ControlTitle(
                title: "Domains",
                line: domainLine,
                theme: theme
            )
            if reachable {
                Button("Block or allow a name") { editing = true }
                    .font(.headline)
                    .foregroundStyle(theme.accent)
                    .frame(minHeight: 44, alignment: .leading)
            }
            ControlGrid {
                if rules.isEmpty {
                    let fallbackRules = offerRules
                    ForEach(fallback) { row in
                        DomainRuleRow(
                            row: row,
                            rule: nil,
                            rules: fallbackRules,
                            reachable: reachable,
                            homeWrites: homeWrites,
                            theme: theme,
                            onAction: onAction
                        )
                    }
                } else {
                    ForEach(rules) { rule in
                        DomainRuleRow(
                            row: rule.row,
                            rule: rule,
                            rules: rules,
                            reachable: reachable,
                            homeWrites: homeWrites,
                            theme: theme,
                            onAction: onAction
                        )
                    }
                }
            }
        }
        .sheet(isPresented: $editing) {
            DomainEditor(theme: theme, rules: offerRules, onAction: onAction)
        }
    }

    private var offerRules: [DNSDomainRule] {
        guard rules.isEmpty else { return rules }
        // Older reads have only display rows. Never use them for item edits.
        return fallback.compactMap { row in
            guard ["Blocked", "Blocked, off", "Allowed", "Allowed, off"].contains(row.detail) else { return nil }
            return DNSDomainRule(
                id: row.id, name: row.name, denied: row.detail.hasPrefix("Blocked"),
                exact: true, enabled: !row.detail.hasSuffix(", off")
            )
        }
    }

    private var domainLine: String {
        if homeWrites {
            return "Block or allow one name for the whole house. You can also turn a rule off or remove it."
        }
        return "Block or allow one name for the whole house. This phone cannot remove or turn off a rule."
    }
}

struct LocalNamesScreen: View {
    var hosts: [DNSHostRecord]
    var cnames: [DNSCnameRecord]
    var writable: Bool?
    var theme: StreetTheme
    var wide: Bool
    var onAction: (HouseholdAction) -> Void

    @State private var addingHost = false
    @State private var addingCNAME = false
    @Environment(\.streetPiHomeWrites) private var homeWrites
    @Environment(\.streetPiReachable) private var reachable

    var body: some View {
        ControlScreen(wide: wide) {
            ControlTitle(title: "Local names", line: line, theme: theme)
            if canEdit {
                HomeActionButton(title: "Add an address", theme: theme) { addingHost = true }
                HomeActionButton(title: "Add another name", theme: theme) { addingCNAME = true }
            }
            hostSection
            cnameSection
        }
        .sheet(isPresented: $addingHost) {
            HomeFieldEditor(
                title: "One local address",
                line: "This name will point at that address on the house Pi.",
                prompt: "192.0.2.10",
                secondPrompt: "printer.fixture.local",
                requiredFields: .both,
                theme: theme,
                onSubmit: addHost
            )
        }
        .sheet(isPresented: $addingCNAME) {
            HomeFieldEditor(
                title: "One other name",
                line: "This name will point at another name on the house Pi.",
                prompt: "camera.fixture.local",
                secondPrompt: "printer.fixture.local",
                requiredFields: .both,
                theme: theme,
                onSubmit: addCNAME
            )
        }
    }

    private var canEdit: Bool {
        homeWrites && reachable && writable != false
    }

    private var line: String {
        if writable == false { return DNSCopy.localNamesRefused }
        if canEdit { return DNSCopy.localNamesHomeNote }
        return DNSCopy.localNamesNote
    }

    @ViewBuilder
    private var hostSection: some View {
        if hosts.isEmpty == false {
            ControlSection(title: "Addresses", theme: theme)
            ForEach(hosts) { row in
                VStack(alignment: .leading, spacing: Rhythm.line) {
                    PlainTile(title: row.hostname, line: row.address, theme: theme)
                    if canEdit {
                        HomeActionButton(title: "Remove", theme: theme) {
                            onAction(.homeWrite(.removeHost(record: row.record)))
                        }
                        .accessibilityLabel("Remove \(row.hostname)")
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var cnameSection: some View {
        if cnames.isEmpty == false {
            ControlSection(title: "Other names", theme: theme)
            ForEach(cnames) { row in
                VStack(alignment: .leading, spacing: Rhythm.line) {
                    PlainTile(title: row.alias, line: row.target, theme: theme)
                    if canEdit {
                        HomeActionButton(title: "Remove", theme: theme) {
                            onAction(.homeWrite(.removeCNAME(record: row.record)))
                        }
                        .accessibilityLabel("Remove \(row.alias)")
                    }
                }
            }
        }
    }

    private func addHost(_ address: String, _ hostname: String) {
        onAction(.homeWrite(.addHost(address: address, hostname: hostname)))
    }

    private func addCNAME(_ alias: String, _ target: String) {
        onAction(.homeWrite(.addCNAME(alias: alias, target: target)))
    }
}

struct ListScreen: View {
    var lists: [DNSListRow]
    var theme: StreetTheme
    var wide: Bool
    var onAction: (HouseholdAction) -> Void

    @State private var adding: ListKind?
    @Environment(\.streetPiHomeWrites) private var homeWrites
    @Environment(\.streetPiReachable) private var reachable

    var body: some View {
        ControlScreen(wide: wide) {
            ControlTitle(title: "Lists", line: line, theme: theme)
            if canEdit {
                HomeActionButton(title: "Add a block list", theme: theme) { adding = .block }
                HomeActionButton(title: "Add an allow list", theme: theme) { adding = .allow }
            }
            ForEach(lists) { list in
                listRow(list)
            }
        }
        .sheet(item: $adding) { kind in
            HomeFieldEditor(
                title: kind.editorTitle,
                line: "The Pi will download this list, then update the filter.",
                prompt: kind.prompt,
                secondPrompt: nil,
                requiredFields: .first,
                theme: theme,
                onSubmit: { address, _ in add(address, kind: kind) }
            )
        }
    }

    private var canEdit: Bool { homeWrites && reachable }

    private var line: String {
        if canEdit {
            return "Lists the filter uses. You can add, remove, or turn a block or allow list off."
        }
        return "Lists the filter uses. This phone does not add, remove, or turn them off."
    }

    private func listRow(_ list: DNSListRow) -> some View {
        VStack(alignment: .leading, spacing: Rhythm.line) {
            NumberTile(
                label: list.name,
                number: list.statusWord,
                line: listLine(list),
                theme: theme
            )
            if canEdit, list.kind == "block" || list.kind == "allow" {
                listButtons(list)
            }
        }
    }

    @ViewBuilder
    private func listButtons(_ list: DNSListRow) -> some View {
        if list.enabled {
            HomeActionButton(title: "Turn off", theme: theme) {
                setList(list, enabled: false)
            }
            .accessibilityLabel("Turn off \(kindWord(list)) \(list.name)")
        } else {
            HomeActionButton(title: "Turn on", theme: theme) {
                setList(list, enabled: true)
            }
            .accessibilityLabel("Turn on \(kindWord(list)) \(list.name)")
        }
        HomeActionButton(title: "Remove", theme: theme) {
            removeList(list)
        }
        .accessibilityLabel("Remove \(kindWord(list)) \(list.name)")
    }

    private func listLine(_ list: DNSListRow) -> String {
        "\(kindWord(list).capitalized) list · \(list.host)"
    }

    private func kindWord(_ list: DNSListRow) -> String {
        list.kind == "allow" ? "allow" : "block"
    }

    private func setList(_ list: DNSListRow, enabled: Bool) {
        if list.kind == "allow" {
            onAction(.homeWrite(.setAllowList(address: list.address, enabled: enabled)))
        } else {
            onAction(.homeWrite(.setBlockList(address: list.address, enabled: enabled)))
        }
    }

    private func removeList(_ list: DNSListRow) {
        if list.kind == "allow" {
            onAction(.homeWrite(.removeAllowList(address: list.address)))
        } else {
            onAction(.homeWrite(.removeBlockList(address: list.address)))
        }
    }

    private func add(_ address: String, kind: ListKind) {
        if kind == .allow {
            onAction(.homeWrite(.addAllowList(address: address)))
        } else {
            onAction(.homeWrite(.addBlockList(address: address)))
        }
    }
}

private enum ListKind: String, Identifiable {
    case block
    case allow

    var id: String { rawValue }

    var editorTitle: String {
        self == .allow ? "One allow list" : "One block list"
    }

    var prompt: String {
        self == .allow ? "https://fixture.local/allow.txt" : "https://fixture.local/block.txt"
    }
}

struct DNSUpkeep: View {
    var desk: DNSDesk
    var theme: StreetTheme
    var wide: Bool
    var now: Date
    var onAction: (HouseholdAction) -> Void
    @Environment(\.streetPiReachable) private var reachable

    var body: some View {
        ControlScreen(wide: wide) {
            ControlTitle(title: "Upkeep", line: titleLine, theme: theme)
            Text(desk.upkeepNote ?? DNSCopy.upkeepDetail)
                .font(.body)
                .foregroundStyle(theme.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Button {
                onAction(.updateBlockLists)
            } label: {
                Text("Update block lists")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(theme.ink)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, Rhythm.line)
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    .background(theme.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .stroke(theme.hairline, lineWidth: 1)
                    }
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Update block lists")
            .disabled(!reachable)
            if desk.textLogKnown {
                if let note = desk.textLogReadNote {
                    PlainTile(title: note, line: LiveReadCopy.tryAgain, theme: theme)
                }
                NumberTile(
                    label: "Text log file",
                    number: desk.textLogFileEnabled ? "On" : "Off",
                    line: "Lookups are still kept.",
                    theme: theme
                )
                if desk.textLogFileEnabled {
                    Text(fileLine)
                        .font(.body)
                        .foregroundStyle(theme.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            } else if let note = desk.textLogReadNote {
                PlainTile(title: note, line: LiveReadCopy.tryAgain, theme: theme)
            } else {
                PlainTile(
                    title: "Text log",
                    line: "The text log will show here once this phone can read it.",
                    theme: theme
                )
            }
            if desk.textLogLines.isEmpty == false {
                textLog
            }
        }
    }

    private var titleLine: String {
        guard desk.listsUpdateKnown else {
            return "The filter's lists and the text log."
        }
        return "Lists updated \(AgePhrase.english(from: desk.listsUpdatedAt, to: now))."
    }

    private var fileLine: String {
        if desk.textLogFileEnabled {
            return "The text log file is on. This phone does not change settings on the Pi."
        }
        return DNSCopy.upkeepDetail
    }

    private var textLog: some View {
        VStack(alignment: .leading, spacing: Rhythm.line) {
            Text("Text log")
                .font(.headline)
                .foregroundStyle(theme.ink)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            ForEach(Array(desk.textLogLines.enumerated()), id: \.offset) { _, line in
                Text(line.replacingOccurrences(of: ".", with: ".\u{200B}"))
                    .font(.subheadline)
                    .foregroundStyle(theme.ink)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .controlPlate(theme: theme)
    }
}
