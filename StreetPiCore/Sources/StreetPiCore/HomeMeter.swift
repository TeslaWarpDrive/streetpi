import Foundation

/// A current reading and its independent last-day history. A chart never supplies a missing reading.
public struct HomeMeter: Identifiable, Sendable, Equatable {
    public static let order: [HistoryKind] = [.temperature, .processor, .memory, .disk]

    public let id: HistoryKind
    public let reading: Double?
    public let points: [MetricPoint]

    public init(_ kind: HistoryKind, reading: MachineReading?, series: [MetricSeries]) {
        id = kind
        let value = Self.value(kind, in: reading)
        self.reading = value?.isFinite == true ? value : nil

        // Netdata calls this series "processor". The mailbox and fixture call it "cpu".
        let item = series.first { $0.id == kind.rawValue || (kind == .processor && $0.id == "cpu") }
        points = (item?.points ?? [])
            .filter { (0..<24).contains($0.hour) && $0.sampleCount != 0 && $0.value.isFinite }
            .sorted { $0.hour < $1.hour }
    }

    public static func defaultSelection(for reading: MachineReading?) -> HistoryKind {
        order.first { value($0, in: reading)?.isFinite == true } ?? .temperature
    }

    private static func value(_ kind: HistoryKind, in reading: MachineReading?) -> Double? {
        switch kind {
        case .temperature: reading?.temperatureCelsius
        case .processor: reading?.cpuUsedFraction
        case .memory: reading?.memoryUsedFraction
        case .disk: reading?.diskUsedFraction
        }
    }

    public var figure: String {
        reading.map(formatted) ?? "Unavailable"
    }

    public func formatted(_ value: Double) -> String {
        id == .temperature ? ReadingText.celsius(value) + "C" : ReadingText.percent(value)
    }

    public var statistics: (average: Double, low: Double, peak: MetricPoint)? {
        guard let low = points.map(\.value).min(),
              let peak = points.max(by: { $0.value < $1.value }) else { return nil }
        let average = points.reduce(0) { $0 + $1.value } / Double(points.count)
        return (average, low, peak)
    }
}
