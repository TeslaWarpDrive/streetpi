import StreetPiCore
import SwiftUI

struct DomainRuleRow: View {
    var row: NamedRow
    var rules: [NamedRow]
    var reachable: Bool
    var theme: StreetTheme
    var onAction: (HouseholdAction) -> Void

    var body: some View {
        let offer = DomainRuleOffer.decide(named: row.name, rules: rules)
        VStack(alignment: .leading, spacing: Rhythm.line) {
            PlainTile(title: row.name, line: row.detail, theme: theme)
            if let offer {
                if reachable, offer.canAllow {
                    Button("Allow") { allow(offer.name) }
                        .font(.body.weight(.semibold))
                        .foregroundStyle(theme.accent)
                        .frame(minHeight: 44, alignment: .leading)
                        .accessibilityLabel("Allow \(offer.name)")
                }
                if reachable, offer.canBlock {
                    Button("Block") { block(offer.name) }
                        .font(.body.weight(.semibold))
                        .foregroundStyle(theme.accent)
                        .frame(minHeight: 44, alignment: .leading)
                        .accessibilityLabel("Block \(offer.name)")
                }
                if let note = offer.note {
                    Text(note)
                        .font(.subheadline)
                        .foregroundStyle(theme.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private func allow(_ name: String) {
        onAction(.allowDomain(named: name))
    }

    private func block(_ name: String) {
        onAction(.blockDomain(named: name))
    }
}
