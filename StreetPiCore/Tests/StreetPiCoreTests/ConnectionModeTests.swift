import Foundation
import XCTest
@testable import StreetPiCore

final class ConnectionModeTests: XCTestCase {
    private let start = Date(timeIntervalSince1970: 1_000_000)

    private func gateway() throws -> AwayGatewaySettings {
        try XCTUnwrap(AwayGatewaySettings(
            url: "https://gateway.example.test",
            clientID: "test-client.access",
            clientSecret: "cfast_FAKE_not_a_real_secret"
        ))
    }

    private func mailbox() throws -> MailboxSetup {
        MailboxSetup(
            address: try XCTUnwrap(MailboxAddress(text: "https://mailbox.example.test")),
            token: try XCTUnwrap(MailboxToken(text: "fixture-not-a-real-read-token"))
        )
    }

    private struct Row {
        var pi: Bool
        var saved: AwayGatewaySettings?
        var answered: Bool
        var box: MailboxSetup?
        var expected: ConnectionMode
    }

    func testDecisionTable() throws {
        let gateway = try gateway()
        let mailbox = try mailbox()
        let rows: [Row] = [
            Row(pi: true, saved: gateway, answered: true, box: mailbox, expected: .home),
            Row(pi: true, saved: nil, answered: false, box: nil, expected: .home),
            Row(pi: false, saved: gateway, answered: true, box: mailbox, expected: .awayLive(gateway)),
            Row(pi: false, saved: gateway, answered: true, box: nil, expected: .awayLive(gateway)),
            Row(pi: false, saved: gateway, answered: false, box: mailbox, expected: .awayMailbox(mailbox)),
            Row(pi: false, saved: nil, answered: false, box: mailbox, expected: .awayMailbox(mailbox)),
            Row(pi: false, saved: nil, answered: true, box: mailbox, expected: .awayMailbox(mailbox)),
            Row(pi: false, saved: gateway, answered: false, box: nil, expected: .offline),
            Row(pi: false, saved: nil, answered: false, box: nil, expected: .offline),
        ]
        for row in rows {
            let mode = ConnectionMode.choose(
                piAnswered: row.pi,
                gateway: row.saved,
                gatewayAnswered: row.answered,
                mailbox: row.box
            )
            XCTAssertEqual(mode, row.expected)
        }
    }

    func testTheGatewayIsNotDialedAtHome() async throws {
        let dialed = Flag()
        let prober = ConnectionProber(
            piAnswers: { true },
            gatewayAnswers: { _ in
                dialed.raise()
                return true
            }
        )
        let mode = await prober.mode(gateway: try gateway(), mailbox: nil)
        XCTAssertEqual(mode, .home)
        XCTAssertFalse(dialed.raised)
    }

    func testTheGatewayIsTriedBeforeTheMailbox() async throws {
        let gateway = try gateway()
        let live = ConnectionProber(piAnswers: { false }, gatewayAnswers: { _ in true })
        let liveMode = await live.mode(gateway: gateway, mailbox: try mailbox())
        XCTAssertEqual(liveMode, .awayLive(gateway))
        let quiet = ConnectionProber(piAnswers: { false }, gatewayAnswers: { _ in false })
        let quietMode = await quiet.mode(gateway: gateway, mailbox: try mailbox())
        XCTAssertEqual(quietMode, .awayMailbox(try mailbox()))
    }

    func testTheFirstAnswerIsNeverHeld() {
        var dwell = ConnectionDwell()
        XCTAssertEqual(dwell.settle(.offline, trigger: .launch, now: start), .offline)
    }

    func testAChangeWaitsOutTheDwell() throws {
        var dwell = ConnectionDwell()
        _ = dwell.settle(.home, trigger: .launch, now: start)
        let away = ConnectionMode.awayLive(try gateway())
        XCTAssertEqual(dwell.settle(away, trigger: .foreground, now: start.addingTimeInterval(9)), .home)
        XCTAssertEqual(dwell.secondsLeft(now: start.addingTimeInterval(9)), 1)
        XCTAssertEqual(dwell.settle(away, trigger: .requestFailed, now: start.addingTimeInterval(10)), away)
    }

    func testANewNetworkSkipsTheDwell() throws {
        var dwell = ConnectionDwell()
        _ = dwell.settle(.home, trigger: .launch, now: start)
        let away = ConnectionMode.awayLive(try gateway())
        XCTAssertEqual(dwell.settle(away, trigger: .pathChanged, now: start.addingTimeInterval(1)), away)
        XCTAssertEqual(dwell.settle(.home, trigger: .foreground, now: start.addingTimeInterval(2)), away)
        XCTAssertEqual(dwell.settle(.home, trigger: .settingsChanged, now: start.addingTimeInterval(2)), .home)
    }

