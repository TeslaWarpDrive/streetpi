import StreetPiCore
import SwiftUI

/// Keep only addresses and receipts on screen. Read the Keychain again at the point of use.
@MainActor
@Observable
final class SecureConnections {
    let store: any SecretStoring
    private(set) var addresses: [SecureService: String] = [:]
    var result: (control: HouseControl, notice: ActionNotice)?

    init(store: any SecretStoring) {
        self.store = store
        reload()
    }

    func reload() {
        for service in SecureService.allCases {
            addresses[service] = service.load(from: store)?.origin.absoluteString
        }
    }

    func save(_ service: SecureService, address: String, credential: String) throws {
        defer { reload() }
        try service.save(address: address, credential: credential, in: store)
    }

    func remove(_ service: SecureService) throws {
        try store.delete(for: service.rawValue)
        reload()
    }
}
