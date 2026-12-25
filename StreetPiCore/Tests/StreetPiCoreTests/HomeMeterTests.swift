import XCTest
@testable import StreetPiCore

final class HomeMeterTests: XCTestCase {
    func testFirstAvailableReadingIncludesZeroAndDefaultsWithoutReadings() {
        var reading = MachineReading(diskUsedFraction: 0.66)
        XCTAssertEqual(HomeMeter.defaultSelection(for: nil), .temperature)
        XCTAssertEqual(HomeMeter.defaultSelection(for: reading), .disk)
        reading.memoryUsedFraction = 0.32
        XCTAssertEqual(HomeMeter.defaultSelection(for: reading), .memory)
        reading.cpuUsedFraction = 0
        XCTAssertEqual(HomeMeter.defaultSelection(for: reading), .processor)
        reading.temperatureCelsius = 47
        XCTAssertEqual(HomeMeter.defaultSelection(for: reading), .temperature)
        let meters = HomeMeter.order.map { HomeMeter($0, reading: reading, series: []) }
        XCTAssertEqual(meters.map(\.figure), ["47°C", "0%", "32%", "66%"])
        XCTAssertTrue(meters.allSatisfy { $0.statistics == nil })
    }

    func testCurrentReadingDoesNotFallBackToHistory() throws {
        let desk = MachineDesk.houseFixture
        for kind in HomeMeter.order {
            let meter = HomeMeter(kind, reading: nil, series: desk.series)
            XCTAssertEqual(meter.figure, "Unavailable")
            let series = try XCTUnwrap(desk.series.first { $0.title == kind.title })
            XCTAssertEqual(meter.points, series.points)
        }
    }

    func testSparseSeriesKeepsHourPositionsAndDiscardsMissingSamples() throws {
        let history = MetricSeries(id: "temperature", title: "Temperature", caption: "", points: [
            MetricPoint(hour: 18, value: 48),
            MetricPoint(hour: 2, value: 51),
            MetricPoint(hour: 4, value: .nan),
            MetricPoint(hour: 5, value: 0, sampleCount: 0),
            MetricPoint(hour: 24, value: 70),
        ])
        let meter = HomeMeter(.temperature, reading: MachineReading(temperatureCelsius: 46), series: [history])
        XCTAssertEqual(meter.points.map(\.hour), [2, 18])
        let stats = try XCTUnwrap(meter.statistics)
        XCTAssertEqual(stats.peak.hour, 2)
        XCTAssertEqual(stats.low, 48)
        XCTAssertEqual(stats.average, 49.5)
        XCTAssertEqual(meter.figure, "46°C")
    }

    func testLiveProcessorUsesOnlyObservedHoursIncludingRealZeros() throws {
        let end = Date.streetFixtureNow
        let last = Int(end.timeIntervalSince1970) - 60
        let body = """
        {"labels":["time","user"],"data":[[\(last - 7200),0],[\(last),38]]}
        """
        let series = try NetdataHistory.series(
            from: NetdataReply(status: 200, body: Data(body.utf8)), kind: .processor, ending: end
        )
        let meter = HomeMeter(.processor, reading: nil, series: [series])
        XCTAssertEqual(meter.points.map(\.hour), [21, 23])
        let stats = try XCTUnwrap(meter.statistics)
        XCTAssertEqual(stats.average, 0.19, accuracy: 0.001)
        XCTAssertEqual(stats.low, 0)
        XCTAssertEqual(stats.peak, meter.points.last)
        XCTAssertEqual(meter.formatted(stats.peak.value), "38%")
        XCTAssertNil(HomeMeter(.disk, reading: nil, series: [series]).statistics)
    }
}
