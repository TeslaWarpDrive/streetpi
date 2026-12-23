import Foundation

/// Store the origin and its credential together. Changing an origin always requires a new credential.
public enum SecureService: String, Sendable, CaseIterable {
    case houseControl = "house.control"
    case homeAssistant = "homeassistant.longLivedToken"

    public func save(address: String, credential: String, in store: any SecretStoring) throws {
        guard let settings = SecureEndpoint(address: address, credential: credential) else {
            throw SecureServiceError.invalidSettings
        }
        try store.save(settings.encoded(), for: rawValue)
    }

    public func load(from store: any SecretStoring) -> SecureEndpoint? {
        guard let data = try? store.load(for: rawValue) else { return nil }
        return SecureEndpoint(data: data)
    }
}

public enum SecureServiceError: Error {
    case invalidSettings, unavailable, refused
}

public struct SecureEndpoint: Sendable, Equatable, CustomStringConvertible, CustomReflectable {
    public let origin: URL
    private let credential: String

    public var description: String { "SecureEndpoint(redacted)" }
    public var customMirror: Mirror { Mirror(self, children: []) }

    fileprivate init?(address: String, credential: String) {
        let address = address.trimmingCharacters(in: .whitespacesAndNewlines)
        guard var parts = URLComponents(string: address),
              parts.scheme?.lowercased() == "https", let host = parts.host, !host.isEmpty,
              // The current tunnel terminates at an HTTP loopback origin.
              host.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: ".")) != "pistats.thestreetfam.com",
              parts.user == nil, parts.password == nil, parts.query == nil, parts.fragment == nil,
              parts.percentEncodedPath.isEmpty || parts.percentEncodedPath == "/",
              !address.contains("%"), !address.contains("\\"), !address.contains(where: \.isWhitespace),
              !address.hasSuffix(":"), !address.hasSuffix(":/"),
              parts.rangeOfPort == nil || (1...65535).contains(parts.port ?? 0),
              !credential.isEmpty, credential.utf8.allSatisfy({ (33...126).contains($0) })
        else { return nil }
        parts.scheme = "https"
        parts.path = ""
        guard let origin = parts.url else { return nil }
        self.origin = origin
        self.credential = credential
    }

    private struct Wire: Codable {
        let address: String
        let credential: String
    }

    fileprivate init?(data: Data) {
        guard let wire = try? JSONDecoder().decode(Wire.self, from: data) else { return nil }
        self.init(address: wire.address, credential: wire.credential)
    }

    fileprivate func encoded() throws -> Data {
        try JSONEncoder().encode(Wire(address: origin.absoluteString, credential: credential))
    }

    func request(_ path: String, post: Bool = false) throws -> SecureRequest {
        guard path.hasPrefix("/"), let url = URL(string: origin.absoluteString + path),
              url.scheme == "https", url.host == origin.host, url.port == origin.port else {
            throw SecureServiceError.invalidSettings
        }
        return SecureRequest(url: url, post: post, authorization: "Bearer \(credential)")
    }
}

public struct SecureRequest: Sendable, CustomStringConvertible, CustomReflectable {
    public let url: URL
    public let post: Bool
    public let authorization: String

    public var description: String { "SecureRequest(redacted)" }
    public var customMirror: Mirror { Mirror(self, children: []) }
}

public typealias SecureSend = @Sendable (SecureRequest) async throws -> StatusPageHTTPResponse
