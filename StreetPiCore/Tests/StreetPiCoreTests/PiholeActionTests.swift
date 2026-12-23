import XCTest
@testable import StreetPiCore

final class PiholeActionTests: XCTestCase {
    func testWritesShareOneSession() async throws {
        let transport = ScriptedPiholeTransport(steps: [
            .json(200, #"{"session":{"sid":"sid-a","validity":1800}}"#),
            .json(200, #"{"blocking":"disabled","timer":30}"#),
            .json(200, #"{"blocking":"disabled","timer":30}"#),
            .json(200, #"{"blocking":"disabled","timer":300}"#),
            .json(200, #"{"blocking":"disabled","timer":300}"#),
            .json(200, #"{"blocking":"disabled","timer":1800}"#),
            .json(200, #"{"blocking":"disabled","timer":1800}"#),
            .json(200, #"{"blocking":"disabled","timer":720}"#),
            .json(200, #"{"blocking":"disabled","timer":720}"#),
            .json(200, #"{"blocking":"enabled","timer":null}"#),
            .json(200, #"{"blocking":"enabled","timer":null}"#),
            .json(200, #"{"domains":[{"domain":"ads.example.test"}]}"#),
            .json(200, #"{"domains":[{"domain":"ads.example.test","enabled":true,"kind":"exact","type":"deny"}]}"#),
            .json(200, #"{"processed":{"success":[{"item":"news.example.test"}],"errors":[]}}"#),
            .json(200, #"{"domains":[{"domain":"news.example.test","enabled":true}]}"#),
            .json(200, #"{"gravity":{"last_update":100}}"#),
            ScriptedPiholeTransport.Step(status: 200, body: gravityBody),
            .json(200, #"{"gravity":{"last_update":200,"domains_being_blocked":4321}}"#),
        ])
        let client = makeClient(transport)
        let pause30 = try await send(.pauseAdBlocking(.thirtySeconds), client: client)
        let pause5 = try await send(.pauseAdBlocking(.fiveMinutes), client: client)
        let pause30m = try await send(.pauseAdBlocking(.thirtyMinutes), client: client)
        let custom = try XCTUnwrap(PauseLength(seconds: 12 * 60))
        let pauseCustom = try await send(.pauseAdBlocking(custom), client: client)
        let resume = try await send(.resumeAdBlocking, client: client)
        let blocked = try await send(.blockDomain(named: "Ads.Example.Test"), client: client)
        let allowed = try await send(.allowDomain(named: "news.example.test"), client: client)
        let gravity = try await send(.updateBlockLists, client: client)

        XCTAssertEqual(pause30.blocking?.pause, .thirtySeconds)
        XCTAssertTrue(pause30.detail.contains("30 seconds"))
        XCTAssertEqual(pause5.blocking?.pause, .fiveMinutes)
        XCTAssertEqual(pause30m.blocking?.pause, .thirtyMinutes)
        XCTAssertTrue(pauseCustom.detail.contains("12 minutes"))
        XCTAssertEqual(resume.blocking?.enabled, true)
        XCTAssertEqual(resume.title, "Ad blocking is on.")
        XCTAssertEqual(blocked.domainName, "ads.example.test")
        XCTAssertEqual(blocked.domainDetail, "Blocked")
        XCTAssertEqual(allowed.domainName, "news.example.test")
        XCTAssertTrue(gravity.detail.contains("4321"))
        XCTAssertEqual(gravity.listsUpdatedAt, Date(timeIntervalSince1970: 200))

        let posts = transport.sent.filter { $0.method == "POST" }
        XCTAssertEqual(posts[1].body, Data("{\"blocking\":false,\"timer\":30}".utf8))
        XCTAssertEqual(posts[2].body, Data("{\"blocking\":false,\"timer\":300}".utf8))
        XCTAssertEqual(posts[3].body, Data("{\"blocking\":false,\"timer\":1800}".utf8))
        XCTAssertEqual(posts[4].body, Data("{\"blocking\":false,\"timer\":720}".utf8))
        XCTAssertEqual(posts[5].body, Data("{\"blocking\":true,\"timer\":null}".utf8))
        let paths = transport.sent.map { "\($0.method) \($0.path)" }
        XCTAssertEqual(paths, [
            "POST /api/auth",
            "POST /api/dns/blocking", "GET /api/dns/blocking",
            "POST /api/dns/blocking", "GET /api/dns/blocking",
            "POST /api/dns/blocking", "GET /api/dns/blocking",
            "POST /api/dns/blocking", "GET /api/dns/blocking",
            "POST /api/dns/blocking", "GET /api/dns/blocking",
            "POST /api/domains/deny/exact", "GET /api/domains/deny/exact",
            "POST /api/domains/allow/exact", "GET /api/domains/allow/exact",
            "GET /api/stats/summary", "POST /api/action/gravity", "GET /api/stats/summary",
        ])
        let writes = transport.sent.filter { $0.path != "/api/auth" }
        XCTAssertTrue(writes.allSatisfy { $0.headers[FTLSessionPolicy.sidHeader] == "sid-a" })
        XCTAssertEqual(transport.sent.filter { $0.path == "/api/auth" }.count, 1)
        let described = transport.sent.map { String(describing: $0) }.joined(separator: "\n")
        XCTAssertFalse(described.contains(Self.fixturePassword))
        XCTAssertFalse(described.contains("sid-a"))
        let spoken = [pause30, pause5, resume, blocked, allowed, gravity].map { "\($0.title) \($0.detail)" }.joined()
        XCTAssertFalse(spoken.contains(Self.fixturePassword))
        XCTAssertFalse(spoken.contains("sid-a"))
        XCTAssertFalse(spoken.contains("192.168"))
    }

    func testTheDeskFollowsThePiAnswer() async throws {
        let transport = ScriptedPiholeTransport(steps: [
            .json(200, #"{"session":{"sid":"sid-a","validity":1800}}"#),
            .json(200, #"{"blocking":"disabled","timer":300}"#),
            .json(200, #"{"blocking":"disabled","timer":30.0}"#),
        ])
        let client = makeClient(transport)
        let receipt = try await send(.pauseAdBlocking(.fiveMinutes), client: client)
        let desk = DNSDesk.houseFixture.adopting(receipt)
        XCTAssertTrue(receipt.pending, "The requested duration did not take effect.")
        XCTAssertEqual(desk.blocking.pause, .thirtySeconds)
        XCTAssertNotEqual(desk.blocking.pause, .fiveMinutes)
        let asked = DNSDesk.houseFixture.applying(.pauseAdBlocking(.fiveMinutes))
        XCTAssertEqual(asked.blocking.pause, .fiveMinutes)
        XCTAssertNotEqual(desk, asked)
    }

    func testFractionalTimerReflectsElapsedTimeAndResumeMustReadEnabled() async throws {
        let transport = ScriptedPiholeTransport(steps: [
            .json(200, #"{"session":{"sid":"sid-a"}}"#),
            .json(200, #"{"blocking":"disabled","timer":30}"#),
            .json(200, #"{"blocking":"disabled","timer":29.6}"#),
            .json(200, #"{"blocking":"enabled"}"#),
            .json(200, #"{"blocking":"disabled","timer":24}"#),
        ])
        let client = makeClient(transport)
        let pause = try await send(.pauseAdBlocking(.thirtySeconds), client: client)
        XCTAssertFalse(pause.pending)
        XCTAssertEqual(pause.blocking?.pauseEndsAt, Date.streetFixtureNow.addingTimeInterval(29))
        let resume = try await send(.resumeAdBlocking, client: client)
        XCTAssertTrue(resume.pending)
        XCTAssertEqual(resume.blocking?.enabled, false)
    }

    func testInternationalExactRuleVerifiesEitherReturnedSpelling() async throws {
        for (name, spelling) in [
            ("bücher.example", #","unicode":"bücher.example""#),
            ("xn--bcher-kva.example", "")
        ] {
            let transport = ScriptedPiholeTransport(steps: [
                .json(200, #"{"session":{"sid":"fixture"}}"#), .json(201, "{}"),
                .json(200, """
                {"domains":[{"domain":"xn--bcher-kva.example"\(spelling),"enabled":true,"kind":"exact","type":"deny"}]}
                """)
            ])
            let receipt = try await send(.blockDomain(named: name), client: makeClient(transport))
            XCTAssertFalse(receipt.pending)
            XCTAssertEqual(receipt.domainName, name)
        }
    }

    func testReadbackNeverConfirmsMissingDisabledOrDifferentRules() async throws {
        for read in [
            ScriptedPiholeTransport.Step.json(200, #"{"domains":[]}"#),
            .json(200, #"{"domains":[{"domain":"ads.example.test","enabled":false}]}"#),
            .json(200, #"{"domains":[{"domain":"ads.example.test","enabled":true,"type":"allow"}]}"#),
            .json(200, #"{"domains":[{"domain":"ads.example.test","enabled":true,"kind":"regex"}]}"#),
            .json(200, #"{"domains":[{"domain":"other.example.test","enabled":true}]}"#),
            .json(200, #"{"domains":[{"domain":"ads.example.test"}]}"#),
            .fail(.offline),
        ] {
            let transport = ScriptedPiholeTransport(steps: [
                .json(200, #"{"session":{"sid":"sid-a"}}"#), .json(201, "{}"), read,
            ])
            let receipt = try await send(.blockDomain(named: "ads.example.test"), client: makeClient(transport))
            XCTAssertTrue(receipt.pending)
            XCTAssertEqual(DNSDesk.houseFixture.adopting(receipt), .houseFixture)
            XCTAssertEqual(transport.sent.map(\.method), ["POST", "POST", "GET"])
        }
    }

    func testAVerifiedBlockOrAllowShowsOnTheDomainsRules() async throws {
        let blockTransport = ScriptedPiholeTransport(steps: [
            .json(200, #"{"session":{"sid":"sid-a"}}"#),
            .json(201, "{}"),
            .json(200, #"{"domains":[{"domain":"track.example.test","enabled":true,"kind":"exact","type":"deny"}]}"#),
        ])
        let blocked = try await send(.blockDomain(named: "track.example.test"), client: makeClient(blockTransport))
        XCTAssertFalse(blocked.pending)
        XCTAssertEqual(blocked.domainExact, true)
        let afterBlock = DNSDesk.houseFixture.adopting(blocked)
        XCTAssertTrue(afterBlock.domainRules.contains {
            $0.name == "track.example.test" && $0.denied && $0.exact && $0.enabled
        })
        XCTAssertTrue(afterBlock.domains.contains { $0.name == "track.example.test" && $0.detail == "Blocked" })
        XCTAssertTrue(afterBlock.domainRules.contains { $0.name == "ads.example.test" && $0.exact })

        let allowTransport = ScriptedPiholeTransport(steps: [
            .json(200, #"{"session":{"sid":"sid-a"}}"#),
            .json(200, #"{"processed":{"success":[{"item":"open.example.test"}],"errors":[]}}"#),
            .json(200, #"{"domains":[{"domain":"open.example.test","enabled":true,"kind":"exact","type":"allow"}]}"#),
        ])
        let allowed = try await send(.allowDomain(named: "open.example.test"), client: makeClient(allowTransport))
        XCTAssertFalse(allowed.pending)
        XCTAssertEqual(allowed.domainExact, true)
        let afterAllow = DNSDesk.houseFixture.adopting(allowed)
        XCTAssertTrue(afterAllow.domainRules.contains {
            $0.name == "open.example.test" && !$0.denied && $0.exact && $0.enabled
        })
        XCTAssertTrue(afterAllow.domains.contains { $0.name == "open.example.test" && $0.detail == "Allowed" })
    }

    func testNoSuccessForAContradictionMissingTimerOrLostResponse() async throws {
        for read in [
            ScriptedPiholeTransport.Step.json(200, #"{"blocking":"enabled"}"#),
            .json(200, #"{"blocking":"disabled","timer":null}"#),
            .json(200, #"{"blocking":"disabled","timer":3600}"#),
            .json(200, #"{"blocking":"disabled","timer":true}"#),
            .json(200, #"{"blocking":"disabled","timer":1e90}"#),
            .fail(.offline),
        ] {
            let transport = ScriptedPiholeTransport(steps: [
                .json(200, #"{"session":{"sid":"sid-a"}}"#),
                .json(200, #"{"blocking":"disabled","timer":30}"#), read,
            ])
            let receipt = try await send(.pauseAdBlocking(.thirtySeconds), client: makeClient(transport))
            XCTAssertTrue(receipt.pending)
            XCTAssertEqual(transport.sent.count, 3)
        }
    }

    func testOldGravityStampCannotVerifyAnUpdate() async throws {
        let transport = ScriptedPiholeTransport(steps: [
            .json(200, #"{"session":{"sid":"sid-a"}}"#),
            .json(200, #"{"gravity":{"last_update":200}}"#),
            ScriptedPiholeTransport.Step(status: 200, body: gravityBody),
            .json(200, #"{"gravity":{"last_update":200}}"#),
        ])
        let receipt = try await send(.updateBlockLists, client: makeClient(transport))
        XCTAssertTrue(receipt.pending)
        XCTAssertNil(receipt.listsUpdatedAt)
    }

    func testFailuresStayInPlainWords() async {
        let refused = ScriptedPiholeTransport(steps: [
            .json(200, #"{"session":{"sid":"sid-a","validity":1800}}"#),
            .json(403, #"{"error":{"key":"forbidden"}}"#),
        ])
        let client = makeClient(refused)
        let before = DNSDesk.houseFixture
        do {
            _ = try await send(.pauseAdBlocking(.thirtySeconds), client: client)
            XCTFail("Expected a refusal")
        } catch let problem as PiholeProblem {
            XCTAssertEqual(problem, .refused)
            XCTAssertTrue(problem.detail.contains("Nothing was changed"))
            XCTAssertFalse(problem.detail.contains("403"))
            XCTAssertEqual(before, DNSDesk.houseFixture)
        } catch {
            XCTFail("Unexpected error")
        }

        let busy = ScriptedPiholeTransport(steps: [
            .json(200, #"{"session":{"sid":"sid-a","validity":1800}}"#),
            .json(200, #"{"gravity":{"last_update":100}}"#),
            .json(409, #"{"error":{"key":"gravity_running"}}"#),
        ])
        let busyClient = makeClient(busy)
        do {
            _ = try await send(.updateBlockLists, client: busyClient)
            XCTFail("Expected a busy Pi")
        } catch let problem as PiholeProblem {
            XCTAssertEqual(problem, .busy)
            XCTAssertTrue(problem.title.contains("already running"))
            XCTAssertFalse(problem.detail.contains("409"))
        } catch {
            XCTFail("Unexpected error")
        }
    }

    func testGravityFailureIsPlain() async {
        let transport = ScriptedPiholeTransport(steps: [
            .json(200, #"{"session":{"sid":"sid-a","validity":1800}}"#),
            .json(200, #"{"gravity":{"last_update":100}}"#),
            ScriptedPiholeTransport.Step(status: 200, body: Data("Gravity failed\n".utf8)),
        ])
        let client = makeClient(transport)
        do {
            _ = try await send(.updateBlockLists, client: client)
            XCTFail("Expected gravity to fail")
        } catch let problem as PiholeProblem {
            XCTAssertEqual(problem, .gravityFailed)
            XCTAssertTrue(problem.detail.contains("Nothing else was changed"))
            XCTAssertFalse(problem.detail.contains("Gravity failed"))
        } catch {
            XCTFail("Unexpected error")
        }
        let gravity = PiholeWrites.gravity()
        XCTAssertEqual(gravity.path, "/api/action/gravity")
        XCTAssertEqual(gravity.body, Data("{}".utf8))
        XCTAssertEqual(gravity.timeout, 300)
        XCTAssertFalse(String(describing: gravity).contains("{}"))
    }

    func testABadNameIsNotSent() async {
        let transport = ScriptedPiholeTransport(steps: [])
        let client = makeClient(transport)
        do {
            _ = try await client.block(domain: "not a domain")
            XCTFail("Expected a bad name")
        } catch let problem as PiholeProblem {
            XCTAssertEqual(problem, .invalidDomain)
        } catch {
            XCTFail("Unexpected error")
        }
        XCTAssertTrue(transport.sent.isEmpty)
        XCTAssertFalse(PiholeActionRoute.callsTheAPI(.refresh))
        XCTAssertFalse(PiholeActionRoute.callsTheAPI(.signOutOfAdBlocker))
        XCTAssertTrue(PiholeActionRoute.callsTheAPI(.updateBlockLists))
        XCTAssertTrue(PiholeActionRoute.callsTheAPI(.pauseAdBlocking(.thirtySeconds)))
    }

    func testASecondClientReusesTheStoredSession() async throws {
        let store = MemorySIDStore()
        let transport = ScriptedPiholeTransport(steps: [
            .json(200, #"{"session":{"sid":"sid-a","validity":1800}}"#),
            .json(200, #"{"blocking":"disabled","timer":30}"#),
            .json(200, #"{"blocking":"enabled","timer":null}"#),
            .json(204, "{}"),
        ])
        let first = PiholeClient(
            transport: transport,
            password: { Self.fixturePassword },
            now: { .streetFixtureNow },
            sessions: store
        )
        _ = try await first.pause(seconds: 30)
        let second = PiholeClient(
            transport: transport,
            password: { Self.fixturePassword },
            now: { .streetFixtureNow },
            sessions: store
        )
        _ = try await second.resume()
        XCTAssertEqual(store.loadSID(), "sid-a")
        XCTAssertEqual(transport.sent.map(\.path), ["/api/auth", "/api/dns/blocking", "/api/dns/blocking"])
        XCTAssertEqual(transport.sent[2].headers[FTLSessionPolicy.sidHeader], "sid-a")
        await second.signOut()
        XCTAssertNil(store.loadSID())
        XCTAssertEqual(transport.sent.last?.method, "DELETE")
        let described = transport.sent.map { String(describing: $0) }.joined(separator: " ")
        XCTAssertFalse(described.contains("sid-a"))
        XCTAssertFalse(described.contains(Self.fixturePassword))
    }

    func testAPIPathsDropTheRepeatedRoot() {
        XCTAssertEqual(PiholeAPIPath.underAPIRoot("/api/dns/blocking"), "dns/blocking")
        XCTAssertEqual(PiholeAPIPath.underAPIRoot("/api/action/gravity"), "action/gravity")
        XCTAssertEqual(PiholeAPIPath.underAPIRoot("/api/domains/allow/exact"), "domains/allow/exact")
        XCTAssertFalse(PiholeAPIPath.underAPIRoot("/api/dns/blocking").contains("192.168"))
    }

    func testColoredGravityStillReadsTheCount() throws {
        let raw = Data("\u{1B}[32m[i] Number of gravity domains: 1,234\u{1B}[0m\n".utf8)
        let report = try PiholeDecode.gravity(from: raw)
        XCTAssertEqual(report.domainCount, 1_234)
        XCTAssertEqual(report.detail, "The Pi is now using 1234 domains on the block lists.")
        XCTAssertFalse(report.detail.contains("["))
    }

    private static let fixturePassword = "fixture-not-a-real-password"

    private func makeClient(_ transport: ScriptedPiholeTransport) -> PiholeClient {
        PiholeClient(transport: transport, password: { Self.fixturePassword }, now: { .streetFixtureNow })
    }

    private func send(_ action: HouseholdAction, client: PiholeClient) async throws -> ActionReceipt {
        try await PiholeActions.perform(action, client: client)
    }

    private var gravityBody: Data {
        Data("  [i] Number of gravity domains: 4321 (4321 unique domains)\n".utf8)
    }
}

private final class MemorySIDStore: FTLSessionStoring, @unchecked Sendable {
    private let lock = NSLock()
    private var value: String?

    func loadSID() -> String? {
        lock.lock()
        defer { lock.unlock() }
        return value
    }

    func saveSID(_ sid: String) {
        lock.lock()
        value = sid
        lock.unlock()
    }

    func clearSID() {
        lock.lock()
        value = nil
        lock.unlock()
    }
}
