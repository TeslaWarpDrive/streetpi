import Foundation
import XCTest
@testable import StreetPiCore

private actor ControlFixture: NetdataTransport {
    private(set) var calls: [String] = []
    private var states: [String]
    private let charts: String
    private let postStatus: Int

    init(states: [String], charts: String = "{}", postStatus: Int = 202) {
        self.states = states
        self.charts = charts
        self.postStatus = postStatus
    }

    func send(_ request: SecureRequest) throws -> StatusPageHTTPResponse {
        guard request.url.scheme == "https", request.url.host == "fixture.test",
              request.authorization == "Bearer fake-for-tests" else { throw SecureServiceError.refused }
        calls.append((request.post ? "POST " : "GET ") + request.url.path)
        if request.post { return StatusPageHTTPResponse(status: postStatus, body: Data()) }
        guard !states.isEmpty else { throw SecureServiceError.unavailable }
        return StatusPageHTTPResponse(status: 200, body: Data(states.removeFirst().utf8))
    }

    func get(_ path: String) -> NetdataReply {
        calls.append("GET " + path)
        let body = path == "/api/v2/info" ? #"{"hostname":"fixture"}"# : charts
        return NetdataReply(status: 200, body: Data(body.utf8))
    }
}

final class HouseControlTests: XCTestCase {
    typealias Step = ScriptedStatusPageTransport.Step
    private let running = #"{"running":true}"#
    private let stopped = #"{"running":false}"#

    private func saved() throws -> MemorySecretStore {
        let store = MemorySecretStore()
        try SecureService.houseControl.save(address: "https://fixture.test", credential: "fake-for-tests", in: store)
        return store
    }

    private func client(
        _ fixture: ControlFixture, steps: [Step] = [], store: MemorySecretStore? = nil,
        pi: ScriptedPiholeTransport = ScriptedPiholeTransport(steps: [])
    ) throws -> HouseControlClient {
        HouseControlClient(
            store: try store ?? saved(), send: { try await fixture.send($0) },
            kuma: ScriptedStatusPageTransport(steps: steps), netdata: fixture, pi: pi,
            now: { Date(timeIntervalSince1970: 1_700_000_000) }
        )
    }

    private func page(_ name: String, section: String = "Internet", key: Int = 42) -> Step {
        .json(200, """
        {"config":{"title":"House","published":true},"publicGroupList":[
        {"name":"\(section)","monitorList":[{"name":"\(name)","id":\(key),"type":"http"}]}]}
        """)
    }

    private func beat(_ seconds: Int, status: Int = 1) -> Step {
        .json(200, """
        {"heartbeatList":{"42":[{"time":"2023-11-14 22:13:\(seconds)","status":\(status)}]}}
        """)
    }

    private func run(_ control: HouseControl, _ client: HouseControlClient) async -> HouseControlClient.Result {
        await client.perform(control, mode: .home, faceID: .passed, current: { true })
    }

    func testClosedTargetsAndConfirmation() throws {
        let board = StatusPageFixture.previewBoard()
        XCTAssertEqual(HouseMonitor.available(on: board).count, 28)
        XCTAssertEqual(Set(HouseMonitor.catalog.map(\.id)).count, 28)
        XCTAssertEqual(HouseService.allCases.count, 12)
        XCTAssertEqual(HouseContainer.allCases.count, 10)
        XCTAssertEqual(HouseControl.actions(for: .kuma), [.restartService(.kuma)])
        XCTAssertEqual(HouseControl.restartContainer(.redis).monitors.map(\.id), ["streaming-container-redis"])
        XCTAssertEqual(HouseControl.actions(for: .letters), [])
        XCTAssertEqual(HouseControl.actions(for: .site), [])
        let actions = PiService.allCases.flatMap { HouseControl.actions(for: $0) }
        XCTAssertEqual(actions.count, 23)
        for control in actions + HouseMonitor.catalog.flatMap({ monitor in
            MonitorOperation.allCases.map { HouseControl.monitor(monitor, $0) }
        }) {
            let action = HouseholdAction.houseControl(control)
            let confirmation = ActionPolicy.confirmation(for: action)
            XCTAssertTrue(confirmation.requiresFaceID)
            XCTAssertFalse(try XCTUnwrap(confirmation.explanation).isEmpty)
            XCTAssertFalse(PiholeActionRoute.callsTheAPI(action))
        }
    }

