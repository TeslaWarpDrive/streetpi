import XCTest
@testable import StreetPiCore

final class HomeWriteTests: XCTestCase {
    func testConfirmedPathsAndEncoding() throws {
        let remove = try XCTUnwrap(PiholeHomeWrites.removeExactRule(named: "Ads.Example.Test", denied: true))
        XCTAssertEqual(remove.method, "DELETE")
        XCTAssertEqual(remove.path, "/api/domains/deny/exact/ads.example.test")

        let disable = try XCTUnwrap(
            PiholeHomeWrites.setExactRule(
                named: "news.example.test",
                denied: false,
                enabled: false,
                comment: nil,
                groups: [0]
            )
        )
        XCTAssertEqual(disable.method, "PUT")
        XCTAssertEqual(disable.path, "/api/domains/allow/exact/news.example.test")

        let list = try XCTUnwrap(PiholeHomeWrites.removeBlockList(address: "https://fixture.local/block.txt"))
        XCTAssertEqual(list.method, "DELETE")
        XCTAssertEqual(list.path, "/api/lists/https%3A%2F%2Ffixture.local%2Fblock.txt?type=block")

        let host = try XCTUnwrap(LocalNameDraft.host(address: "192.0.2.10", hostname: "printer.fixture.local"))
        let addHost = try XCTUnwrap(PiholeHomeWrites.addHost(record: host))
        XCTAssertEqual(addHost.method, "PUT")
        XCTAssertEqual(
            addHost.path,
            "/api/config/dns/hosts/192.0.2.10%20printer.fixture.local?restart=false"
        )
        XCTAssertFalse(addHost.path.contains("/api/action/"))

        let cname = try XCTUnwrap(
            LocalNameDraft.cname(alias: "camera.fixture.local", target: "printer.fixture.local")
        )
        let addCNAME = try XCTUnwrap(PiholeHomeWrites.addCNAME(record: cname))
        XCTAssertEqual(
            addCNAME.path,
            "/api/config/dns/cnameRecords/camera.fixture.local%2Cprinter.fixture.local?restart=false"
        )
        XCTAssertNil(PiholeHomeWrites.removeGroup(named: "Default"))
    }

    func testRemoveRuleSucceedsOnlyWhenTheFreshReadIsGone() async throws {
        let transport = ScriptedPiholeTransport(steps: [
            .json(200, #"{"session":{"sid":"sid-a","validity":1800}}"#),
            .json(204, ""),
            .json(200, #"{"domains":[]}"#),
        ])
        let receipt = try await PiholeActions.perform(
            .homeWrite(.removeExactRule(named: "ads.example.test", denied: true)),
            client: client(transport)
        )
        XCTAssertEqual(receipt.title, "Exact rule removed.")
        XCTAssertFalse(receipt.pending)
        XCTAssertEqual(receipt.domainDetail, "Removed")
        XCTAssertEqual(
            transport.sent.map { "\($0.method) \($0.path)" },
            [
                "POST /api/auth",
                "DELETE /api/domains/deny/exact/ads.example.test",
                "GET /api/domains/deny/exact/ads.example.test",
            ]
        )
    }

    func testDisableRuleStaysUnconfirmedWhenTheReadStillShowsOn() async throws {
        let transport = ScriptedPiholeTransport(steps: [
            .json(200, #"{"session":{"sid":"sid-a","validity":1800}}"#),
            .json(200, #"{"domains":[{"domain":"ads.example.test","enabled":true,"groups":[0]}]}"#),
            .json(200, #"{"domains":[{"domain":"ads.example.test","enabled":false}]}"#),
            .json(200, #"{"domains":[{"domain":"ads.example.test","enabled":true}]}"#),
        ])
        let receipt = try await PiholeActions.perform(
            .homeWrite(.setExactRule(named: "ads.example.test", denied: true, enabled: false)),
            client: client(transport)
        )
        XCTAssertTrue(receipt.pending)
        XCTAssertEqual(receipt.title, "Change not verified.")
    }

    func testARefusedWriteIsShown() async {
        let transport = ScriptedPiholeTransport(steps: [
            .json(200, #"{"session":{"sid":"sid-a","validity":1800}}"#),
            .json(403, #"{"error":{"key":"forbidden","message":"No sudo"}}"#),
        ])
        do {
            _ = try await PiholeActions.perform(
                .homeWrite(.addHost(address: "192.0.2.10", hostname: "printer.fixture.local")),
                client: client(transport)
            )
            XCTFail("Expected Pi-hole to refuse the write")
        } catch let problem as PiholeProblem {
            XCTAssertEqual(problem, .refused)
            XCTAssertTrue(problem.detail.contains("Nothing was changed"))
        } catch {
            XCTFail("Unexpected error")
        }
    }

    func testAddBlockListThenGravityNeedsANewerStamp() async throws {
        let transport = ScriptedPiholeTransport(steps: [
            .json(200, #"{"session":{"sid":"sid-a","validity":1800}}"#),
            .json(201, #"{"lists":[{"address":"https://fixture.local/new.txt","type":"block"}]}"#),
            .json(200, """
            {"lists":[{"address":"https://fixture.local/new.txt","type":"block","enabled":true}]}
            """),
            .json(200, #"{"gravity":{"last_update":100}}"#),
            ScriptedPiholeTransport.Step(status: 200, body: Data("Gravity finished\n".utf8)),
            .json(200, #"{"gravity":{"last_update":200}}"#),
        ])
        let receipt = try await PiholeActions.perform(
            .homeWrite(.addBlockList(address: "https://fixture.local/new.txt")),
            client: client(transport)
        )
        XCTAssertEqual(receipt.title, "Block lists updated.")
        XCTAssertEqual(receipt.listsUpdatedAt, Date(timeIntervalSince1970: 200))
        XCTAssertTrue(transport.sent.contains { $0.path == "/api/action/gravity" })
        XCTAssertTrue(transport.sent.contains { $0.path == "/api/lists?type=block" && $0.method == "POST" })
    }

    func testFixtureDeskCanApplyAHomeWrite() {
        let removed = DNSDesk.houseFixture.applying(
            .homeWrite(.removeExactRule(named: "ads.example.test", denied: true))
        )
        XCTAssertFalse(removed.domains.contains { $0.name == "ads.example.test" })
        let group = DNSDesk.houseFixture.applying(.homeWrite(.addGroup(named: "Kids")))
        XCTAssertTrue(group.groupRecords.contains { $0.name == "Kids" })
    }

    private func client(_ transport: ScriptedPiholeTransport) -> PiholeClient {
        PiholeClient(
            transport: transport,
            password: { "fixture-not-a-real-password" },
            now: { .streetFixtureNow }
        )
    }
}
