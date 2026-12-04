import ChartKitCore
import Foundation
import Testing

private enum TestKey: Hashable, Sendable {
    case first
    case second
}

private let origin = Date(timeIntervalSince1970: 0)
private let options = AxisOptions(labelFractionDigits: 0)

private struct SplitMix64: RandomNumberGenerator {
    var state: UInt64

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var result = state
        result = (result ^ (result >> 30)) &* 0xBF58_476D_1CE4_E5B9
        result = (result ^ (result >> 27)) &* 0x94D0_49BB_1331_11EB
        return result ^ (result >> 31)
    }
}

private func isClose(_ lhs: Double, _ rhs: Double, tolerance: Double = 1e-9) -> Bool {
    abs(lhs - rhs) <= tolerance * Swift.max(1, abs(rhs))
}

private func hour(_ value: Double) -> Date {
    origin.addingTimeInterval(value * 3600)
}

private func calendar(_ identifier: String) throws -> Calendar {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = try #require(TimeZone(identifier: identifier))
    return calendar
}

private func date(_ iso: String) throws -> Date {
    try #require(ISO8601DateFormatter().date(from: iso))
}

private func line(_ key: TestKey, _ values: [Double?]) -> LineSeries<TestKey> {
    let points = values.enumerated().map { ChartPoint(date: hour(Double($0.offset)), value: $0.element) }
    return LineSeries(key: key, side: .leading, segments: [ChartSegment(elements: points)])
}

private func index(lines: [LineSeries<TestKey>]) throws -> ChartDataIndex<TestKey> {
    ChartDataIndex(
        content: .lines(lines, decorations: LineDecorations()),
        calendar: try calendar("UTC"),
        leading: options,
        trailing: options
    )
}

private func index(bands: [ChartBand], calendar: Calendar) -> ChartDataIndex<TestKey> {
    let series = BandSeries(key: TestKey.first, side: .leading, segments: [ChartSegment(elements: bands)])
    return ChartDataIndex(content: .bands([series]), calendar: calendar, leading: options, trailing: options)
}

private func window(_ start: Double, _ end: Double) -> DateInterval {
    DateInterval(start: hour(start), end: hour(end))
}

private func window(_ start: String, _ end: String) throws -> DateInterval {
    DateInterval(start: try date(start), end: try date(end))
}

private func expectMean(_ actual: Double?, _ expected: Double?) {
    switch (actual, expected) {
    case (nil, nil): break
    case (let actual?, let expected?): #expect(isClose(actual, expected))
    default: Issue.record("mean \(String(describing: actual)) differs from \(String(describing: expected))")
    }
}

@Suite("Window mean")
struct MeanTests {
    @Test func windowEdgesAreIncluded() throws {
        let index = try index(lines: [line(.first, [1, 2, 3, 4])])
        expectMean(index.mean(in: window(0, 3), key: .first), 2.5)
        expectMean(index.mean(in: window(1, 2), key: .first), 2.5)
    }

    @Test func onlyPointsInside() throws {
        let index = try index(lines: [line(.first, [1, 2, 3, 4])])
        expectMean(index.mean(in: window(0.5, 1.5), key: .first), 2)
    }

    @Test func windowWithoutPoints() throws {
        let index = try index(lines: [line(.first, [1, 2, 3, 4])])
        expectMean(index.mean(in: window(5, 6), key: .first), nil)
        expectMean(index.mean(in: window(1.2, 1.8), key: .first), nil)
    }

    @Test func nilAndNonFiniteSkipped() throws {
        let index = try index(lines: [line(.first, [1, nil, 3, .nan, 5])])
        expectMean(index.mean(in: window(0, 4), key: .first), 3)
    }

    @Test func unknownKey() throws {
        let index = try index(lines: [line(.first, [1, nil, 3, .nan, 5])])
        expectMean(index.mean(in: window(0, 4), key: .second), nil)
    }

    private func twoMoscowDays() throws -> ChartDataIndex<TestKey> {
        index(
            bands: [
                ChartBand(date: try date("2026-12-01T21:00:00Z"), min: 0, avg: 10, max: 20, count: 24),
                ChartBand(date: try date("2026-12-02T21:00:00Z"), min: 0, avg: 20, max: 30, count: 12),
            ],
            calendar: try calendar("Europe/Moscow")
        )
    }