    func testMissingInsecureOrChangedSettingsAndViewOnlyModesSendNothing() async throws {
        let fixture = ControlFixture(states: [running])
        let store = MemorySecretStore()
        let service = SecureService.houseControl
        for address in ["", "http://fixture.test", "https://x@fixture.test", "https://fixture.test/path",
                        "https://fixture.test?a", "https://fixture.test#x", "https://fixture.test:0"] {
            XCTAssertThrowsError(try service.save(address: address, credential: "fake", in: store))
        }
        for credential in ["", " ", "fake\r\nheader"] {
            XCTAssertThrowsError(try service.save(address: "https://fixture.test", credential: credential, in: store))
        }
        let client = try client(fixture, store: store)
        let action = HouseControl.restartService(.kuma)
        let missing = await run(action, client)
        XCTAssertEqual(missing, .unavailable)
        try service.save(address: "https://fixture.test", credential: "fake-for-tests", in: store)
        XCTAssertFalse(String(reflecting: try XCTUnwrap(service.load(from: store))).contains("fake-for-tests"))
        let mailbox = MailboxSetup(
            address: try XCTUnwrap(MailboxAddress(text: "https://mailbox.test")),
            token: try XCTUnwrap(MailboxToken(text: "fixture-not-a-real-read-token"))
        )
        let other = try XCTUnwrap(AwayGatewaySettings(url: "https://other.test", clientID: "x", clientSecret: "x"))
        for mode in [ConnectionMode.offline, .awayMailbox(mailbox), .awayLive(other)] {
            let result = await client.perform(action, mode: mode, faceID: .passed, current: { true })
            XCTAssertEqual(result, .unavailable)
        }
        for face in [FaceIDPrompt.notAsked, .failed, .cancelled, .denied] {
            let result = await client.perform(action, mode: .home, faceID: face, current: { true })
            XCTAssertEqual(result, .unavailable)
        }
        let changed = await client.perform(action, mode: .home, faceID: .passed, current: { false })
        XCTAssertEqual(changed, .unavailable)
        let calls = await fixture.calls
        XCTAssertEqual(calls, [])
    }

    func testPiHoleNeedsBothRunningAndAnAnsweringLoginRead() async throws {
        for dns in [false, true] {
            let pi = ScriptedPiholeTransport(steps: [.json(200, "{\"dns\":\(dns)}")])
            let fixture = ControlFixture(states: [running])
            let result = await run(.restartService(.pihole), try client(fixture, pi: pi))
            XCTAssertEqual(result, dns ? .verified : .unconfirmed)
            XCTAssertEqual(pi.sent.map(\.path), ["/api/info/login"])
            XCTAssertEqual(pi.sent.first?.headers, [:])
            XCTAssertNil(pi.sent.first?.body)
            let calls = await fixture.calls
            XCTAssertEqual(calls, ["POST /house-control/services/pihole/restart", "GET /house-control/services/pihole"])
        }
        let result = await run(.restartService(.pihole), try client(ControlFixture(states: [stopped])))
        XCTAssertEqual(result, .unconfirmed)
    }

    func testCredentialRemovedDuringVerificationInvalidatesTheResult() async throws {
        let store = try saved()
        let fixture = ControlFixture(states: [running])
        let client = HouseControlClient(
            store: store, send: { request in
                if !request.post { try store.delete(for: SecureService.houseControl.rawValue) }
                return try await fixture.send(request)
            },
            kuma: ScriptedStatusPageTransport(steps: [page("Unbound")]), netdata: fixture,
            pi: ScriptedPiholeTransport(steps: [])
        )
        let result = await run(.restartService(.kuma), client)
        XCTAssertEqual(result, .unconfirmed)
    }

    func testRefusalAndReadRetriesNeverRepeatTheWrite() async throws {
        let refused = ControlFixture(states: [], postStatus: 403)
        let refusal = await run(.restartService(.kuma), try client(refused))
        XCTAssertEqual(refusal, .refused)
        let fixture = ControlFixture(states: [stopped, running])
        let retry = try client(fixture, steps: [page("Unbound")])
        let result = await retry.perform(
            .restartService(.kuma), mode: .home, faceID: .passed, current: { true }, wait: {}
        )
        XCTAssertEqual(result, .verified)
        let calls = await fixture.calls
        XCTAssertEqual(calls.filter { $0.hasPrefix("POST") }.count, 1)
    }

