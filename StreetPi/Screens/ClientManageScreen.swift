import StreetPiCore
import SwiftUI

struct ClientManageScreen: View {
    var activity: [NamedRow]
    var records: [DNSClientRecord]
    var notice: String?
    var theme: StreetTheme
    var wide: Bool
    var onAction: (HouseholdAction) -> Void

    @State private var adding = false
    @State private var commenting: DNSClientRecord?
    @Environment(\.streetPiHomeWrites) private var homeWrites
    @Environment(\.streetPiReachable) private var reachable

    var body: some View {
        ControlScreen(wide: wide) {
            ControlTitle(
                title: "Clients",
                line: "Devices using the Pi for lookups, and the client records Pi-hole keeps.",
                theme: theme
            )
            if let notice, activity.isEmpty {
                Text(notice)
                    .font(.subheadline)
                    .foregroundStyle(theme.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            ControlSection(title: "Lookups", theme: theme)
            ControlGrid {
                ForEach(activity) { row in
                    PlainTile(title: row.name, line: row.detail, theme: theme)
                }
            }
            ControlSection(title: "Client records", theme: theme)
            if canEdit {
                HomeActionButton(title: "Add a client record", theme: theme) { adding = true }
            }
            if records.isEmpty {
                Text("No client records yet.")
                    .font(.subheadline)
                    .foregroundStyle(theme.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            ForEach(records) { record in
                recordRow(record)
            }
        }
        .sheet(isPresented: $adding) {
            HomeFieldEditor(
                title: "One client record",
                line: "Use an address, a hardware address, or a name Pi-hole already knows.",
                prompt: "192.0.2.20",
                secondPrompt: "Living room",
                requiredFields: .first,
                theme: theme,
                refusal: { name, _ in LocalNameDraft.clientRefusal(name) },
                onSubmit: addClient
            )
        }
        .sheet(item: $commenting) { record in
            HomeFieldEditor(
                title: "Client comment",
                line: record.client,
                prompt: "House",
                secondPrompt: nil,
                requiredFields: .editing(saved: record.comment ?? ""),
                theme: theme,
                onSubmit: { comment, _ in
                    onAction(.homeWrite(.setClientComment(named: record.client, comment: comment)))
                }
            )
        }
    }

    private var canEdit: Bool { homeWrites && reachable }

    private func recordRow(_ record: DNSClientRecord) -> some View {
        VStack(alignment: .leading, spacing: Rhythm.line) {
            PlainTile(title: record.title, line: record.detail, theme: theme)
            if canEdit {
                HomeActionButton(title: "Change comment", theme: theme) { commenting = record }
                    .accessibilityLabel("Change comment for \(record.title)")
                HomeActionButton(title: "Remove", theme: theme) {
                    onAction(.homeWrite(.removeClient(named: record.client)))
                }
                .accessibilityLabel("Remove \(record.title)")
            }
        }
    }

    private func addClient(_ name: String, _ comment: String) {
        onAction(.homeWrite(.addClient(named: name, comment: comment)))
    }
}
