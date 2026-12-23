import StreetPiCore
import SwiftUI

struct DomainRuleRow: View {
    var row: NamedRow
    var rules: [NamedRow]
    var reachable: Bool
    var homeWrites: Bool
    var theme: StreetTheme
    var onAction: (HouseholdAction) -> Void

    var body: some View {
        let offer = DomainRuleOffer.decide(named: row.name, rules: rules)
        VStack(alignment: .leading, spacing: Rhythm.line) {
            PlainTile(title: row.name, line: row.detail, theme: theme)
            if let offer {
                if reachable, offer.canAllow {
                    HomeActionButton(title: "Allow", theme: theme) { allow(offer.name) }
                        .accessibilityLabel("Allow \(offer.name)")
                }
                if reachable, offer.canBlock {
                    HomeActionButton(title: "Block", theme: theme) { block(offer.name) }
                        .accessibilityLabel("Block \(offer.name)")
                }
                if homeWrites, reachable {
                    homeRuleButtons(offer.name)
                }
                if let note = offer.note {
                    Text(note)
                        .font(.subheadline)
                        .foregroundStyle(theme.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if !homeWrites, offer.note != nil {
                    Text("Away from home, this phone cannot change that rule.")
                        .font(.subheadline)
                        .foregroundStyle(theme.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    @ViewBuilder
    private func homeRuleButtons(_ name: String) -> some View {
        let denied = row.detail.hasPrefix("Blocked")
        let enabled = !row.detail.hasSuffix(", off")
        if enabled {
            HomeActionButton(title: "Turn off", theme: theme) {
                onAction(.homeWrite(.setExactRule(named: name, denied: denied, enabled: false)))
            }
            .accessibilityLabel("Turn off \(name)")
        } else {
            HomeActionButton(title: "Turn on", theme: theme) {
                onAction(.homeWrite(.setExactRule(named: name, denied: denied, enabled: true)))
            }
            .accessibilityLabel("Turn on \(name)")
        }
        HomeActionButton(title: "Remove", theme: theme) {
            onAction(.homeWrite(.removeExactRule(named: name, denied: denied)))
        }
        .accessibilityLabel("Remove \(name)")
    }

    private func allow(_ name: String) {
        onAction(.allowDomain(named: name))
    }

    private func block(_ name: String) {
        onAction(.blockDomain(named: name))
    }
}