    func testAPullSkipsTheDwell() throws {
        var dwell = ConnectionDwell()
        _ = dwell.settle(.home, trigger: .launch, now: start)
        let away = ConnectionMode.awayLive(try gateway())
        XCTAssertEqual(dwell.settle(away, trigger: .manual, now: start.addingTimeInterval(1)), away)
        XCTAssertEqual(dwell.settle(.home, trigger: .requestFailed, now: start.addingTimeInterval(2)), away)
    }

    func testReprobesWaitForCompletionAndCooldown() {
        var dwell = ConnectionDwell()
        _ = dwell.settle(.home, trigger: .launch, now: start)
        XCTAssertTrue(dwell.wantsReprobe(now: start))
        XCTAssertFalse(dwell.wantsReprobe(now: start.addingTimeInterval(30)))
        dwell.requestSucceeded()
        XCTAssertFalse(dwell.wantsReprobe(now: start.addingTimeInterval(30)))
        dwell.reprobeFinished(now: start.addingTimeInterval(30))
        for second in 0..<10 {
            XCTAssertFalse(dwell.wantsReprobe(now: start.addingTimeInterval(30 + Double(second))))
        }
        XCTAssertTrue(dwell.wantsReprobe(now: start.addingTimeInterval(40)))
    }

    func testLaterGatewayOutageFallsBackWithoutASuccessfulRead() async throws {
        let gateway = try gateway()
        let mailbox = try mailbox()
        let live = ConnectionMode.awayLive(gateway)
        var dwell = ConnectionDwell()
        _ = dwell.settle(live, trigger: .launch, now: start)
        XCTAssertTrue(dwell.wantsReprobe(now: start))
        // The first re-probe still finds the same gateway. No read succeeds afterward.
        XCTAssertEqual(dwell.settle(live, trigger: .requestFailed, now: start.addingTimeInterval(10)), live)
        dwell.reprobeFinished(now: start.addingTimeInterval(10))
        XCTAssertFalse(dwell.wantsReprobe(now: start.addingTimeInterval(19)))
        XCTAssertTrue(dwell.wantsReprobe(now: start.addingTimeInterval(20)))
        let outage = ConnectionProber(piAnswers: { false }, gatewayAnswers: { _ in false })
        let fallback = await outage.mode(gateway: gateway, mailbox: mailbox)
        XCTAssertEqual(
            dwell.settle(fallback, trigger: .requestFailed, now: start.addingTimeInterval(20)),
            .awayMailbox(mailbox)
        )
    }

    func testOfflineKeepsLookingWithoutOverlappingProbes() {
        var dwell = ConnectionDwell()
        _ = dwell.settle(.offline, trigger: .launch, now: start)
        XCTAssertTrue(dwell.wantsReprobe(now: start))
        XCTAssertFalse(dwell.wantsReprobe(now: start))
        dwell.reprobeFinished(now: start)
        XCTAssertTrue(dwell.wantsReprobe(now: start.addingTimeInterval(10)))
    }

    func testASuccessfulReadRearmsTheProbeAfterCompletion() {
        var dwell = ConnectionDwell()
        _ = dwell.settle(.home, trigger: .launch, now: start)
        XCTAssertTrue(dwell.wantsReprobe(now: start))
        dwell.reprobeFinished(now: start)
        dwell.requestSucceeded()
        XCTAssertTrue(dwell.wantsReprobe(now: start.addingTimeInterval(1)))
    }

    func testAHealthyMailboxComesHomeWhenThePiAnswers() async throws {
        let gateway = try gateway()
        let mailbox = try mailbox()
        let away = ConnectionMode.awayMailbox(mailbox)
        XCTAssertTrue(away.looksAgain(readFailed: false, keyRejected: false))

        var dwell = ConnectionDwell()
        XCTAssertEqual(dwell.settle(away, trigger: .launch, now: start), away)

        let quiet = ConnectionProber(piAnswers: { false }, gatewayAnswers: { _ in false })
        let stillAway = await quiet.mode(gateway: gateway, mailbox: mailbox)
        XCTAssertEqual(stillAway, away)

        let dialed = Flag()
        let found = await ConnectionProber(
            piAnswers: { true },
            gatewayAnswers: { _ in
                dialed.raise()
                return true
            }
        ).mode(gateway: gateway, mailbox: mailbox)
        XCTAssertEqual(found, .home)
        XCTAssertFalse(dialed.raised)
        XCTAssertEqual(dwell.settle(found, trigger: .requestFailed, now: start.addingTimeInterval(9)), away)
        XCTAssertEqual(dwell.settle(found, trigger: .requestFailed, now: start.addingTimeInterval(10)), .home)
        XCTAssertFalse(ConnectionMode.home.looksAgain(readFailed: false, keyRejected: false))
    }

