import ChartKitCore
import Foundation
import Testing

private enum TestKey: Hashable, Sendable {
    case first
    case second
}

private let origin = Date(timeIntervalSince1970: 0)
private let options = AxisOptions(labelFractionDigits: 0)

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

private func gap(_ start: Date, _ end: Date, _ kind: DataGap.Kind = .loading) -> DataGap {
    DataGap(interval: DateInterval(start: start, end: end), kind: kind)
}

@Suite("Data presence")
struct DataPresenceTests {
    private func sixHours() throws -> ChartDataIndex<TestKey> {
        try index(lines: [line(.first, [1, 2, 3, 4, 5, 6])])
    }

    @Test func withoutGaps() throws {
        let index = try sixHours()
        #expect(index.hasData(at: hour(0), outside: []))
        #expect(index.hasData(at: hour(2.5), outside: []))
        #expect(!index.hasData(at: hour(-0.1), outside: []))
    }

    @Test func gapEdges() throws {
        let index = try sixHours()
        let gaps = [gap(hour(2), hour(3))]
        #expect(index.hasData(at: hour(2).addingTimeInterval(-1), outside: gaps))
        #expect(!index.hasData(at: hour(2), outside: gaps))
        #expect(!index.hasData(at: hour(2.5), outside: gaps))
        #expect(index.hasData(at: hour(3), outside: gaps))
    }

    @Test func failedBehavesAsLoading() throws {
        let index = try sixHours()
        let gaps = [gap(hour(2), hour(3), .failed)]
        #expect(!index.hasData(at: hour(2.5), outside: gaps))
        #expect(index.hasData(at: hour(3), outside: gaps))
    }

    @Test func zeroLengthGapHidesNothing() throws {
        let gaps = [DataGap(interval: DateInterval(start: hour(2), duration: 0), kind: .loading)]
        #expect(try sixHours().hasData(at: hour(2), outside: gaps))
    }

    @Test func emptyTail() throws {
        let index = try sixHours()
        #expect(index.hasData(at: hour(5), outside: []))
        #expect(!index.hasData(at: hour(5).addingTimeInterval(1), outside: []))
        #expect(!index.hasData(at: hour(23), outside: []))
    }

    @Test func gapRunningToTheEndOfTheAxis() throws {
        let index = try sixHours()
        let gaps = [gap(hour(4), hour(24))]
        #expect(index.hasData(at: hour(3.9), outside: gaps))
        #expect(!index.hasData(at: hour(4), outside: gaps))
        #expect(!index.hasData(at: hour(5), outside: gaps))
    }

    @Test func shorterSecondSeriesDoesNotMatter() throws {
        let index = try index(lines: [line(.first, [1, 2, 3, 4, 5, 6]), line(.second, [7, 8])])
        #expect(index.hasData(at: hour(3), outside: []))
    }

    @Test func nilHole() throws {
        let index = try index(lines: [line(.first, [1, nil, 3])])
        #expect(!index.hasData(at: hour(1), outside: []))
        #expect(!index.hasData(at: hour(0.5), outside: []))
        #expect(index.hasData(at: hour(2), outside: []))
    }

    @Test func noSeries() throws {
        #expect(try !index(lines: []).hasData(at: hour(0), outside: []))
    }

    @Test func bandsWithDayGap() throws {
        let moscow = try calendar("Europe/Moscow")
        let bands = try ["2026-12-01T21:00:00Z", "2026-12-02T21:00:00Z", "2026-12-03T21:00:00Z"].map {
            ChartBand(date: try date($0), min: 0, avg: 1, max: 2, count: 24)
        }
        let series = BandSeries(key: TestKey.first, side: .leading, segments: [ChartSegment(elements: bands)])
        let index = ChartDataIndex(content: .bands([series]), calendar: moscow, leading: options, trailing: options)
        let gaps = [gap(try date("2026-12-02T21:00:00Z"), try date("2026-12-03T21:00:00Z"))]
        #expect(index.hasData(at: try date("2026-12-02T09:00:00Z"), outside: gaps))
        #expect(!index.hasData(at: try date("2026-12-03T09:00:00Z"), outside: gaps))
        #expect(index.hasData(at: try date("2026-12-03T21:00:00Z"), outside: gaps))
        #expect(!index.hasData(at: try date("2026-12-04T21:00:00Z"), outside: gaps))
    }
}
