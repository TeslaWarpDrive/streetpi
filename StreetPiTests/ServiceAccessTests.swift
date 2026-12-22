import Foundation
import StreetPiCore
import XCTest
@testable import StreetPi

@MainActor
final class ServiceAccessTests: XCTestCase {
    func testFixtureGateNeverStartsPageOrStatusRequests() async {
        guard LiveGate.usesFixtures else { return XCTFail("The test host must be on fixtures.") }
        for service in PiService.allCases {
            let result = await ServicePageReader.check(service, source: .home)
            XCTAssertNil(result)
        }
        let result = await RootView(now: .streetFixtureNow).readServiceChecks()
        XCTAssertEqual(result, .interrupted)
    }

    func testDeviceCheckIsAnAnonymousHeaderRead() throws {
        let page = try XCTUnwrap(URL(string: "https://fixture.example.test/"))
        let request = ServicePageReader.request(for: page)
        XCTAssertEqual(request.httpMethod, "HEAD")
        XCTAssertNil(request.httpBody)
        XCTAssertFalse(request.httpShouldHandleCookies)
        XCTAssertTrue(request.allHTTPHeaderFields?.isEmpty ?? true)
        XCTAssertEqual(request.cachePolicy, .reloadIgnoringLocalCacheData)
    }

    func testLocalSessionStopsBeforeFollowingARedirect() throws {
        let origin = try XCTUnwrap(URL(string: "https://house.example.test/api/dns/blocking"))
        let other = try XCTUnwrap(URL(string: "https://other.example.test/"))
        let response = try XCTUnwrap(HTTPURLResponse(
            url: origin, statusCode: 307, httpVersion: nil, headerFields: ["Location": other.absoluteString]
        ))
        let delegate = CertificatePinner()
        let answered = expectation(description: "Redirect decision")
        delegate.urlSession(
            URLSession.shared, task: URLSession.shared.dataTask(with: origin),
            willPerformHTTPRedirection: response, newRequest: URLRequest(url: other)
        ) { request in
            XCTAssertNil(request)
            answered.fulfill()
        }
        wait(for: [answered], timeout: 1)
    }
}