    func testNetdataFallbackAndKumaPageOnFixtureGateway() async throws {
        let fixture = ControlFixture(states: [running, running])
        let client = try client(fixture, steps: [page("Unbound")])
        let gateway = try XCTUnwrap(AwayGatewaySettings(url: "https://fixture.test", clientID: "x", clientSecret: "x"))
        let result = await client.perform(.restartService(.netdata), mode: .awayLive(gateway),
                                          faceID: .passed, current: { true })
        XCTAssertEqual(result, .verified)
        let calls = await fixture.calls
        XCTAssertEqual(Array(calls.suffix(2)), ["GET /api/v1/info", "GET /api/v2/info"])
        let kuma = await run(.restartService(.kuma), client)
        XCTAssertEqual(kuma, .verified)
        let invalidClient = try self.client(ControlFixture(states: [running]), steps: [.json(200, "{}")])
        let invalid = await run(.restartService(.kuma), invalidClient)
        XCTAssertEqual(invalid, .unconfirmed)
    }

    func testServiceAndContainerNeedFreshChecksAndMatchingDockerGroup() async throws {
        let unbound = page("Unbound")
        let action = HouseControl.restartService(.unbound)
        for (next, status) in [(10, 1), (20, 0), (20, 1)] {
            let steps = [unbound, beat(10), unbound, beat(next, status: status)]
            let result = await run(action, try client(ControlFixture(states: [running]), steps: steps))
            XCTAssertEqual(result, next > 10 && status == 1 ? .verified : .unconfirmed)
        }
        let redis = page("Container: redis", section: "Streaming")
        for group in ["aiometadata", "redis"] {
            let charts = """
            {"charts":{"test":{"type":"cgroup_docker_\(group)","context":"cgroup.docker"}}}
            """
            let fixture = ControlFixture(states: [running], charts: charts)
            let steps = [redis, beat(10), redis, beat(20)]
            let result = await run(.restartContainer(.redis), try client(fixture, steps: steps))
            XCTAssertEqual(result, group == "aiometadata" ? .unconfirmed : .verified)
            let calls = await fixture.calls
            XCTAssertEqual(calls, [
                "POST /house-control/containers/redis/restart",
                "GET /house-control/containers/redis",
                "GET /api/v1/charts",
            ])
        }
    }

    func testBackupRejectsBusyAndRequiresLaterSuccessfulCheckInAfterCompletion() async throws {
        let backup = page("Weekly SD backup", section: "Backups")
        let busy = ControlFixture(states: [running])
        let result = await run(.startBackup, try client(busy))
        XCTAssertEqual(result, .busy)
        let calls = await busy.calls
        XCTAssertEqual(calls, ["GET /house-control/backup"])
        for (state, next, status) in [(running, 20, 1), (stopped, 10, 1), (stopped, 20, 0), (stopped, 20, 1)] {
            let fixture = ControlFixture(states: [stopped, state])
            let steps = [backup, beat(10), backup, beat(next, status: status)]
            let result = await run(.startBackup, try client(fixture, steps: steps))
            XCTAssertEqual(result, state == stopped && next > 10 && status == 1 ? .verified : .unconfirmed)
        }
    }

    func testMonitorRequiresNamedMembershipAndStateOrNewerBeat() async throws {
        let monitor = try XCTUnwrap(HouseMonitor.catalog.first { $0.name == "Unbound" })
        let check = page("Unbound")
        let fixture = ControlFixture(states: [#"{"paused":true}"#, #"{"paused":false}"#, #"{"paused":false}"#])
        let other = try client(fixture, steps: [page("Unbound", section: "Other")])
        let wrong = await run(.monitor(monitor, .pause), other)
        XCTAssertEqual(wrong, .unavailable)
        let calls = await fixture.calls
        XCTAssertEqual(calls, [])
        let client = try client(fixture, steps: [check, check, check])
        let expected: [(MonitorOperation, HouseControlClient.Result)] = [
            (.pause, .verified), (.resume, .verified), (.pause, .unconfirmed)
        ]
        for (operation, answer) in expected {
            let result = await run(.monitor(monitor, operation), client)
            XCTAssertEqual(result, answer)
        }
        for next in [10, 20] {
            let steps = [check, beat(10), check, beat(next, status: 0)]
            let control = ControlFixture(states: [#"{"paused":false}"#])
            let result = await run(.monitor(monitor, .forceCheck), try self.client(control, steps: steps))
            XCTAssertEqual(result, next > 10 ? .verified : .unconfirmed)
        }
        let missingState = try self.client(ControlFixture(states: ["{}"]), steps: [check, beat(10), check, beat(20)])
        let unconfirmed = await run(.monitor(monitor, .forceCheck), missingState)
        XCTAssertEqual(unconfirmed, .unconfirmed)
    }
}
