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
        let rules = [
            DNSDomainRule(id: "ads", name: "ads.example.test", denied: true, exact: true, enabled: true)
        ]
        let offer = try XCTUnwrap(DomainRuleOffer.decide(named: "Ads.Example.Test", rules: rules))
        XCTAssertEqual(offer.name, "ads.example.test")
        XCTAssertFalse(offer.canBlock)
        XCTAssertTrue(offer.canAllow)
        XCTAssertTrue(offer.note?.contains("takes priority") ?? false)
        XCTAssertTrue(offer.note?.contains("blocked") ?? false)
        XCTAssertTrue(offer.offersAllow(for: .blocked))
        XCTAssertFalse(offer.offersBlock(for: .allowed))
    }

    func testAnAllowedNameHidesBlockBecauseAllowStillWins() throws {
        let rules = [
            DNSDomainRule(id: "news", name: "news.example.test", denied: false, exact: true, enabled: true)
        ]
        let offer = try XCTUnwrap(DomainRuleOffer.decide(named: "news.example.test", rules: rules))
        XCTAssertFalse(offer.canBlock)
        XCTAssertFalse(offer.canAllow)
        XCTAssertTrue(offer.note?.contains("already lets") ?? false)
        XCTAssertFalse(offer.offersBlock(for: .allowed))
        XCTAssertFalse(offer.offersAllow(for: .blocked))
    }

    func testRegexRulesLeaveBothExactActionsAvailable() throws {
        for enabled in [false, true] {
            let name = "ads.example.test"
            let rules = [
                DNSDomainRule(id: "deny", name: name, denied: true, exact: false, enabled: enabled),
                DNSDomainRule(id: "allow", name: name, denied: false, exact: false, enabled: enabled)
            ]
            let offer = try XCTUnwrap(DomainRuleOffer.decide(named: name, rules: rules))
            XCTAssertTrue(offer.canBlock)
            XCTAssertTrue(offer.canAllow)
            XCTAssertNil(offer.note)
        }
    }

    func testDisabledExactRuleStillPreventsAddingTheSameRule() throws {
        let denyOff = [
            DNSDomainRule(id: "ads", name: "ads.example.test", denied: true, exact: true, enabled: false)
        ]
        let blocked = try XCTUnwrap(DomainRuleOffer.decide(named: "ads.example.test", rules: denyOff))
        XCTAssertFalse(blocked.canBlock)
        XCTAssertTrue(blocked.canAllow)
        XCTAssertTrue(blocked.note?.contains("is off") ?? false)

        let allowOff = [
            DNSDomainRule(id: "news", name: "news.example.test", denied: false, exact: true, enabled: false)
        ]
        let allowed = try XCTUnwrap(DomainRuleOffer.decide(named: "news.example.test", rules: allowOff))
        XCTAssertTrue(allowed.canBlock)
        XCTAssertFalse(allowed.canAllow)
        XCTAssertTrue(allowed.note?.contains("is off") ?? false)
    }

    func testHouseFixtureQueryLogOffers() throws {
        let desk = DNSDesk.houseFixture
        let ads = try XCTUnwrap(DomainRuleOffer.decide(named: "ads.example.test", rules: desk.domainRules))
        let news = try XCTUnwrap(DomainRuleOffer.decide(named: "news.example.test", rules: desk.domainRules))
        let updates = try XCTUnwrap(DomainRuleOffer.decide(named: "updates.example.test", rules: desk.domainRules))
        let tracker = try XCTUnwrap(DomainRuleOffer.decide(named: "tracker.example.test", rules: desk.domainRules))

        XCTAssertTrue(ads.offersAllow(for: .blocked))
        XCTAssertFalse(ads.offersBlock(for: .allowed))
        XCTAssertFalse(news.offersBlock(for: .allowed))
        XCTAssertTrue(updates.offersBlock(for: .allowed))
        XCTAssertTrue(tracker.offersAllow(for: .blocked))
        XCTAssertNil(DomainRuleOffer.decide(named: "not a domain", rules: desk.domainRules))
    }

    func testMissingControlCopyStaysOnTheDiagnosticPage() {
        for service in PiService.allCases {
            let line = service.missingControl
            XCTAssertFalse(line.isEmpty, service.rawValue)
            XCTAssertFalse(line.localizedCaseInsensitiveContains("ssh"), service.rawValue)
            XCTAssertFalse(line.localizedCaseInsensitiveContains("port forward"), service.rawValue)
            XCTAssertFalse(line.localizedCaseInsensitiveContains("workaround"), service.rawValue)
        }
        XCTAssertTrue(PiService.kuma.missingControl.contains("house control"))
        XCTAssertTrue(PiService.backup.missingControl.contains("house control"))
        XCTAssertTrue(PiService.piHole.missingControl.contains("live gateway"))
        XCTAssertTrue(PiService.assistant.missingControl.contains("HTTP"))
    }
}
