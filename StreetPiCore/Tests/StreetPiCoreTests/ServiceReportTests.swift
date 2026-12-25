import XCTest
@testable import StreetPiCore

final class ServiceReportTests: XCTestCase {
    private let now = Date.streetFixtureNow

    func testOnlyConfirmedQueriesCountAsAllowedInDomainReview() {
        XCTAssertEqual(QueryOutcomeMap.outcome(status: "UNKNOWN"), .unknown)
        XCTAssertEqual(QueryOutcomeMap.outcome(status: "RETRIED_DNSSEC"), .unknown)
        XCTAssertEqual(QueryOutcomeMap.outcome(status: "REGEX_CNAME"), .blocked)
        XCTAssertEqual(QueryOutcomeMap.outcome(status: "EXTERNAL_BLOCKED_EDE15"), .blocked)
        XCTAssertEqual(QueryOutcomeMap.outcome(status: "CACHE"), .allowed)
        XCTAssertEqual(QueryOutcomeMap.outcome(status: "FORWARDED"), .allowed)
    }

    func testInventoryCoversHouseChecksWithoutClaimingTheInternetPing() {
        let board = StatusPageFixture.previewBoard()
        let services = PiService.Section.allCases.flatMap(\.services)
        XCTAssertEqual(services, PiService.allCases)
        let checks = services.filter { $0 != .kuma }.flatMap { ServiceReport($0, board: board, now: now).checks }
        XCTAssertEqual(ServiceReport(.kuma, board: board, now: now).checks.count, board.services.count)
        let monitored = board.services.map(\.name).filter { $0 != "Internet" }
        XCTAssertEqual(checks.map(\.name).sorted(), monitored.sorted())
        XCTAssertEqual(checks.filter { $0.beat == nil }.map(\.name), [StatusPageCopy.backupMonitor])
        for service in PiService.Section.streaming.services {
            let report = ServiceReport(service, board: board, now: now)
            XCTAssertTrue(report.streamingAdvice?.contains("Both routes answered") == true)
        }
    }

    func testWrongSectionMissingOrAmbiguousEvidenceCannotConfirmAService() {
        var document = StatusPageFixture.previewDocument()
        let history = StatusPageFixture.previewHistory()
        for index in document.sections.indices where document.sections[index].name == "Streaming" {
            let monitors = document.sections[index].monitors
            document.sections[index].monitors += monitors
        }
        let duplicate = HouseStatusBoard.make(document: document, history: history, now: now)
        document.sections[0].name = "Unrelated"
        let other = HouseStatusBoard.make(document: document, history: history, now: now)
        for board in [duplicate, other, .notSetUp()] {
            let report = ServiceReport(.streams, board: board, now: now)
            XCTAssertTrue(report.checks.allSatisfy { $0.state == .unknown })
            XCTAssertEqual(report.summary, "0 of 3 up")
        }
    }

    func testLocalAndExternalResultsUseNamesAndActualBeatTimes() throws {
        let now = Date(timeIntervalSince1970: 1_704_067_320)
        let history = try StatusHistory.decode(Data("""
        {"heartbeatList":{
          "901":[{"time":"2024-01-01 00:01:45","status":1,"ping":21},
                 {"time":"2024-01-01 00:00:00","status":0}],
          "902":[{"time":"2024-01-01 00:01:50","status":0,"ping":"bad"},
                 {"time":"2024-01-01 00:00:20","status":1}]
        }}
        """.utf8))
        let document = StatusPageDocument(title: "House", published: true, sections: [
            StatusSection(name: " streaming ", monitors: [
                StatusMonitor(id: 902, name: " MEDIAFLOW proxy (public) ", type: "http"),
                StatusMonitor(id: 901, name: "MediaFlow internal", type: "http"),
            ]),
        ])
        let board = HouseStatusBoard.make(document: document, history: history, now: now)
        let report = ServiceReport(.proxy, board: board, now: now)
        XCTAssertEqual(report.summary, "1 down")
        XCTAssertTrue(report.streamingAdvice?.contains("answered locally") == true)
        let local = try XCTUnwrap(report.checks.first { $0.role == .local })
        XCTAssertEqual(local.beat?.milliseconds, 21)
        XCTAssertEqual(local.lastFailure, now.addingTimeInterval(-120))
        let external = try XCTUnwrap(report.checks.first { $0.role == .external })
        XCTAssertNil(external.beat?.milliseconds)
        XCTAssertEqual(external.lastSuccess, now.addingTimeInterval(-100))
        let later = ServiceReport(.proxy, board: board, now: now.addingTimeInterval(400))
        XCTAssertEqual(later.checks.first?.word, "Old reading")
        XCTAssertTrue(later.streamingAdvice?.contains("need recent") == true)
    }

