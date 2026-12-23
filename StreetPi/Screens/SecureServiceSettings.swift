import StreetPiCore
import SwiftUI

struct SecureServiceSettings: View {
    let service: SecureService
    private var title: String { service == .houseControl ? "House control" : "Home Assistant" }
    private var field: String { service == .houseControl ? "Credential" : "Long-lived access token" }

    private var explanation: String {
        switch service {
        case .houseControl:
            "Use the secure address on the Pi for restarts, backups and monitor changes at home."
        case .homeAssistant:
            "Save the secure API address and token for future device readings. Device controls are unavailable."
        }
    }

    @Environment(SecureConnections.self) private var connections: SecureConnections?
    @State private var address = ""
    @State private var credential = ""
    @State private var note = ""

    var body: some View {
        VStack(alignment: .leading, spacing: Rhythm.line) {
            Text(title)
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
            Text(explanation)
                .font(.subheadline)
                .foregroundStyle(StreetTheme.house.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Text("HTTPS address")
                .font(.subheadline)
            TextField("https://", text: $address, axis: .vertical)
                .accessibilityLabel("\(title) HTTPS address")
                .textFieldStyle(.roundedBorder)
                .keyboardType(.URL)
                .frame(minHeight: 44)
            Text(field)
                .font(.subheadline)
                .fixedSize(horizontal: false, vertical: true)
            SecureField("", text: $credential)
                .accessibilityLabel("\(title) \(field)")
                .textFieldStyle(.roundedBorder)
                .frame(minHeight: 44)
            Button("Save \(title)", action: save)
                .frame(minHeight: 44)
            if connections?.addresses[service] != nil {
                Label("Saved in Keychain", systemImage: "lock.fill")
                Button("Remove \(title) settings", role: .destructive, action: remove)
                    .frame(minHeight: 44)
            }
            if !note.isEmpty {
                Text(note)
                    .font(.subheadline)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .textInputAutocapitalization(.never)
        .autocorrectionDisabled()
        .controlPlate(theme: .house)
        .onAppear { address = connections?.addresses[service] ?? "" }
        .onDisappear { credential = "" }
    }

    private func save() {
        guard let connections else { return }
        do {
            try connections.save(service, address: address, credential: credential)
            address = connections.addresses[service] ?? ""
            credential = ""
            note = "Saved on this phone."
        } catch SecureServiceError.invalidSettings {
            note = "Enter an HTTPS address without a path and a new credential without spaces."
        } catch {
            note = "Could not save these settings in Keychain."
        }
    }

    private func remove() {
        guard let connections else { return }
        do {
            try connections.remove(service)
            address = ""
            credential = ""
            note = "Removed from this phone."
        } catch {
            note = "Could not remove these settings."
        }
    }
}
