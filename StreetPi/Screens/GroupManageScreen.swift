import StreetPiCore
import SwiftUI

struct GroupManageScreen: View {
    var groups: [DNSGroupRecord]
    var fallback: [NamedRow]
    var theme: StreetTheme
    var wide: Bool
    var onAction: (HouseholdAction) -> Void

    @State private var adding = false
    @Environment(\.streetPiHomeWrites) private var homeWrites
    @Environment(\.streetPiReachable) private var reachable

    var body: some View {
        ControlScreen(wide: wide) {
            ControlTitle(title: "Groups", line: line, theme: theme)
            if canEdit {
                HomeActionButton(title: "Add a group", theme: theme) { adding = true }
            }
            if groups.isEmpty {
                ControlGrid {
                    ForEach(fallback) { row in
                        PlainTile(title: row.name, line: row.detail, theme: theme)
                    }
                }
            } else {
                ForEach(groups) { group in
                    groupRow(group)
                }
            }
        }
        .sheet(isPresented: $adding) {
            HomeFieldEditor(
                title: "One group",
                line: "Devices and rules can share this group.",
                prompt: "Guests",
                secondPrompt: nil,
                requiredFields: .first,
                theme: theme,
                refusal: { name, _ in LocalNameDraft.groupRefusal(name) },
                onSubmit: addGroup
            )
        }
    }

    private var canEdit: Bool { homeWrites && reachable }

    private var line: String {
        if canEdit {
            return "Devices that share a rule. You can add a group, turn it off, or remove it."
        }
        return "Devices that share a rule."
    }

    private func groupRow(_ group: DNSGroupRecord) -> some View {
        VStack(alignment: .leading, spacing: Rhythm.line) {
            PlainTile(title: group.name, line: group.row.detail, theme: theme)
            if canEdit, !group.isDefault {
                if group.enabled {
                    HomeActionButton(title: "Turn off", theme: theme) {
                        onAction(.homeWrite(.setGroup(named: group.name, enabled: false)))
                    }
                    .accessibilityLabel("Turn off \(group.name)")
                } else {
                    HomeActionButton(title: "Turn on", theme: theme) {
                        onAction(.homeWrite(.setGroup(named: group.name, enabled: true)))
                    }
                    .accessibilityLabel("Turn on \(group.name)")
                }
                HomeActionButton(title: "Remove", theme: theme) {
                    onAction(.homeWrite(.removeGroup(named: group.name)))
                }
                .accessibilityLabel("Remove \(group.name)")
            }
        }
    }

    private func addGroup(_ name: String, _: String) {
        onAction(.homeWrite(.addGroup(named: name)))
    }
}