    func testWeeklyBackupCanBecomeOverdueWhileTheBoardIsRetained() throws {
        let document = StatusPageFixture.previewDocument()
        let monitors = document.sections.flatMap(\.monitors)
        let monitor = try XCTUnwrap(monitors.first { $0.name == StatusPageCopy.backupMonitor })
        var history = StatusPageFixture.previewHistory()
        let run = StatusBeat(status: 1, time: now)
        history.latest[monitor.id] = run
        history.successes[monitor.id] = run
        let board = HouseStatusBoard.make(document: document, history: history, now: now)
        let deadline = now.addingTimeInterval(StatusPageCopy.backupLimit)
        XCTAssertEqual(ServiceReport(.backup, board: board, now: deadline.addingTimeInterval(-1)).summary, "1 of 1 up")
        XCTAssertEqual(ServiceReport(.backup, board: board, now: deadline).summary, "1 down")
    }

    func testMailboxDoesNotClaimIndependentStreamingChecksOrDeviceTimes() throws {
        let report = ServiceReport(.proxy, board: try FixtureBook.awayBoard().status, now: now, mailbox: true)
        XCTAssertFalse(report.checks.isEmpty)
        XCTAssertTrue(report.checks.allSatisfy { $0.beat == nil })
        XCTAssertNil(report.streamingAdvice)
    }

    func testFailedMailboxBackupIsDownWithoutMailboxHistory() throws {
        var latest = try FixtureBook.away(named: "away-live")
        latest.backup?.ok = false
        let board = try XCTUnwrap(AwayBoard.make(latest: latest, history: nil).status)
        XCTAssertNil(board.history)
        let backup = try XCTUnwrap(board.services.first { $0.name == StatusPageCopy.backupMonitor })
        XCTAssertEqual(backup.state, .notResponding)
        let report = ServiceReport(.backup, board: board, now: now, mailbox: true)
        XCTAssertEqual(report.checks.first?.state, .notResponding)
        XCTAssertEqual(report.checks.first?.word, "Down")
        XCTAssertEqual(report.summary, "1 down")
        XCTAssertNil(report.checks.first?.beat)
    }

    func testPageAccessIsRestrictedToFixedHTTPSDestinationsAndLiveRoutes() throws {
        XCTAssertEqual(PiService.allCases.filter { $0.webPage != nil }, [.streams, .proxy, .metadata, .site, .letters])
        for service in PiService.allCases {
            XCTAssertFalse(service.permitsWebAccess(atHome: true, live: false))
            XCTAssertEqual(service.permitsWebAccess(atHome: false, live: true), service.section == .sites)
            guard let page = service.webPage else { continue }
            XCTAssertEqual(page.scheme, "https")
            XCTAssertNil(page.user)
            XCTAssertNil(page.password)
            XCTAssertNil(page.query)
            XCTAssertNil(page.fragment)
            XCTAssertTrue(service.permitsWebAccess(atHome: true, live: true))
        }
        XCTAssertTrue(PageCheck.response(301).detail.contains("stopped"))
        XCTAssertTrue(PageCheck.response(403).detail.contains("access"))
        XCTAssertTrue(PageCheck.response(405).detail.contains("does not support"))
        XCTAssertTrue(PageCheck.response(503).detail.contains("error"))
    }
}
