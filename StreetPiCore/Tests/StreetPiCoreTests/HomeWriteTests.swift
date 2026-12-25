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
            .homeWrite(.removeRule(named: "ads.example.test", denied: true, exact: true)),
            client: client(transport)
        )
        XCTAssertEqual(receipt.title, "Exact rule removed.")
        XCTAssertFalse(receipt.pending)
        XCTAssertEqual(receipt.domainDetail, "Removed")
        let opposite = DNSDomainRule(id: "allow", name: "ads.example.test", denied: false, exact: true, enabled: true)
        var desk = DNSDesk.houseFixture
        desk.domainRules.append(opposite)
        let remaining = desk.adopting(receipt).domainRules.filter { $0.name == opposite.name }
        XCTAssertEqual(remaining, [opposite])
        XCTAssertEqual(
            transport.sent.map { "\($0.method) \($0.path)" },
            [
                "POST /api/auth",
                "DELETE /api/domains/deny/exact/ads.example.test",
                "GET /api/domains/deny/exact/ads.example.test",
            ]
        )
    }

    func testRuleToggleNeedsTheRequestedRuleAndAnExplicitState() async throws {
        let action = HouseholdAction.homeWrite(
            .setRule(named: "ads.example.test", denied: true, exact: true, enabled: true)
        )
        let original = ScriptedPiholeTransport.Step.json(200, """
        {"domains":[{"domain":"ads.example.test","type":"deny","kind":"exact","enabled":false,"groups":[]}]}
        """)
        let updated = #"{"domain":"ads.example.test","type":"deny","kind":"exact","enabled":true}"#
        for row in [
            #"{"domain":"other.example.test","enabled":true}"#,
            #"{"domain":"ads.example.test","type":"allow","enabled":true}"#,
            #"{"domain":"ads.example.test","type":"deny"}"#,
            updated
        ] {
            let transport = ScriptedPiholeTransport(steps: [
                .json(200, #"{"session":{"sid":"fixture","validity":1800}}"#),
                original, .json(204, ""), .json(200, "{\"domains\":[\(row)]}")
            ])
            let receipt = try await PiholeActions.perform(action, client: client(transport))
            XCTAssertEqual(receipt.pending, row != updated)
            let body = try XCTUnwrap(transport.sent.first { $0.method == "PUT" }?.body)
            let fields = try XCTUnwrap(JSONSerialization.jsonObject(with: body) as? [String: Any])
            XCTAssertEqual(fields["groups"] as? [Int], [])
        }
    }

    func testMissingCurrentRecordsCannotSupplyFieldsForAnEdit() async throws {
        let edits: [(HomeWrite, String)] = [
            (.setRule(named: "ads.example.test", denied: true, exact: true, enabled: false),
             #"{"domains":[{"domain":"other.example.test","enabled":true,"groups":[1]}]}"#),
            (.setRule(named: "ads.example.test", denied: true, exact: true, enabled: false),
             #"{"domains":[{"domain":"ads.example.test","enabled":true}]}"#),
            (.setBlockList(address: "https://fixture.test/list", enabled: false), #"{"lists":[]}"#),
            (.setAllowList(address: "https://fixture.test/list", enabled: true), #"{"lists":[]}"#),
            (.setGroup(named: "Guests", enabled: true), #"{"groups":[]}"#),
            (.setClientComment(named: "192.0.2.1", comment: "Desk"), #"{"clients":[]}"#)
        ]
        for (write, read) in edits {
            let transport = ScriptedPiholeTransport(steps: [
                .json(200, #"{"session":{"sid":"fixture","validity":1800}}"#), .json(200, read), .json(204, "")
            ])
            let receipt = try await PiholeActions.perform(.homeWrite(write), client: client(transport))
            XCTAssertEqual(receipt, PiholeActions.unconfirmed)
            XCTAssertEqual(transport.sent.map(\.method), ["POST", "GET"])
        }
    }

    func testDisplayDefaultsAreNotWriteVerification() async throws {
        let writes: [(HomeWrite, String)] = [
            (.addGroup(named: "Guests"), #"{"groups":[{"name":"Guests"}]}"#),
            (.removeClient(named: "192.0.2.1"), #"{"clients":[{}]}"#),
            (.addBlockList(address: "https://fixture.test/list"),
             #"{"lists":[{"address":"https://fixture.test/list"}]}"#)
        ]
        for (write, read) in writes {
            let transport = ScriptedPiholeTransport(steps: [
                .json(200, #"{"session":{"sid":"fixture","validity":1800}}"#), .json(204, ""), .json(200, read),
                .json(200, #"{"gravity":{"last_update":100}}"#)
            ])
            let receipt = try await PiholeActions.perform(.homeWrite(write), client: client(transport))
            XCTAssertEqual(receipt, PiholeActions.unconfirmed)
            XCTAssertEqual(transport.sent.count, 3)
        }
    }

    func testDisableRuleStaysUnconfirmedWhenTheReadStillShowsOn() async throws {
        let transport = ScriptedPiholeTransport(steps: [
            .json(200, #"{"session":{"sid":"sid-a","validity":1800}}"#),
            .json(200, #"{"domains":[{"domain":"ads.example.test","enabled":true,"groups":[0]}]}"#),
            .json(200, #"{"domains":[{"domain":"ads.example.test","enabled":false}]}"#),
            .json(200, #"{"domains":[{"domain":"ads.example.test","enabled":true}]}"#),
        ])
        let receipt = try await PiholeActions.perform(
            .homeWrite(.setRule(named: "ads.example.test", denied: true, exact: true, enabled: false)),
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
            .json(200, """
            {"lists":[{"address":"https://fixture.local/new.txt","type":"block","enabled":true,"status":1}]}
            """),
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

    func testNewerGravityCannotVerifyAListWithoutAUsableCopy() async throws {
        for status in [#","status":4"#, #","status":0"#, ""] {
            let transport = ScriptedPiholeTransport(steps: [
                .json(200, #"{"session":{"sid":"fixture"}}"#), .json(201, "{}"),
                .json(200, """
                {"lists":[{"address":"https://fixture.test/new","type":"block","enabled":true,"status":1}]}
                """),
                .json(200, #"{"gravity":{"last_update":100}}"#),
                .json(200, "Gravity finished"),
                .json(200, #"{"gravity":{"last_update":200}}"#),
                .json(200, """
                {"lists":[
                    {"address":"https://fixture.test/new","type":"allow","enabled":true,"status":1},
                    {"address":"https://fixture.test/new","type":"block","enabled":true\(status)}
                ]}
                """)
            ])
            let receipt = try await PiholeActions.perform(
                .homeWrite(.addBlockList(address: "https://fixture.test/new")), client: client(transport)
            )
            XCTAssertEqual(receipt, PiholeActions.unconfirmed, status)
            XCTAssertEqual(transport.sent.last?.path, "/api/lists")
        }
    }

    func testAllowListUsesTheAllowPathThenGravity() async throws {
        let remove = try XCTUnwrap(PiholeHomeWrites.removeAllowList(address: "https://fixture.local/allow.txt"))
        XCTAssertEqual(remove.method, "DELETE")
        XCTAssertEqual(remove.path, "/api/lists/https%3A%2F%2Ffixture.local%2Fallow.txt?type=allow")
        XCTAssertFalse(remove.path.contains("type=block"))
        let disable = try XCTUnwrap(
            PiholeHomeWrites.setAllowList(
                address: "https://fixture.local/allow.txt",
                enabled: false,
                comment: "House allow list",
                groups: [0]
            )
        )
        XCTAssertEqual(disable.method, "PUT")
        XCTAssertEqual(disable.path, "/api/lists/https%3A%2F%2Ffixture.local%2Fallow.txt?type=allow")

        let transport = ScriptedPiholeTransport(steps: [
            .json(200, #"{"session":{"sid":"sid-a","validity":1800}}"#),
            .json(201, #"{"lists":[{"address":"https://fixture.local/open.txt","type":"allow"}]}"#),
            .json(200, """
            {"lists":[{"address":"https://fixture.local/open.txt","type":"allow","enabled":true}]}
            """),
            .json(200, #"{"gravity":{"last_update":100}}"#),
            ScriptedPiholeTransport.Step(status: 200, body: Data("Gravity finished\n".utf8)),
            .json(200, #"{"gravity":{"last_update":200}}"#),
            .json(200, """
            {"lists":[{"address":"https://fixture.local/open.txt","type":"allow","enabled":true,"status":2}]}
            """),
        ])
        let receipt = try await PiholeActions.perform(
            .homeWrite(.addAllowList(address: "https://fixture.local/open.txt")),
            client: client(transport)
        )
        XCTAssertEqual(receipt.title, "Allow lists updated.")
        XCTAssertEqual(receipt.listsUpdatedAt, Date(timeIntervalSince1970: 200))
        XCTAssertEqual(
            transport.sent.map { "\($0.method) \($0.path)" },
            [
                "POST /api/auth",
                "POST /api/lists?type=allow",
                "GET /api/lists",
                "GET /api/stats/summary",
                "POST /api/action/gravity",
                "GET /api/stats/summary",
                "GET /api/lists",
            ]
        )
        XCTAssertFalse(transport.sent.contains { $0.path.contains("type=block") })
        let kept = DNSDesk.houseFixture.applying(
            .homeWrite(.removeAllowList(address: "https://fixture.local/allow.txt"))
        )
        XCTAssertFalse(kept.lists.contains { $0.kind == "allow" && $0.address == "https://fixture.local/allow.txt" })
        XCTAssertTrue(kept.lists.contains { $0.kind == "block" })
    }

    func testARefusedAllowListWriteIsShown() async throws {
        let transport = ScriptedPiholeTransport(steps: [
            .json(200, #"{"session":{"sid":"sid-a","validity":1800}}"#),
            .json(403, #"{"error":{"key":"forbidden","message":"Forbidden","hint":null}}"#),
        ])
        do {
            _ = try await PiholeActions.perform(
                .homeWrite(.addAllowList(address: "https://fixture.local/open.txt")),
                client: client(transport)
            )
            XCTFail("Expected Pi-hole to refuse the write")
        } catch let problem as PiholeProblem {
            XCTAssertEqual(problem, .refused)
            XCTAssertTrue(problem.detail.contains("Nothing was changed"))
        } catch {
            XCTFail("Unexpected error")
        }
        XCTAssertEqual(transport.sent.map(\.path), ["/api/auth", "/api/lists?type=allow"])
        XCTAssertFalse(transport.sent.contains { $0.path.contains("gravity") })
    }

    func testFixtureDeskCanApplyAHomeWrite() {
        let removed = DNSDesk.houseFixture.applying(
            .homeWrite(.removeRule(named: "ads.example.test", denied: true, exact: true))
        )
        XCTAssertFalse(removed.domains.contains { $0.name == "ads.example.test" })
        let group = DNSDesk.houseFixture.applying(.homeWrite(.addGroup(named: "Kids")))
        XCTAssertTrue(group.groupRecords.contains { $0.name == "Kids" })
    }

    func testARegexRuleIsNotSentToTheExactPath() async throws {
        let regex = try XCTUnwrap(
            PiholeHomeWrites.removeRule(named: "ads.example.test", denied: true, exact: false)
        )
        XCTAssertEqual(regex.path, "/api/domains/deny/regex/ads.example.test")
        XCTAssertFalse(regex.path.contains("/exact/"))

        let transport = ScriptedPiholeTransport(steps: [
            .json(200, #"{"session":{"sid":"sid-a","validity":1800}}"#),
            .json(204, ""),
            .json(200, #"{"domains":[]}"#),
        ])
        let receipt = try await PiholeActions.perform(
            .homeWrite(.removeRule(named: "ads.example.test", denied: true, exact: false)),
            client: client(transport)
        )
        XCTAssertEqual(receipt.title, "Regex rule removed.")
        XCTAssertFalse(receipt.pending)
        XCTAssertEqual(receipt.domainExact, false)
        XCTAssertEqual(
            transport.sent.map { "\($0.method) \($0.path)" },
            [
                "POST /api/auth",
                "DELETE /api/domains/deny/regex/ads.example.test",
                "GET /api/domains/deny/regex/ads.example.test",
            ]
        )
        XCTAssertFalse(transport.sent.contains { $0.path.contains("/exact/") })

        var desk = DNSDesk.houseFixture
        desk.domainRules.append(
            DNSDomainRule(
                id: "regex-ads", name: "ads.example.test", denied: true, exact: false, enabled: true
            )
        )
        desk.domains = desk.domainRules.map(\.row)
        let kept = desk.applying(
            .homeWrite(.removeRule(named: "ads.example.test", denied: true, exact: false))
        )
        XCTAssertTrue(kept.domainRules.contains { $0.exact && $0.name == "ads.example.test" })
        XCTAssertFalse(kept.domainRules.contains { !$0.exact && $0.name == "ads.example.test" })
    }

    func testRegexToggleAndRemovalKeepTheStoredWhitespace() async throws {
        let collection = Data("""
        {"domains":[
            {"domain":"ads.example.test","kind":"regex","enabled":true},
            {"domain":" ads.example.test ","kind":"regex","enabled":true}
        ]}
        """.utf8)
        var desk = DNSDesk.houseFixture
        desk.domainRules = try PiholeDecode.domainRules(from: collection, denied: true)
        let key = try XCTUnwrap(desk.domainRules.last?.name)
        XCTAssertEqual(key, " ads.example.test ")
        let transport = ScriptedPiholeTransport(steps: [
            .json(200, #"{"session":{"sid":"fixture","validity":1800}}"#),
            .json(200, """
            {"domains":[{"domain":" ads.example.test ","kind":"regex","enabled":true,"groups":[2]}]}
            """),
            .json(204, ""),
            .json(200, #"{"domains":[{"domain":" ads.example.test ","kind":"regex","enabled":false}]}"#),
            .json(204, ""), .json(200, #"{"domains":[]}"#)
        ])
        let pi = client(transport)
        let toggle = try await PiholeActions.perform(
            .homeWrite(.setRule(named: key, denied: true, exact: false, enabled: false)), client: pi
        )
        XCTAssertEqual(toggle.domainName, key)
        desk = desk.adopting(toggle)
        XCTAssertEqual(desk.domainRules.map(\.enabled), [true, false])
        let removal = try await PiholeActions.perform(
            .homeWrite(.removeRule(named: key, denied: true, exact: false)), client: pi
        )
        XCTAssertEqual(removal.domainName, key)
        XCTAssertEqual(desk.adopting(removal).domainRules.map(\.name), ["ads.example.test"])
        let path = "/api/domains/deny/regex/%20ads.example.test%20"
        XCTAssertEqual(transport.sent.dropFirst().map(\.path), Array(repeating: path, count: 5))
        XCTAssertEqual(transport.sent.dropFirst().map(\.method), ["GET", "PUT", "GET", "DELETE", "GET"])
    }

    func testRegexReadCannotSubstituteAnUnpaddedKey() async throws {
        let transport = ScriptedPiholeTransport(steps: [
            .json(200, #"{"session":{"sid":"fixture"}}"#),
            .json(200, #"{"domains":[{"domain":"ads.example.test","kind":"regex","enabled":true,"groups":[0]}]}"#)
        ])
        let receipt = try await PiholeActions.perform(
            .homeWrite(.setRule(named: "ads.example.test ", denied: true, exact: false, enabled: false)),
            client: client(transport)
        )
        XCTAssertEqual(receipt, PiholeActions.unconfirmed)
        XCTAssertEqual(transport.sent.map(\.method), ["POST", "GET"])
        XCTAssertNil(PiholeHomeWrites.removeRule(named: " \t ", denied: true, exact: false))
    }

    func testListItemPathUsesTheStoredAddress() throws {
        let data = Data(#"{"lists":[{"address":" https://fixture.test/list "}]}"#.utf8)
        let address = try XCTUnwrap(PiholeDecode.lists(from: data).first?.address)
        XCTAssertEqual(
            PiholeHomeWrites.removeBlockList(address: address)?.path,
            "/api/lists/%20https%3A%2F%2Ffixture.test%2Flist%20?type=block"
        )
    }

    func testLocalRecordRemovalUsesTheWholeStoredLine() async throws {
        let lines = Data(#"{"hosts":["192.0.2.10 printer.test"," 192.0.2.10 printer.test "]}"#.utf8)
        let record = try XCTUnwrap(PiholeDecode.hostRecords(from: lines).last?.record)
        let transport = ScriptedPiholeTransport(steps: [
            .json(200, #"{"session":{"sid":"fixture"}}"#), .json(204, ""),
            .json(200, #"{"hosts":["192.0.2.10 printer.test"]}"#)
        ])
        let receipt = try await PiholeActions.perform(
            .homeWrite(.removeHost(record: record)), client: client(transport)
        )
        XCTAssertFalse(receipt.pending)
        XCTAssertEqual(
            transport.sent.first { $0.method == "DELETE" }?.path,
            "/api/config/dns/hosts/%20192.0.2.10%20printer.test%20?restart=false"
        )
        XCTAssertEqual(
            PiholeHomeWrites.removeCNAME(record: " alias.test,printer.test ")?.path,
            "/api/config/dns/cnameRecords/%20alias.test%2Cprinter.test%20?restart=false"
        )
        XCTAssertNil(PiholeHomeWrites.removeHost(record: " \n "))
        XCTAssertNil(PiholeHomeWrites.removeCNAME(record: " "))
    }

    func testClientCommentConfirmationDistinguishesClearingWithoutShowingTheNote() {
        for blank in ["", " \n "] {
            let clear = HomeWrite.setClientComment(named: "192.0.2.1", comment: blank)
            XCTAssertEqual(clear.confirmation, "The comment for 192.0.2.1 will be cleared.")
        }
        let change = HomeWrite.setClientComment(named: "192.0.2.1", comment: "Private note")
        XCTAssertEqual(change.confirmation, "The comment for 192.0.2.1 will change.")
    }

    func testClientCanBeAddedWithoutACommentAndAnExistingNoteCanBeCleared() async throws {
        let blank = ScriptedPiholeTransport.Step.json(200, #"{"clients":[{"client":"192.0.2.1","comment":null}]}"#)
        let transport = ScriptedPiholeTransport(steps: [
            .json(200, #"{"session":{"sid":"fixture","validity":1800}}"#),
            .json(201, "{}"), blank,
            .json(200, #"{"clients":[{"client":"192.0.2.1","comment":"Desk","groups":[2]}]}"#),
            .json(204, ""), blank
        ])
        let pi = client(transport)
        for write in [
            HomeWrite.addClient(named: "192.0.2.1", comment: ""),
            .setClientComment(named: "192.0.2.1", comment: " ")
        ] {
            let receipt = try await PiholeActions.perform(.homeWrite(write), client: pi)
            XCTAssertFalse(receipt.pending)
        }
        let writes = transport.sent.filter { $0.path.hasPrefix("/api/clients") && $0.method != "GET" }
        XCTAssertEqual(writes.map(\.method), ["POST", "PUT"])
        for request in writes {
            let body = try XCTUnwrap(request.body)
            let fields = try XCTUnwrap(JSONSerialization.jsonObject(with: body) as? [String: Any])
            XCTAssertTrue(fields["comment"] is NSNull)
            XCTAssertEqual(fields["groups"] as? [Int], request.method == "PUT" ? [2] : [0])
        }
    }

    func testADraftThatNeverSendsIsRefused() async {
        XCTAssertEqual(
            HomeWrite.addGroup(named: "Default").draftRefusal,
            "Default is already the house group. Choose another name."
        )
        XCTAssertEqual(
            HomeWrite.addClient(named: "living room", comment: "House").draftRefusal,
            "A client record cannot contain a space."
        )
        XCTAssertEqual(
            HouseholdAction.homeWrite(.addGroup(named: "Default")).draftRefusal,
            HomeWrite.addGroup(named: "Default").draftRefusal
        )

        let transport = ScriptedPiholeTransport(steps: [])
        for write in [
            HomeWrite.addGroup(named: "Default"),
            .addClient(named: "living room", comment: "House"),
        ] {
            do {
                _ = try await PiholeActions.perform(.homeWrite(write), client: client(transport))
                XCTFail("Expected the draft to be refused before any send")
            } catch let problem as PiholeProblem {
                XCTAssertEqual(problem, .invalidDraft)
                XCTAssertEqual(problem.title, "That change was not sent.")
            } catch {
                XCTFail("Unexpected error")
            }
        }
        XCTAssertTrue(transport.sent.isEmpty)
    }

    private func client(_ transport: ScriptedPiholeTransport) -> PiholeClient {
        PiholeClient(
            transport: transport,
            password: { "fixture-not-a-real-password" },
            now: { .streetFixtureNow }
        )
    }
}