    func testAHealthyLiveGatewayComesHomeWhenThePiAnswers() async throws {
        let gateway = try gateway()
        let mailbox = try mailbox()
        let away = ConnectionMode.awayLive(gateway)
        XCTAssertTrue(away.looksAgain(readFailed: false, keyRejected: false))

        var dwell = ConnectionDwell()
        XCTAssertEqual(dwell.settle(away, trigger: .launch, now: start), away)

        let quiet = ConnectionProber(piAnswers: { false }, gatewayAnswers: { _ in true })
        let stillAway = await quiet.mode(gateway: gateway, mailbox: mailbox)
        XCTAssertEqual(stillAway, away)

        let dialed = Flag()
        let found = await ConnectionProber(
            piAnswers: { true },
            gatewayAnswers: { _ in
                dialed.raise()
                return true
            }
        ).mode(gateway: gateway, mailbox: mailbox)
        XCTAssertEqual(found, .home)
        XCTAssertFalse(dialed.raised)
        XCTAssertEqual(dwell.settle(found, trigger: .requestFailed, now: start.addingTimeInterval(9)), away)
        XCTAssertEqual(dwell.settle(found, trigger: .requestFailed, now: start.addingTimeInterval(10)), .home)
        XCTAssertFalse(ConnectionMode.home.looksAgain(readFailed: false, keyRejected: false))
    }

    func testOfflineHoldsAllPiWrites() throws {
        let pause = HouseholdAction.pauseAdBlocking(try XCTUnwrap(PauseLength(seconds: 30)))
        let held: [HouseholdAction] = [
            pause, .resumeAdBlocking, .blockDomain(named: "ads.example.test"), .allowDomain(named: "ads.example.test"),
            .updateBlockLists,
        ]
        let gateway = try gateway()
        let mailbox = try mailbox()
        for action in held {
            XCTAssertTrue(ConnectionMode.home.allows(action))
            XCTAssertTrue(ConnectionMode.awayLive(gateway).allows(action))
            XCTAssertFalse(ConnectionMode.offline.allows(action))
            XCTAssertFalse(ConnectionMode.awayMailbox(mailbox).allows(action))
        }
        for action in [HouseholdAction.refresh, .signOutOfAdBlocker] {
            XCTAssertTrue(ConnectionMode.offline.allows(action))
        }
        XCTAssertTrue(ConnectionMode.awayMailbox(mailbox).allows(.refresh))
        XCTAssertFalse(ConnectionMode.awayMailbox(mailbox).allows(.updateBlockLists))
    }

    func testManagementWritesRequireLiveAccessAndFaceID() throws {
        let live = ConnectionMode.awayLive(try gateway())
        let box = ConnectionMode.awayMailbox(try mailbox())
        let address = "https://fixture.test/list.txt"
        let writes: [HomeWrite] = [
            .removeRule(named: "ads.example.test", denied: true, exact: true),
            .setRule(named: "ads.*", denied: false, exact: false, enabled: false),
            .addBlockList(address: address), .removeBlockList(address: address),
            .setBlockList(address: address, enabled: true),
            .addAllowList(address: address), .removeAllowList(address: address),
            .setAllowList(address: address, enabled: false),
            .addGroup(named: "Guests"), .removeGroup(named: "Guests"), .setGroup(named: "Guests", enabled: true),
            .addClient(named: "192.0.2.1", comment: "Desk"), .removeClient(named: "192.0.2.1"),
            .setClientComment(named: "192.0.2.1", comment: "Printer"),
            .addHost(address: "192.0.2.1", hostname: "desk.test"), .removeHost(record: "192.0.2.1 desk.test"),
            .addCNAME(alias: "alias.test", target: "desk.test"), .removeCNAME(record: "alias.test,desk.test"),
        ]
        for write in writes {
            let action = HouseholdAction.homeWrite(write)
            XCTAssertTrue(ConnectionMode.home.allows(action))
            XCTAssertEqual(ActionPolicy.confirmStep(action, mode: live, faceID: .notAsked), .wait)
            XCTAssertEqual(ActionPolicy.confirmStep(action, mode: live, faceID: .passed), .allow)
            XCTAssertEqual(ActionPolicy.confirmStep(action, mode: box, faceID: .passed), .refuse)
            XCTAssertEqual(ActionPolicy.confirmStep(action, mode: .offline, faceID: .passed), .refuse)
        }
    }

    func testFaceIDStaysOnPauseAndGravity() throws {
        let pause = HouseholdAction.pauseAdBlocking(try XCTUnwrap(PauseLength(seconds: 30)))
        XCTAssertTrue(ActionPolicy.confirmation(for: pause).requiresFaceID)
        XCTAssertTrue(ActionPolicy.confirmation(for: .resumeAdBlocking).requiresFaceID)
        XCTAssertTrue(ActionPolicy.confirmation(for: .updateBlockLists).requiresFaceID)
    }
}

private final class Flag: @unchecked Sendable {
    private let lock = NSLock()
    private var value = false

    var raised: Bool {
        lock.lock()
        defer { lock.unlock() }
        return value
    }

    func raise() {
        lock.lock()
        value = true
        lock.unlock()
    }
}
