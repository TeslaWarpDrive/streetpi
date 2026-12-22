import StreetPiCore
import XCTest
@testable import StreetPi

extension DesignSnapshotTests {
    func testHouseholdServices() {
        let board = StatusPageFixture.previewBoard()
        assertHomeDetail(.services, name: "pi-services", board: board)
        for service in PiService.allCases {
            let slug = service.rawValue.lowercased().replacingOccurrences(of: " ", with: "-")
            assertHomeDetail(.service(service), name: "pi-service-\(slug)", board: board)
        }
    }

    func testServiceTroubleAndReadOnlyStates() throws {
        let document = StatusPageFixture.previewDocument()
        let monitor = try XCTUnwrap(document.sections.flatMap(\.monitors).first { $0.name == "AIOStreams (public)" })
        var history = StatusPageFixture.previewHistory()
        history.latest[monitor.id] = StatusBeat(status: 0, time: .streetFixtureNow)
        history.successes[monitor.id] = StatusBeat(status: 1, time: Date.streetFixtureNow.addingTimeInterval(-120))
        let board = HouseStatusBoard.make(document: document, history: history, now: .streetFixtureNow)
        assertHomeDetail(.service(.streams), name: "pi-streams-public-down", board: board)
        assertHomeDetail(.service(.kuma), name: "pi-kuma-missing", board: .notSetUp())
        assertHomeDetail(.service(.piHole), name: "pi-filter-offline", board: board, away: .unreachable)
        let mailbox = try FixtureBook.awayBoard()
        assertHomeDetail(
            .service(.proxy), name: "pi-proxy-mailbox", board: try XCTUnwrap(mailbox.status),
            away: .reading(generatedAt: .streetFixtureNow, problem: nil, note: nil)
        )
    }
}
