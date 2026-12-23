import StreetPiCore
import SwiftUI

struct DomainRuleRow: View {
    var row: NamedRow
    var rule: DNSDomainRule?
    var rules: [DNSDomainRule]
    var reachable: Bool
    var homeWrites: Bool
    var theme: StreetTheme
    var onAction: (HouseholdAction) -> Void

    var body: some View {
        let offer = DomainRuleOffer.decide(named: row.name, rules: rules)
        VStack(alignment: .leading, spacing: Rhythm.line) {
            PlainTile(title: row.name, line: line, theme: theme)
            if let offer {
                if reachable, offer.canAllow {
                    HomeActionButton(title: "Allow", theme: theme) { allow(offer.name) }
                        .accessibilityLabel("Allow \(offer.name)")
                }
                if reachable, offer.canBlock {
                    HomeActionButton(title: "Block", theme: theme) { block(offer.name) }
                        .accessibilityLabel("Block \(offer.name)")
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
            if let rule, homeWrites, reachable {
                homeRuleButtons(rule)
            }
        }
    }

    private var line: String {
        guard let rule, !rule.exact else { return row.detail }
        return "\(row.detail) · Regex"
    }

    @ViewBuilder
    private func homeRuleButtons(_ rule: DNSDomainRule) -> some View {
        if rule.enabled {
            HomeActionButton(title: "Turn off", theme: theme) {
                turn(rule, enabled: false)
            }
            .accessibilityLabel("Turn off \(rule.name)")
        } else {
            HomeActionButton(title: "Turn on", theme: theme) {
                turn(rule, enabled: true)
            }
            .accessibilityLabel("Turn on \(rule.name)")
        }
        HomeActionButton(title: "Remove", theme: theme) {
            remove(rule)
        }
        .accessibilityLabel("Remove \(rule.name)")
    }

    private func turn(_ rule: DNSDomainRule, enabled: Bool) {
        onAction(
            .homeWrite(
                .setRule(named: rule.name, denied: rule.denied, exact: rule.exact, enabled: enabled)
            )
        )
    }

    private func remove(_ rule: DNSDomainRule) {
        onAction(.homeWrite(.removeRule(named: rule.name, denied: rule.denied, exact: rule.exact)))
    }

    private func allow(_ name: String) {
        onAction(.allowDomain(named: name))
    }

    private func block(_ name: String) {
        onAction(.blockDomain(named: name))
    }
}
