import StreetPiCore
import SwiftUI

struct DomainLogRow: View {
    var query: DNSQuery
    var rules: [DNSDomainRule]
    var offersWrites: Bool
    var theme: StreetTheme
    var now: Date
    var onAllow: (String) -> Void
    var onBlock: (String) -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let offer = DomainRuleOffer.decide(named: query.domain, rules: rules)
        VStack(alignment: .leading, spacing: Rhythm.line) {
            domainName
                .accessibilityLabel(query.domain)
            StatusChip(title: query.outcome.word, tone: query.outcome == .allowed ? .calm : .problem)
            Text("\(query.client) · \(AgePhrase.english(from: query.at, to: now))")
                .font(.subheadline)
                .foregroundStyle(theme.secondary)
                .fixedSize(horizontal: false, vertical: true)
            if offersWrites, let offer {
                writes(offer)
            }
        }
        .controlPlate(theme: theme)
        .accessibilityElement(children: .contain)
    }

    /// Largest type breaks after a dot and does not hyphenate a run the row can hold.
    @ViewBuilder
    private var domainName: some View {
        if dynamicTypeSize.isAccessibilitySize {
            LargeTypeLabel(
                text: query.domain, monospaced: true, style: .headline, color: theme.ink, wrapsDomain: true
            )
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            Text(query.domain)
                .font(.headline.monospaced())
                .foregroundStyle(theme.ink)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    @ViewBuilder
    private func writes(_ offer: DomainRuleOffer) -> some View {
        if offer.offersAllow(for: query.outcome) {
            Button("Allow") { allow(offer.name) }
                .font(.body.weight(.semibold))
                .foregroundStyle(theme.accent)
                .frame(minHeight: 44, alignment: .leading)
                .accessibilityLabel("Allow \(offer.name)")
        }
        if offer.offersBlock(for: query.outcome) {
            Button("Block") { block(offer.name) }
                .font(.body.weight(.semibold))
                .foregroundStyle(theme.accent)
                .frame(minHeight: 44, alignment: .leading)
                .accessibilityLabel("Block \(offer.name)")
        }
        if let note = offer.note, query.outcome == .allowed || query.outcome == .blocked {
            Text(note)
                .font(.subheadline)
                .foregroundStyle(theme.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func allow(_ name: String) {
        onAllow(name)
    }

    private func block(_ name: String) {
        onBlock(name)
    }
}
