import XCTest
@testable import StreetPiCore

final class HomeAssistantReaderTests: XCTestCase {
    private let health = ScriptedStatusPageTransport.Step.json(200, #"{"message":"API running."}"#)
    private let entity = #"{"entity_id":"sensor.fixture_1","state":"ready"}"#

    private func reader(
        _ store: MemorySecretStore, _ transport: ScriptedStatusPageTransport
    ) -> HomeAssistantReader {
        HomeAssistantReader(store: store) { request in
            XCTAssertFalse(request.post)
            XCTAssertEqual(request.url.scheme, "https")
            XCTAssertEqual(request.url.host, "assistant.test")
            XCTAssertTrue(request.authorization == "Bearer fake-assistant-only")
            XCTAssertFalse(String(reflecting: request).contains("fake-assistant-only"))
            return try await transport.get(path: request.url.absoluteString)
        }
    }

    private func save(_ store: MemorySecretStore) throws {
        try SecureService.homeAssistant.save(
            address: "https://assistant.test/", credential: "fake-assistant-only", in: store
        )
    }

    func testHealthThenCollectionAndIndividualState() async throws {
        let store = MemorySecretStore()
        try save(store)
        let transport = ScriptedStatusPageTransport(steps: [
            health, .json(200, "[\(entity)]"), health, .json(200, entity)
        ])
        let assistant = reader(store, transport)
        let states = try await assistant.states(mode: .home)
        let single = try await assistant.state(of: "sensor.fixture_1", mode: .home)
        XCTAssertEqual(states, [single])
        XCTAssertEqual(single.state, "ready")
        XCTAssertEqual(transport.paths, [
            "https://assistant.test/api/", "https://assistant.test/api/states",
            "https://assistant.test/api/", "https://assistant.test/api/states/sensor.fixture_1"
        ])
    }

    func testNoFallbackToHouseControlOrInsecureOrAwayHosts() async throws {
        let store = MemorySecretStore()
        let slot = SecureService.homeAssistant
        try SecureService.houseControl.save(address: "https://control.test", credential: "fake-control", in: store)
        let transport = ScriptedStatusPageTransport(steps: [])
        let assistant = reader(store, transport)
        XCTAssertNil(slot.load(from: store))
        XCTAssertThrowsError(try slot.save(address: "http://assistant.test", credential: "fake", in: store))
        XCTAssertThrowsError(try slot.save(address: "https://assistant.test", credential: "", in: store))
        let missing = try? await assistant.states(mode: .home)
        XCTAssertNil(missing)
        try save(store)
        let gateway = try XCTUnwrap(AwayGatewaySettings(
            url: "https://assistant.test", clientID: "fixture", clientSecret: "fixture"
        ))
        let box = MailboxSetup(
            address: try XCTUnwrap(MailboxAddress(text: "https://mailbox.test")),
            token: try XCTUnwrap(MailboxToken(text: "fixture-not-a-real-read-token"))
        )
        for mode in [ConnectionMode.awayLive(gateway), .awayMailbox(box), .offline] {
            let result = try? await assistant.states(mode: mode)
            XCTAssertNil(result)
        }
        for name in ["sensor", "sensor.", "../states", "sensor.name/extra", "sensor.name?x", "sensor.%2F"] {
            let result = try? await assistant.state(of: name, mode: .home)
            XCTAssertNil(result)
        }
        try store.delete(for: slot.rawValue)
        XCTAssertNil(slot.load(from: store))
        XCTAssertNotNil(SecureService.houseControl.load(from: store))
        XCTAssertTrue(transport.paths.isEmpty)
    }

    func testRedirectRefusalWrongAPIAndWrongEntity() async throws {
        let store = MemorySecretStore()
        try save(store)
        let transport = ScriptedStatusPageTransport(steps: [
            .json(307, "{}"), .json(401, "{}"), .json(200, #"{"message":"different API"}"#),
            health, .json(200, entity)
        ])
        let assistant = reader(store, transport)
        for _ in 0..<3 {
            let result = try? await assistant.states(mode: .home)
            XCTAssertNil(result)
        }
        XCTAssertEqual(transport.paths, Array(repeating: "https://assistant.test/api/", count: 3))
        let wrong = try? await assistant.state(of: "sensor.other", mode: .home)
        XCTAssertNil(wrong)
        XCTAssertEqual(transport.paths.last, "https://assistant.test/api/states/sensor.other")
    }

    func testMalformedPortsCannotReplaceSavedSettings() throws {
        let store = MemorySecretStore()
        try save(store)
        let service = SecureService.homeAssistant
        let original = try XCTUnwrap(service.load(from: store))
        for address in ["https://fixture.test:/", "https://fixture.test:99999999999999999999999"] {
            XCTAssertThrowsError(try service.save(address: address, credential: "fake", in: store))
            XCTAssertEqual(service.load(from: store), original)
        }
    }
}