    @Test func bandsWeightedByCount() throws {
        let interval = try window("2026-12-02T09:00:00Z", "2026-12-03T09:00:00Z")
        expectMean(try twoMoscowDays().mean(in: interval, key: .first), 480.0 / 36)
    }

    @Test func windowEndingAtMidnight() throws {
        let interval = try window("2026-12-01T21:00:00Z", "2026-12-02T21:00:00Z")
        expectMean(try twoMoscowDays().mean(in: interval, key: .first), 10)
    }

    @Test func windowInsideADay() throws {
        let interval = try window("2026-12-03T07:00:00Z", "2026-12-03T09:00:00Z")
        expectMean(try twoMoscowDays().mean(in: interval, key: .first), 20)
    }

    @Test func nonPositiveCountAndNonFiniteAverageSkipped() throws {
        let index = index(
            bands: [
                ChartBand(date: try date("2026-12-01T21:00:00Z"), min: 0, avg: 10, max: 20, count: 24),
                ChartBand(date: try date("2026-12-02T21:00:00Z"), min: 0, avg: 99, max: 100, count: 0),
                ChartBand(date: try date("2026-12-03T21:00:00Z"), min: 0, avg: .nan, max: 1, count: 24),
            ],
            calendar: try calendar("Europe/Moscow")
        )
        let interval = try window("2026-12-01T21:00:00Z", "2026-12-04T21:00:00Z")
        expectMean(index.mean(in: interval, key: .first), 10)
    }

    @Test func allWeightsZero() throws {
        let index = index(
            bands: [ChartBand(date: try date("2026-12-01T21:00:00Z"), min: 0, avg: 5, max: 9, count: 0)],
            calendar: try calendar("Europe/Moscow")
        )
        let interval = try window("2026-12-01T21:00:00Z", "2026-12-02T21:00:00Z")
        expectMean(index.mean(in: interval, key: .first), nil)
    }

    @Test func matchesDirectMeanOnRandomLineWindows() throws {
        var generator = SplitMix64(state: 7)
        let values: [Double?] = (0..<500).map { _ in
            Double.random(in: 0..<1, using: &generator) < 0.1 ? nil : Double.random(in: -40...40, using: &generator)
        }
        let index = try index(lines: [line(.first, values)])
        for _ in 0..<300 {
            let first = Double.random(in: -10...510, using: &generator)
            let second = Double.random(in: -10...510, using: &generator)
            let (start, end) = (Swift.min(first, second), Swift.max(first, second))
            let inside = values.enumerated().compactMap { offset, value -> Double? in
                let time = Double(offset)
                return time >= start && time <= end ? value : nil
            }
            let direct = inside.isEmpty ? nil : inside.reduce(0, +) / Double(inside.count)
            expectMean(index.mean(in: window(start, end), key: .first), direct)
        }
    }

    @Test func matchesDirectMeanOnRandomBandWindows() throws {
        var generator = SplitMix64(state: 11)
        let moscow = try calendar("Europe/Moscow")
        let first = try #require(moscow.date(from: DateComponents(year: 2026, month: 1, day: 1)))
        let bands: [ChartBand] = try (0..<400).map { offset in
            let day = try #require(moscow.date(byAdding: .day, value: offset, to: first))
            return ChartBand(
                date: day,
                min: -45,
                avg: Double.random(in: -40...40, using: &generator),
                max: 45,
                count: Int.random(in: 0...24, using: &generator)
            )
        }
        let days = try bands.map { try #require(moscow.dateInterval(of: .day, for: $0.date)) }
        let index = index(bands: bands, calendar: moscow)
        let lower = first.addingTimeInterval(-10 * 86_400)
        let span = 420.0 * 86_400
        for _ in 0..<300 {
            let one = lower.addingTimeInterval(Double.random(in: 0...span, using: &generator))
            let two = lower.addingTimeInterval(Double.random(in: 0...span, using: &generator))
            let interval = DateInterval(start: Swift.min(one, two), end: Swift.max(one, two))
            var sum = 0.0
            var weight = 0
            for (band, day) in zip(bands, days) where day.end > interval.start && day.start < interval.end {
                sum += band.avg * Double(band.count)
                weight += band.count
            }
            expectMean(index.mean(in: interval, key: .first), weight > 0 ? sum / Double(weight) : nil)
        }
    }
}
