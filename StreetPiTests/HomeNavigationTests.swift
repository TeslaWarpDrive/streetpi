import SnapshotTesting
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

    func testServiceDetailTitlesStayInsidePageAtLargestType() throws {
        for service in [PiService.proxy, .site, .metadata, .streams, .piHole] {
            for width: CGFloat in [320, 428] {
                let context = "\(service.rawValue) at \(width) pt"
                var titleFrame: CGRect?
                let shell = AppShell(
                    section: .home, screen: .ready(.healthyFixture), now: .streetFixtureNow,
                    onSection: { _ in }, statusBoard: StatusPageFixture.previewBoard(),
                    initialHomePath: [.service(service)]
                )
                .environment(\.horizontalSizeClass, .compact)
                .environment(\.dynamicTypeSize, .accessibility5)
                .coordinateSpace(name: ClearanceSpace.name)
                .environment(\.streetPiLayoutReport, { name, frame in
                    if name == "service-detail-title" { titleFrame = frame }
                })
                let window = UIWindow(frame: CGRect(x: 0, y: 0, width: width, height: width == 320 ? 568 : 926))
                window.rootViewController = UIHostingController(rootView: shell)
                window.makeKeyAndVisible()
                defer { window.isHidden = true; window.rootViewController = nil }
                settle(window)

                let actual = try XCTUnwrap(titleFrame, context)
                let page = window.bounds.insetBy(dx: Rhythm.page, dy: 0)
                XCTAssertEqual(actual.minX, page.minX, accuracy: 1, context)
                XCTAssertLessThanOrEqual(actual.maxX, page.maxX + 1, context)
                let label = ServiceLabel(title: service.rawValue, symbol: service.symbol, isDetailTitle: true)
                    .font(.system(.title, design: .rounded).bold())
                    .environment(\.dynamicTypeSize, .accessibility5)
                let expected = UIHostingController(rootView: label).sizeThatFits(in: page.size)
                XCTAssertEqual(actual.width, expected.width, accuracy: 1, context)
                XCTAssertEqual(actual.height, expected.height, accuracy: 1, context)
            }
        }
    }

    func testRoundedServiceTitleBreaksAtLargestTypeOnBothPhones() throws {
        let cases: [(PiService, String)] = [
            (.proxy, "MediaFlow\nProxy"),
            (.site, "thestreetfam.\ncom"),
            (.piHole, "Pi-hole"),
            (.metadata, "AIOMetadata"),
            (.streams, "AIOStreams"),
            (.assistant, "Home\nAssistant"),
            (.address, "DuckDNS\nupdater"),
        ]
        for (service, lines) in cases {
            try checkTitle(service.rawValue, symbol: service.symbol, lines: service.rawValue, width: 720)
            for width: CGFloat in [320, 428] {
                try checkTitle(service.rawValue, symbol: service.symbol, lines: lines, width: width - 2 * Rhythm.page)
            }
        }
        let symbol = PiService.piHole.symbol
        try checkTitle("Check Pi-hole", symbol: symbol, lines: "Check\nPi-hole", width: 320 - 2 * Rhythm.page)
        try checkTitle("Pi-hole", symbol: symbol, lines: "Pi-\nhole", width: 150)
    }

    private func checkTitle(_ title: String, symbol: String, lines: String, width: CGFloat) throws {
        let context = "\(title) in \(width) pt"
        func render(_ content: some View, width: CGFloat? = nil) throws -> UIImage {
            let renderer = ImageRenderer(content: content
                .font(.system(.title, design: .rounded).bold())
                .environment(\.dynamicTypeSize, .accessibility5)
                .environment(\.colorScheme, .dark)
                .frame(width: width, alignment: .leading)
                .padding(.horizontal, Rhythm.page)
            )
            return try XCTUnwrap(renderer.uiImage, context)
        }
        func reference(_ style: Font.TextStyle) -> some View {
            VStack(alignment: .leading, spacing: Rhythm.tight) {
                Image(systemName: symbol)
                Text(lines)
                    .font(.system(style, design: .rounded).bold())
                    .fixedSize()
            }
        }

        // Only the explicit line breaks are allowed. Fail if no style fits those whole lines.
        let styles: [Font.TextStyle] = [
            .title, .title2, .title3, .headline, .callout, .subheadline, .footnote, .caption, .caption2,
        ]
        let style = try XCTUnwrap(try styles.first { style in
            try render(reference(style).fixedSize()).size.width <= width + 2 * Rhythm.page
        }, context)
        let expected = try render(reference(style), width: width)
        let label = ServiceLabel(title: title, symbol: symbol, isDetailTitle: true)
        let actual = try render(label, width: width)
        if let (message, attachments) = Diffing<UIImage>.image.diff(expected, actual) {
            for attachment in attachments { add(attachment) }
            XCTFail("\(context) — \(message)")
        }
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
