import StreetPiCore
import SwiftUI

struct DomainEditor: View {
    var theme: StreetTheme
    var rules: [DNSDomainRule] = []
    var onAction: (HouseholdAction) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var draft = ""
    @State private var blocked = true

    private var name: String { draft.trimmingCharacters(in: .whitespacesAndNewlines) }

    private var offer: DomainRuleOffer? {
        DomainRuleOffer.decide(named: name, rules: rules)
    }

    private var canSubmit: Bool {
        guard let offer else { return false }
        return blocked ? offer.canBlock : offer.canAllow
    }

    var body: some View {
        NavigationStack {
            ControlScreen(wide: false) {
                ControlTitle(
                    title: "One domain name",
                    line: "This applies to everyone in the house. You will confirm before anything changes.",
                    theme: theme
                )
                domainField
                    .padding(Rhythm.line)
                    .controlPlate(theme: theme)
                    .accessibilityLabel("Domain name")
                choice
                if let offer {
                    if let note = offer.note {
                        Text(note)
                            .font(.subheadline)
                            .foregroundStyle(theme.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                } else if !name.isEmpty {
                    Text(PiholeProblem.invalidDomain.detail)
                        .font(.subheadline)
                        .foregroundStyle(theme.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Button(blocked ? "Review blocking this name" : "Review allowing this name", action: submit)
                    .font(.headline)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .buttonStyle(.borderedProminent)
                    .disabled(!canSubmit)
            }
            .background(theme.background.ignoresSafeArea())
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
        .tint(theme.accent)
        .preferredColorScheme(.dark)
    }

    /// The example wraps at the largest text size. The system placeholder was ending in an ellipsis.
    @ViewBuilder
    private var domainField: some View {
        if dynamicTypeSize.isAccessibilitySize {
            LargeTypeEntry(
                prompt: "example.test",
                text: $draft,
                monospaced: true,
                ink: theme.ink,
                promptInk: theme.tertiary,
                onSubmit: nil
            )
        } else {
            TextField("example.test", text: $draft, axis: .vertical)
                .font(.body.monospaced())
                .foregroundStyle(theme.ink)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .keyboardType(.URL)
        }
    }

    /// Block or allow. The segmented control stays small, so large text gets two full-width choices.
    @ViewBuilder
    private var choice: some View {
        if dynamicTypeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: Rhythm.tight) {
                ChoiceRow(title: "Block", selected: blocked, theme: theme) { blocked = true }
                ChoiceRow(title: "Allow", selected: !blocked, theme: theme) { blocked = false }
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Action")
        } else {
            Picker("Action", selection: $blocked) {
                Text("Block").tag(true)
                Text("Allow").tag(false)
            }
            .pickerStyle(.segmented)
        }
    }

    private func submit() {
        guard canSubmit, let offer else { return }
        let action: HouseholdAction = blocked ? .blockDomain(named: offer.name) : .allowDomain(named: offer.name)
        dismiss()
        onAction(action)
    }
}

/// One labelled choice with a selection mark that is a symbol, not only a color.
private struct ChoiceRow: View {
    var title: String
    var selected: Bool
    var theme: StreetTheme
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: Rhythm.line) {
                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(selected ? theme.accent : theme.secondary)
                    .accessibilityHidden(true)
                Text(title)
                    .foregroundStyle(theme.ink)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .font(.title3.weight(.semibold))
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .padding(Rhythm.line)
            .controlPlate(theme: theme)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? [.isSelected] : [])
    }
}
