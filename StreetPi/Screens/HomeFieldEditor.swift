import StreetPiCore
import SwiftUI

struct HomeFieldEditor: View {
    enum RequiredFields {
        case first, both
        case editing(saved: String)

        var initialFirst: String {
            if case .editing(let saved) = self { return saved }
            return ""
        }

        func allowsReview(first: String, second: String) -> Bool {
            let submitted = first.trimmingCharacters(in: .whitespacesAndNewlines)
            switch self {
            case .first:
                return !submitted.isEmpty
            case .both:
                return !submitted.isEmpty && !second.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            case .editing(let saved):
                return first != saved && submitted != saved
            }
        }
    }

    var title: String
    var line: String
    var prompt: String
    var secondPrompt: String?
    var requiredFields: RequiredFields
    var theme: StreetTheme
    var refusal: ((String, String) -> String?)?
    var onSubmit: (String, String) -> Void

    init(
        title: String,
        line: String,
        prompt: String,
        secondPrompt: String?,
        requiredFields: RequiredFields,
        theme: StreetTheme,
        refusal: ((String, String) -> String?)? = nil,
        onSubmit: @escaping (String, String) -> Void
    ) {
        self.title = title
        self.line = line
        self.prompt = prompt
        self.secondPrompt = secondPrompt
        self.requiredFields = requiredFields
        _first = State(initialValue: requiredFields.initialFirst)
        self.theme = theme
        self.refusal = refusal
        self.onSubmit = onSubmit
    }

    @Environment(\.dismiss) private var dismiss
    @State private var first: String
    @State private var second = ""

    var body: some View {
        NavigationStack {
            ControlScreen(wide: false) {
                ControlTitle(title: title, line: line, theme: theme)
                field($first, prompt: prompt, label: prompt)
                if let secondPrompt {
                    field($second, prompt: secondPrompt, label: secondPrompt)
                }
                if let draftRefusal {
                    Text(draftRefusal)
                        .font(.subheadline)
                        .foregroundStyle(theme.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Button("Review this change", action: submit)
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

    private var trimmedFirst: String {
        first.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var trimmedSecond: String {
        second.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var draftRefusal: String? {
        guard !trimmedFirst.isEmpty else { return nil }
        return refusal?(trimmedFirst, trimmedSecond)
    }

    private var canSubmit: Bool {
        requiredFields.allowsReview(first: first, second: second) && draftRefusal == nil
    }

    private func field(_ text: Binding<String>, prompt: String, label: String) -> some View {
        TextField(prompt, text: text, axis: .vertical)
            .font(.body)
            .foregroundStyle(theme.ink)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .padding(Rhythm.line)
            .controlPlate(theme: theme)
            .accessibilityLabel(label)
    }

    private func submit() {
        guard canSubmit else { return }
        dismiss()
        onSubmit(trimmedFirst, trimmedSecond)
    }
}
