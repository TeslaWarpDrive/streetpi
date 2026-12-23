import Foundation
import StreetPiCore

/// Default TLS trust, no Pi-hole pin exceptions, cookies, caching or redirects.
enum SecureServiceSession {
    static func send(_ request: SecureRequest) async throws -> StatusPageHTTPResponse {
        guard !LiveGate.usesFixtures, LiveReaderGate.opensSockets, request.url.scheme == "https" else {
            throw SecureServiceError.unavailable
        }
        try Task.checkCancellation()
        let configuration = LiveHTTPClient.sessionConfiguration()
        configuration.urlCredentialStorage = nil
        let session = URLSession(configuration: configuration, delegate: RedirectRefusal(), delegateQueue: nil)
        defer { session.finishTasksAndInvalidate() }
        var wire = URLRequest(url: request.url)
        wire.httpMethod = request.post ? "POST" : "GET"
        wire.setValue(request.authorization, forHTTPHeaderField: "Authorization")
        wire.setValue("application/json", forHTTPHeaderField: "Accept")
        wire.setValue("no-store", forHTTPHeaderField: "Cache-Control")
        let (body, response) = try await session.data(for: wire)
        guard let http = response as? HTTPURLResponse else { throw SecureServiceError.unavailable }
        return StatusPageHTTPResponse(status: http.statusCode, body: body)
    }
}
