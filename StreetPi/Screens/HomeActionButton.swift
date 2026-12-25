import SwiftUI

struct HomeActionButton: View {
    var title: String
    var theme: StreetTheme
    var action: () -> Void

    var body: some View {
        Button(title, action: action)
            .font(.body.weight(.semibold))
            .foregroundStyle(theme.accent)
            .frame(minHeight: 44, alignment: .leading)
            .accessibilityLabel(title)
    }
}
