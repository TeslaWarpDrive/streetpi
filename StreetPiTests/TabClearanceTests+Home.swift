import StreetPiCore
import UIKit
import XCTest
@testable import StreetPi

extension TabClearanceTests {
    func testLargestHomeNamesKeepNaturalLettering() throws {
        let names: [(HistoryKind, String, MachineReading)] = [
            (.temperature, "Temperature", MachineReading(temperatureCelsius: 45)),
            (.processor, "Processor", MachineReading(cpuUsedFraction: 0.25)),
            (.memory, "Memory", MachineReading(memoryUsedFraction: 0.5)),
            (.disk, "Disk", MachineReading(diskUsedFraction: 0.4)),
        ]
        for (kind, full, reading) in names {
            // A single available reading selects this meter for both the row and the detail heading.
            var snapshot = HouseholdSnapshot.healthyFixture
            snapshot.machine = reading
            for device in [SnapshotDevice.smallPhone, .padLandscape] {
                let window = host(page: .home, scale: .largest, config: device.config, snapshot: snapshot)
                defer { window.isHidden = true }
                let row = try XCTUnwrap(layoutFrames["home-meter-\(kind.rawValue)"])
                let check = try XCTUnwrap(layoutFrames["home-check-\(kind.rawValue)"])
                try assertName("home-title", in: window, full: "BetteriHome", style: .largeTitle, width: row.width)
                try assertName(
                    "home-name-\(kind.rawValue)", in: window, full: full, style: .headline,
                    width: row.width - 20 - check.width - 5
                )
                try assertName(
                    "home-detail-title", in: window, full: full, style: .title2,
                    width: row.width - 2 * AfterglowShape.panelPadding
                )
            }
        }
    }

    private func assertName(
        _ identifier: String, in window: UIWindow, full: String, style: UIFont.TextStyle, width: CGFloat
    ) throws {
        let label = try XCTUnwrap(label(identifier, in: window), identifier)
        XCTAssertEqual(label.attributedText?.string, full)
        XCTAssertEqual(label.numberOfLines, 0)
        XCTAssertEqual(label.lineBreakMode, .byCharWrapping)
        XCTAssertFalse(label.adjustsFontSizeToFitWidth)
        let attributes = try XCTUnwrap(label.attributedText?.attributes(at: 0, effectiveRange: nil))
        let paragraph = try XCTUnwrap(attributes[.paragraphStyle] as? NSParagraphStyle)
        XCTAssertEqual(paragraph.lineBreakMode, .byCharWrapping)
        XCTAssertFalse(paragraph.usesDefaultHyphenation)
        XCTAssertEqual(paragraph.hyphenationFactor, 0)

        let traits = UITraitCollection(preferredContentSizeCategory: SnapshotScale.largest.category)
        let base = UIFont.preferredFont(forTextStyle: style, compatibleWith: traits)
        let font = UIFont.systemFont(ofSize: base.pointSize, weight: style == .headline ? .semibold : .bold)
        XCTAssertEqual(attributes[.font] as? UIFont, font)
        let natural = (full as NSString).size(withAttributes: [.font: font]).width
        XCTAssertEqual(label.bounds.width, min(width, ceil(natural)), accuracy: 1, identifier)
        if natural <= width {
            XCTAssertEqual(label.bounds.height, font.lineHeight, accuracy: 2, identifier)
        } else {
            XCTAssertGreaterThanOrEqual(label.bounds.height + 1, 2 * font.lineHeight, identifier)
        }
        try assertDrawsCharacters(label, text: full, context: "\(full) at \(width) pt")
    }

    func testSmallPhoneTitleAndSelectedMeter() throws {
        for scale in SnapshotScale.allCases {
            let window = host(page: .home, scale: scale, config: SnapshotDevice.smallPhone.config)
            defer { window.isHidden = true }
            let title = try XCTUnwrap(layoutFrames["home-title"])
            let more = try XCTUnwrap(layoutFrames["home-more"])
            if scale == .largest {
                XCTAssertGreaterThan(more.minY, title.maxY)
            } else {
                XCTAssertGreaterThan(more.minX, title.maxX)
            }
            XCTAssertLessThanOrEqual(title.maxX, window.bounds.maxX)

            let row = try XCTUnwrap(layoutFrames["home-meter-temperature"])
            let name = try XCTUnwrap(layoutFrames["home-name-temperature"])
            let check = try XCTUnwrap(layoutFrames["home-check-temperature"])
            XCTAssertEqual(check.minX - name.maxX, 5, accuracy: 1)
            XCTAssertEqual(check.midY, name.midY, accuracy: 1)
            XCTAssertGreaterThanOrEqual(name.minX, row.minX)
            XCTAssertLessThanOrEqual(check.maxX, row.maxX)
            XCTAssertGreaterThanOrEqual(row.minX, -0.5)
            XCTAssertLessThanOrEqual(row.maxX, window.bounds.maxX + 0.5)
            XCTAssertEqual(layoutFrames.keys.filter { $0.hasPrefix("home-check-") }, ["home-check-temperature"])
            if scale == .default {
                let bar = try XCTUnwrap(tabBarFrame(in: window))
                XCTAssertLessThanOrEqual(max(name.maxY, check.maxY), bar.minY + 0.5)
            }
        }
    }

    func testLargestHomeMeterLabelsClearTheirPlots() throws {
        for device in SnapshotDevice.allCases {
            let window = host(page: .home, scale: .largest, config: device.config)
            defer { window.isHidden = true }

            for kind in HomeMeter.order {
                let name = try XCTUnwrap(layoutFrames["home-name-\(kind.rawValue)"])
                let reading = try XCTUnwrap(layoutFrames["home-reading-\(kind.rawValue)"])
                let trend = try XCTUnwrap(layoutFrames["home-trend-\(kind.rawValue)"])
                XCTAssertLessThan(name.maxY, reading.minY, "\(device) \(kind) name overlaps the reading")
                XCTAssertLessThan(reading.maxY, trend.minY, "\(device) \(kind) reading overlaps the sparkline")
            }

            let stats = try XCTUnwrap(layoutFrames["home-day-stats"])
            let plot = try XCTUnwrap(layoutFrames["home-day-chart"])
            let times = try XCTUnwrap(layoutFrames["home-day-times"])
            let actions = try XCTUnwrap(layoutFrames["home-meter-actions"])
            XCTAssertLessThan(stats.maxY, plot.minY, "\(device) statistics overlap the plot")
            XCTAssertLessThan(plot.maxY, times.minY, "\(device) time labels overlap the plot")
            XCTAssertLessThan(times.maxY, actions.minY, "\(device) time labels overlap the buttons")
        }
    }
}
