import ChartKitCore
import Foundation
import Testing

private enum TestKey: Hashable, Sendable {
    case first
    case second
}

private let origin = Date(timeIntervalSince1970: 0)
private let options = AxisOptions(labelFractionDigits: 0)

private func isClose(_ lhs: Double, _ rhs: Double, tolerance: Double = 1e-9) -> Bool {
    abs(lhs - rhs) <= tolerance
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

private func line(_ key: TestKey, _ values: [Double?], segment start: Double = 0) -> LineSeries<TestKey> {
    let points = values.enumerated().map { ChartPoint(date: hour(start + Double($0.offset)), value: $0.element) }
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

private func band(_ iso: String, avg: Double, count: Int = 24) throws -> ChartBand {
    ChartBand(date: try date(iso), min: avg - 5, avg: avg, max: avg + 5, count: count)
}

private func index(bands: [ChartBand], calendar: Calendar) -> ChartDataIndex<TestKey> {
    let series = BandSeries(key: TestKey.first, side: .leading, segments: [ChartSegment(elements: bands)])
    return ChartDataIndex(content: .bands([series]), calendar: calendar, leading: options, trailing: options)
}

private func bandAverage(_ sample: SeriesSample?) -> Double? {
    guard case .band(let band) = sample else { return nil }
    return band.avg
}

private func lineValue(_ sample: SeriesSample?) -> Double? {
    guard case .value(let value) = sample else { return nil }
    return value
}

@Suite("Sample at date")
struct SampleTests {
    private func firstLine() throws -> ChartDataIndex<TestKey> {
        try index(lines: [line(.first, [10, 20, nil, 40, 50])])
    }

    @Test func beforeFirst() throws {
        #expect(try firstLine().sample(at: hour(-0.5), key: .first) == nil)
    }

    @Test func afterLast() throws {
        #expect(try firstLine().sample(at: hour(4.5), key: .first) == nil)
    }

    @Test func exactHitAtEdges() throws {
        let index = try firstLine()
        #expect(index.sample(at: hour(0), key: .first) == .value(10))
        #expect(index.sample(at: hour(4), key: .first) == .value(50))
    }

    @Test func interpolates() throws {
        let index = try firstLine()
        let expected: [(Double, Double)] = [(0.5, 15), (0.25, 12.5), (3.5, 45)]
        for (offset, value) in expected {
            let result = try #require(lineValue(index.sample(at: hour(offset), key: .first)))
            #expect(isClose(result, value))
        }
    }

    @Test func nilPoint() throws {
        #expect(try firstLine().sample(at: hour(2), key: .first) == nil)
    }

    @Test func nextToNil() throws {
        let index = try firstLine()
        #expect(index.sample(at: hour(1.5), key: .first) == nil)
        #expect(index.sample(at: hour(2.5), key: .first) == nil)
    }

    @Test func rightAfterNil() throws {
        #expect(try firstLine().sample(at: hour(3), key: .first) == .value(40))
    }

    @Test func segmentBoundaryStopsInterpolation() throws {
        let points = { (items: [(Double, Double)]) in
            ChartSegment(elements: items.map { ChartPoint(date: hour($0.0), value: $0.1) })
        }
        let series = LineSeries(
            key: TestKey.first,
            side: .leading,
            segments: [points([(0, 10), (1, 20)]), points([(2, 30), (3, 40)])]
        )
        let index = try index(lines: [series])
        #expect(index.sample(at: hour(1.5), key: .first) == nil)
        #expect(index.sample(at: hour(2), key: .first) == .value(30))
    }

    @Test func unsortedInput() throws {
        let points = [(2.0, 30.0), (0, 10), (1, 20)].map { ChartPoint(date: hour($0.0), value: $0.1) }
        let series = LineSeries(key: TestKey.first, side: .leading, segments: [ChartSegment(elements: points)])
        let index = try index(lines: [series])
        #expect(try isClose(#require(lineValue(index.sample(at: hour(0.5), key: .first))), 15))
        #expect(try isClose(#require(lineValue(index.sample(at: hour(1.5), key: .first))), 25))
    }

    @Test func nonFiniteIsNil() throws {
        let index = try index(lines: [line(.first, [10, .nan, 30])])
        #expect(index.sample(at: hour(1), key: .first) == nil)
        #expect(index.sample(at: hour(0.5), key: .first) == nil)
        #expect(index.sample(at: hour(0), key: .first) == .value(10))
    }

    @Test func emptySeries() throws {
        #expect(try index(lines: [line(.first, [])]).sample(at: hour(0), key: .first) == nil)
    }

    @Test func unknownKey() throws {
        #expect(try firstLine().sample(at: hour(1), key: .second) == nil)
    }

    @Test func repeatedKeyFirstWins() throws {
        let index = try index(lines: [line(.first, [1, 1]), line(.first, [9, 9])])
        #expect(index.sample(at: hour(0.5), key: .first) == .value(1))
    }

    @Test func scalesComeFromAxisScales() throws {
        let secondPoints = [ChartPoint(date: hour(0), value: 100), ChartPoint(date: hour(1), value: 200)]
        let second = LineSeries(
            key: TestKey.second,
            side: .trailing,
            segments: [ChartSegment(elements: secondPoints)]
        )
        let content = ChartContent.lines([line(.first, [0, 10]), second], decorations: LineDecorations())
        let index = ChartDataIndex(content: content, calendar: try calendar("UTC"), leading: options, trailing: options)
        #expect(index.scales == AxisScales(content: content, leading: options, trailing: options))
    }

    // MARK: Bands

    private func moscowDays() throws -> ChartDataIndex<TestKey> {
        index(
            bands: [
                try band("2026-12-01T21:00:00Z", avg: 1),
                try band("2026-12-02T21:00:00Z", avg: 2),
            ],
            calendar: try calendar("Europe/Moscow")
        )
    }

    @Test func wholeDay() throws {
        let index = try moscowDays()
        #expect(bandAverage(index.sample(at: try date("2026-12-01T21:00:00Z"), key: .first)) == 1)
        #expect(bandAverage(index.sample(at: try date("2026-12-02T20:59:59Z"), key: .first)) == 1)
        #expect(bandAverage(index.sample(at: try date("2026-12-02T21:00:00Z"), key: .first)) == 2)
    }

    @Test func timeInsideBandDateDoesNotMatter() throws {
        let noon = try band("2026-12-02T12:00:00Z", avg: 7)
        let index = index(bands: [noon], calendar: try calendar("Europe/Moscow"))
        #expect(index.sample(at: try date("2026-12-01T21:00:00Z"), key: .first) == .band(noon))
    }

    @Test func beforeFirstAndAfterLastBand() throws {
        let index = try moscowDays()
        #expect(index.sample(at: try date("2026-12-01T20:59:59Z"), key: .first) == nil)
        #expect(index.sample(at: try date("2026-12-03T21:00:00Z"), key: .first) == nil)
    }

    @Test func skippedDay() throws {
        let index = index(
            bands: [try band("2026-12-01T21:00:00Z", avg: 2), try band("2026-12-03T21:00:00Z", avg: 4)],
            calendar: try calendar("Europe/Moscow")
        )
        #expect(index.sample(at: try date("2026-12-03T09:00:00Z"), key: .first) == nil)
    }

    @Test func daysFollowTheIndexCalendar() throws {
        let index = index(
            bands: [try band("2026-12-02T15:00:00Z", avg: 3), try band("2026-12-01T15:00:00Z", avg: 2)],
            calendar: try calendar("Asia/Tokyo")
        )
        #expect(bandAverage(index.sample(at: try date("2026-12-02T17:00:00Z"), key: .first)) == 3)
        #expect(bandAverage(index.sample(at: try date("2026-12-02T14:00:00Z"), key: .first)) == 2)
    }

    @Test func shortDay() throws {
        let index = index(
            bands: [try band("2026-03-08T05:00:00Z", avg: 8), try band("2026-03-09T04:00:00Z", avg: 9)],
            calendar: try calendar("America/New_York")
        )
        #expect(bandAverage(index.sample(at: try date("2026-03-09T03:30:00Z"), key: .first)) == 8)
        #expect(bandAverage(index.sample(at: try date("2026-03-09T04:00:00Z"), key: .first)) == 9)
    }

    @Test func twentyThreeHourDayEndsEarly() throws {
        let index = index(
            bands: [try band("2026-03-08T05:00:00Z", avg: 8)],
            calendar: try calendar("America/New_York")
        )
        #expect(index.sample(at: try date("2026-03-09T04:30:00Z"), key: .first) == nil)
    }

    @Test func twentyFiveHourDayLastsLonger() throws {
        let november = try band("2026-11-01T04:00:00Z", avg: 11)
        let index = index(bands: [november], calendar: try calendar("America/New_York"))
        #expect(index.sample(at: try date("2026-11-02T04:30:00Z"), key: .first) == .band(november))
    }

    @Test func linesAskedAsBandsAndBack() throws {
        #expect(try moscowDays().sample(at: try date("2026-12-01T21:00:00Z"), key: .second) == nil)
    }
}
