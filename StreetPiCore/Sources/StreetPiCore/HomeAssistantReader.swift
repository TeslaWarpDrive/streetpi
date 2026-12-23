import Foundation

/// No default transport or device service calls. Only the fixtures supply a sender.
public struct HomeAssistantReader: Sendable {
    public struct Entity: Decodable, Equatable, Sendable, Identifiable {
        public let id: String
        public let state: String

        private enum CodingKeys: String, CodingKey {
            case id = "entity_id"
            case state
        }
    }

    private struct Health: Decodable {
        let message: String
    }

    private let store: any SecretStoring
    private let send: SecureSend

    public init(store: any SecretStoring, send: @escaping SecureSend) {
        self.store = store
        self.send = send
    }

    public func states(mode: ConnectionMode) async throws -> [Entity] {
        let endpoint = try await checkAPI(mode: mode)
        let entities: [Entity] = try await get("/api/states", at: endpoint)
        guard entities.allSatisfy({ Self.valid($0.id) }) else { throw SecureServiceError.refused }
        return entities
    }

    public func state(of entity: String, mode: ConnectionMode) async throws -> Entity {
        guard Self.valid(entity) else { throw SecureServiceError.invalidSettings }
        let endpoint = try await checkAPI(mode: mode)
        let result: Entity = try await get("/api/states/\(entity)", at: endpoint)
        guard result.id == entity else { throw SecureServiceError.refused }
        return result
    }

    private func checkAPI(mode: ConnectionMode) async throws -> SecureEndpoint {
        guard mode == .home, let endpoint = SecureService.homeAssistant.load(from: store) else {
            throw SecureServiceError.unavailable
        }
        let health: Health = try await get("/api/", at: endpoint)
        guard health.message == "API running." else { throw SecureServiceError.refused }
        return endpoint
    }

    private func get<Value: Decodable>(_ path: String, at endpoint: SecureEndpoint) async throws -> Value {
        try Task.checkCancellation()
        guard SecureService.homeAssistant.load(from: store) == endpoint else { throw SecureServiceError.unavailable }
        let response = try await send(endpoint.request(path))
        guard response.status == 200 else { throw SecureServiceError.refused }
        return try JSONDecoder().decode(Value.self, from: response.body)
    }

    private static func valid(_ entity: String) -> Bool {
        let parts = entity.split(separator: ".", omittingEmptySubsequences: false)
        let allowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyz0123456789_")
        return parts.count == 2 && parts.allSatisfy {
            !$0.isEmpty && $0.unicodeScalars.allSatisfy { allowed.contains($0) }
        }
    }
}
