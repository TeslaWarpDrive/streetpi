import StreetPiCore
import SwiftUI
import UIKit
import XCTest
@testable import StreetPi

@MainActor
final class HomeNavigationTests: XCTestCase {
    func testEveryHomePushPopsBackToHouseWithoutSwitchingTabs() throws {
        var destinations = HouseGroup.allCases.map { HomeDestination.room($0) }
        destinations += MachinePage.allCases.map { .machine($0) }
        destinations += [.devices, .settings, .services]
        destinations += PiService.allCases.map { .service($0) }
        for destination in destinations {
            var selections: [AppSection] = []
            let shell = AppShell(
                section: .home, screen: .ready(.healthyFixture), now: .streetFixtureNow,
                onSection: { selections.append($0) },
                statusBoard: StatusPageFixture.previewBoard(), initialHomePath: [destination]
            )
            .preferredColorScheme(.dark)
            .environment(\.horizontalSizeClass, .compact)
            let host = UIHostingController(rootView: shell)
            let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
            window.rootViewController = host
            window.makeKeyAndVisible()
            defer { window.isHidden = true; window.rootViewController = nil }
            settle(window)
            let navigation = try XCTUnwrap(navigationController(in: host), "\(destination)")
            XCTAssertEqual(navigation.viewControllers.count, 2, "\(destination) must push a detail")
            XCTAssertFalse(navigation.navigationBar.isHidden, "\(destination) needs a back button")
            XCTAssertNotNil(navigation.popViewController(animated: false))
            settle(window)
            XCTAssertEqual(navigation.viewControllers.count, 1, "\(destination) must return to Home")
            XCTAssertTrue(selections.isEmpty, "\(destination) changed tabs")
        }
    }

    func testRoomContentStaysInsideSmallPhoneAtLargestType() throws {
        for group in [HouseGroup.internet, .backups, .monitors] {
            var frames: [String: CGRect] = [:]
            let shell = AppShell(
                section: .home, screen: .ready(.healthyFixture), now: .streetFixtureNow,
                onSection: { _ in }, statusBoard: StatusPageFixture.previewBoard(), initialRoom: group
            )
            .environment(\.horizontalSizeClass, .compact)
            .environment(\.dynamicTypeSize, .accessibility5)
            .coordinateSpace(name: ClearanceSpace.name)
            .environment(\.streetPiLayoutReport, { name, frame in frames[name] = frame })
            let host = UIHostingController(rootView: shell)
            let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 568))
            window.rootViewController = host
            window.makeKeyAndVisible()
            defer { window.isHidden = true; window.rootViewController = nil }
            settle(window)
            for name in ["room-header", "room-status-list"] {
                let frame = try XCTUnwrap(frames[name], "\(group): missing \(name)")
                XCTAssertGreaterThanOrEqual(frame.minX, 0, "\(group): \(name) spills left")
                XCTAssertLessThanOrEqual(frame.maxX, window.bounds.width, "\(group): \(name) spills right")
            }
        }
    }

    func testMonitoringHeaderGrowsOnTheSmallPhoneAtLargestType() {
        let kicker = KickerLabel(text: PiService.Section.monitoring.rawValue)
            .environment(\.dynamicTypeSize, .accessibility5)
        let host = UIHostingController(rootView: kicker)
        let wide = host.sizeThatFits(in: CGSize(width: 720, height: 568))
        let narrow = host.sizeThatFits(in: CGSize(width: 320 - 2 * Rhythm.page, height: 568))
        XCTAssertGreaterThan(wide.height, 0)
        XCTAssertGreaterThan(narrow.height, wide.height * 1.5)
        XCTAssertLessThanOrEqual(narrow.width, 320 - 2 * Rhythm.page)
    }

    func testMediaFlowWrapsAtTitleSizeOnTheSmallPhoneAtLargestType() throws {
        let service = PiService.proxy
        var titleFrame: CGRect?
        let shell = AppShell(
            section: .home, screen: .ready(.healthyFixture), now: .streetFixtureNow,
            onSection: { _ in }, statusBoard: StatusPageFixture.previewBoard(), initialHomePath: [.service(service)]
        )
        .environment(\.horizontalSizeClass, .compact)
        .environment(\.dynamicTypeSize, .accessibility5)
        .coordinateSpace(name: ClearanceSpace.name)
        .environment(\.streetPiLayoutReport, { name, frame in
            if name == "service-detail-title" { titleFrame = frame }
        })
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 568))
        window.rootViewController = UIHostingController(rootView: shell)
        window.makeKeyAndVisible()
        defer { window.isHidden = true; window.rootViewController = nil }
        settle(window)
        let actual = try XCTUnwrap(titleFrame)
        let expected = VStack(alignment: .leading, spacing: Rhythm.tight) {
            Image(systemName: service.symbol)
            Text("MediaFlow\nProxy").fixedSize(horizontal: false, vertical: true)
        }
        .font(.system(.title, design: .rounded).bold())
        .environment(\.dynamicTypeSize, .accessibility5)
        let page = window.bounds.insetBy(dx: Rhythm.page, dy: 0)
        let reference = UIHostingController(rootView: expected)
        let wrapped = reference.sizeThatFits(in: page.size)
        XCTAssertGreaterThanOrEqual(actual.minX, page.minX - 1)
        XCTAssertLessThanOrEqual(actual.maxX, page.maxX + 1)
        XCTAssertEqual(actual.height, wrapped.height, accuracy: 1)

        let label = ServiceLabel(title: service.rawValue, symbol: service.symbol)
            .font(.system(.title, design: .rounded).bold())
            .environment(\.dynamicTypeSize, .accessibility5)
        let wholeWords = reference.sizeThatFits(in: window.bounds.size)
        let wider = UIHostingController(rootView: label).sizeThatFits(in: window.bounds.size)
        XCTAssertEqual(wider.width, wholeWords.width, accuracy: 1)
        XCTAssertEqual(wider.height, wholeWords.height, accuracy: 1)
        XCTAssertGreaterThan(actual.height, wholeWords.height)
    }

    func testNestedPiPageReturnsToPiBeforeHome() throws {
        let shell = AppShell(
            section: .home, screen: .ready(.healthyFixture), now: .streetFixtureNow,
            onSection: { _ in }, initialHomePath: [.room(.piHealth), .machine(.chart)]
        )
        .environment(\.horizontalSizeClass, .compact)
        let host = UIHostingController(rootView: shell)
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
        window.rootViewController = host
        window.makeKeyAndVisible()
        defer { window.isHidden = true; window.rootViewController = nil }
        settle(window)
        let navigation = try XCTUnwrap(navigationController(in: host))
        XCTAssertEqual(navigation.viewControllers.count, 3)
        XCTAssertNotNil(navigation.popViewController(animated: false))
        settle(window)
        XCTAssertEqual(navigation.viewControllers.count, 2)
        XCTAssertEqual(navigation.navigationBar.topItem?.title, "The Pi")
        XCTAssertNotNil(navigation.popViewController(animated: false))
        settle(window)
        XCTAssertEqual(navigation.viewControllers.count, 1)
    }

    private func settle(_ window: UIWindow) {
        window.layoutIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.25))
        window.layoutIfNeeded()
    }

    private func navigationController(in controller: UIViewController) -> UINavigationController? {
        if let navigation = controller as? UINavigationController { return navigation }
        for child in controller.children {
            if let found = navigationController(in: child) { return found }
        }
        return nil
    }
}
