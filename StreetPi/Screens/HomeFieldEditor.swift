import StreetPiCore
import SwiftUI

struct HomeFieldEditor: View {
    var title: String
    var line: String
    var prompt: String
    var secondPrompt: String?
    var theme: StreetTheme
    var onSubmit: (String, String) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var first = ""
    @State private var second = ""

    var body: some View {
        NavigationStack {
            ControlScreen(wide: false) {
                ControlTitle(title: title, line: line, theme: theme)
                field($first, prompt: prompt, label: prompt)
                if let secondPrompt {
                    field($second, prompt: secondPrompt, label: secondPrompt)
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

    private var canSubmit: Bool {
        let left = first.trimmingCharacters(in: .whitespacesAndNewlines)
        if left.isEmpty { return false }
        if secondPrompt != nil {
            return !second.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
        return true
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
        onSubmit(
            first.trimmingCharacters(in: .whitespacesAndNewlines),
            second.trimmingCharacters(in: .whitespacesAndNewlines)
        )
    }
}
