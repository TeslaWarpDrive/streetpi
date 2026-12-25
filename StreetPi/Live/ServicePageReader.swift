import Foundation
import StreetPiCore

enum ServicePageReader {
    static func check(_ service: PiService, source: ServiceReadings.Source) async -> PageCheck? {
        guard !LiveGate.usesFixtures, LiveReaderGate.opensSockets,
              service.permitsWebAccess(atHome: source == .home, live: source.live),
              let page = service.webPage else { return nil }
        let config = LiveHTTPClient.sessionConfiguration()
        config.urlCredentialStorage = nil
        config.httpCookieStorage = nil
        config.timeoutIntervalForResource = 10
        let session = URLSession(configuration: config, delegate: RedirectRefusal(), delegateQueue: nil)
        defer { session.finishTasksAndInvalidate() }
        do {
            let (_, response) = try await session.data(for: request(for: page))
            guard let http = response as? HTTPURLResponse else { return .noResponse }
            return .response(http.statusCode)
        } catch let error as URLError {
            if Task.isCancelled { return nil }
            if LiveHTTPClient.problem(from: error) as? LiveHTTPProblem == .untrusted { return .trustFailed }
            return .noResponse
        } catch {
            return .noResponse
        }
    }

    static func request(for page: URL) -> URLRequest {
        var request = URLRequest(url: page, cachePolicy: .reloadIgnoringLocalCacheData)
        request.httpMethod = "HEAD"
        request.httpShouldHandleCookies = false
        return request
    }
}
