import XCTest
@testable import StreetPiCore

final class DomainRuleOfferTests: XCTestCase {
    func testANewNameCanBeBlockedOrAllowed() throws {
        let offer = try XCTUnwrap(DomainRuleOffer.decide(named: "updates.example.test", rules: []))
        XCTAssertTrue(offer.canBlock)
        XCTAssertTrue(offer.canAllow)
        XCTAssertNil(offer.note)
        XCTAssertTrue(offer.offersBlock(for: .allowed))
        XCTAssertTrue(offer.offersAllow(for: .blocked))
        XCTAssertFalse(offer.offersBlock(for: .blocked))
        XCTAssertFalse(offer.offersAllow(for: .allowed))
        XCTAssertFalse(offer.offersAllow(for: .unknown))
        XCTAssertFalse(offer.offersBlock(for: .unknown))
    }

    func testABlockedNameCanBeAllowedAndCannotBeBlockedAgain() throws {
        let rules = [NamedRow(id: "ads", name: "ads.example.test", detail: "Blocked")]
        let offer = try XCTUnwrap(DomainRuleOffer.decide(named: "Ads.Example.Test", rules: rules))
        XCTAssertEqual(offer.name, "ads.example.test")
        XCTAssertFalse(offer.canBlock)
        XCTAssertTrue(offer.canAllow)
        XCTAssertTrue(offer.note?.contains("takes priority") ?? false)
        XCTAssertTrue(offer.note?.contains("cannot remove") ?? false)
        XCTAssertTrue(offer.offersAllow(for: .blocked))
        XCTAssertFalse(offer.offersBlock(for: .allowed))
    }

    func testAnAllowedNameHidesBlockBecauseAllowStillWins() throws {
        let rules = [NamedRow(id: "news", name: "news.example.test", detail: "Allowed")]
        let offer = try XCTUnwrap(DomainRuleOffer.decide(named: "news.example.test", rules: rules))
        XCTAssertFalse(offer.canBlock)
        XCTAssertFalse(offer.canAllow)
        XCTAssertTrue(offer.note?.contains("cannot remove or turn off") ?? false)
        XCTAssertFalse(offer.offersBlock(for: .allowed))
        XCTAssertFalse(offer.offersAllow(for: .blocked))
    }

    func testAnOffRuleCannotBeTurnedBackOn() throws {
        let denyOff = [NamedRow(id: "ads", name: "ads.example.test", detail: "Blocked, off")]
        let blocked = try XCTUnwrap(DomainRuleOffer.decide(named: "ads.example.test", rules: denyOff))
        XCTAssertFalse(blocked.canBlock)
        XCTAssertTrue(blocked.canAllow)
        XCTAssertTrue(blocked.note?.contains("cannot turn it back on") ?? false)

        let allowOff = [NamedRow(id: "news", name: "news.example.test", detail: "Allowed, off")]
        let allowed = try XCTUnwrap(DomainRuleOffer.decide(named: "news.example.test", rules: allowOff))
        XCTAssertTrue(allowed.canBlock)
        XCTAssertFalse(allowed.canAllow)
        XCTAssertTrue(allowed.note?.contains("cannot turn it back on") ?? false)
    }

    func testHouseFixtureQueryLogOffers() throws {
        let desk = DNSDesk.houseFixture
        let ads = try XCTUnwrap(DomainRuleOffer.decide(named: "ads.example.test", rules: desk.domains))
        let news = try XCTUnwrap(DomainRuleOffer.decide(named: "news.example.test", rules: desk.domains))
        let updates = try XCTUnwrap(DomainRuleOffer.decide(named: "updates.example.test", rules: desk.domains))
        let tracker = try XCTUnwrap(DomainRuleOffer.decide(named: "tracker.example.test", rules: desk.domains))

        XCTAssertTrue(ads.offersAllow(for: .blocked))
        XCTAssertFalse(ads.offersBlock(for: .allowed))
        XCTAssertFalse(news.offersBlock(for: .allowed))
        XCTAssertTrue(updates.offersBlock(for: .allowed))
        XCTAssertTrue(tracker.offersAllow(for: .blocked))
        XCTAssertNil(DomainRuleOffer.decide(named: "not a domain", rules: desk.domains))
    }

    func testMissingControlCopyStaysOnTheDiagnosticPage() {
        for service in PiService.allCases {
            let line = service.missingControl
            XCTAssertFalse(line.isEmpty, service.rawValue)
            XCTAssertFalse(line.localizedCaseInsensitiveContains("ssh"), service.rawValue)
            XCTAssertFalse(line.localizedCaseInsensitiveContains("port forward"), service.rawValue)
            XCTAssertFalse(line.localizedCaseInsensitiveContains("workaround"), service.rawValue)
        }
        XCTAssertTrue(PiService.kuma.missingControl.contains("cannot pause"))
        XCTAssertTrue(PiService.backup.missingControl.contains("cannot start"))
        XCTAssertTrue(PiService.piHole.missingControl.contains("cannot remove"))
        XCTAssertTrue(PiService.assistant.missingControl.contains("HTTP"))
    }
}
