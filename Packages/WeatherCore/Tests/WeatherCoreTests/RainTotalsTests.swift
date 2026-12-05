import Foundation
import Testing
@testable import WeatherCore

struct RainTotalsTests {
    private func close(_ lhs: Double, _ rhs: Double) -> Bool { abs(lhs - rhs) < 1e-3 }

    @Test func weeksFollowLocale() throws {
        let ruCal = try calendar("Europe/Moscow", locale: "ru_RU")
        let usCal = try calendar("Europe/Moscow", locale: "en_US")
        let start = try localDate(year: 2026, month: 11, day: 4, in: ruCal)
        let end = try localDate(year: 2026, month: 11, day: 18, in: ruCal)
        let data = try grid(start: start, metric: .precipitation, values: [Float](repeating: 1, count: 337))
        let range = interval(from: start, to: end)

        let ru = Aggregation.rainTotals(in: data, range: range, period: .week, calendar: ruCal)
        #expect(ru.map(\.total) == [120, 168, 48])
        #expect(ru.map(\.isPartial) == [true, false, true])
        #expect(ru.first?.interval.start == start)
        #expect(ru.last?.interval.end == end)

        let usTotals = Aggregation.rainTotals(in: data, range: range, period: .week, calendar: usCal)
        #expect(usTotals.map(\.total) == [96, 168, 72])
        #expect(usTotals.map(\.isPartial) == [true, false, true])
        #expect(ru.reduce(0) { $0 + $1.total } == 336)
        #expect(usTotals.reduce(0) { $0 + $1.total } == 336)
    }

    @Test func berlinMonths() throws {
        let archive = try OpenMeteoDecoding.decodeArchive(Fixture.data("archive-berlin-year"))
        let cal = try calendar("Europe/Berlin")
        let range = interval(from: try localDate(year: 2025, month: 1, day: 1, in: cal),
                             to: try localDate(year: 2026, month: 1, day: 1, in: cal))
        let totals = Aggregation.rainTotals(in: archive.hourly, range: range, period: .month, calendar: cal)
        let expected = [82.5, 22.3, 13.5, 15.8, 24.5, 48.6, 185.8, 40.4, 53.9, 54.3, 49.4, 19.5]
        #expect(totals.count == 12)
        for (total, millimeters) in zip(totals, expected) { #expect(abs(total.total - millimeters) < 0.05) }
        #expect(abs(totals.reduce(0) { $0 + $1.total } - 610.5) < 0.1)
        #expect(totals[0].hours == 744)
        #expect(totals[2].hours == 743)
        #expect(totals[9].hours == 745)
        #expect(totals[11].hours == 743)
        #expect(totals.allSatisfy { !$0.isPartial })
    }

    @Test func partialEdgeMonths() throws {
        let archive = try OpenMeteoDecoding.decodeArchive(Fixture.data("archive-berlin-year"))
        let cal = try calendar("Europe/Berlin")
        let from = try localDate(year: 2025, month: 1, day: 15, in: cal)
        let until = try localDate(year: 2025, month: 3, day: 10, in: cal)
        let totals = Aggregation.rainTotals(in: archive.hourly, range: interval(from: from, to: until),
                                            period: .month, calendar: cal)
        #expect(totals.count == 3)
        #expect(abs(totals[0].total - 25.0) < 0.05)
        #expect(totals[0].hours == 408)
        #expect(totals[0].isPartial)
        #expect(totals[0].interval == interval(from: from, to: try localDate(year: 2025, month: 2, day: 1, in: cal)))
        #expect(abs(totals[1].total - 22.3) < 0.05)
        #expect(totals[1].hours == 672)
        #expect(!totals[1].isPartial)
        #expect(abs(totals[2].total - 0.2) < 0.05)
        #expect(totals[2].hours == 216)
        #expect(totals[2].isPartial)
        #expect(totals[2].interval.end == until)
    }

    @Test func precedingHourShift() throws {
        let archive = try OpenMeteoDecoding.decodeArchive(Fixture.data("archive-berlin-year"))
        let cal = try calendar("Europe/Berlin")
        let range = interval(from: try localDate(year: 2025, month: 9, day: 10, in: cal),
                             to: try localDate(year: 2025, month: 9, day: 11, in: cal))
        let totals = Aggregation.rainTotals(in: archive.hourly, range: range, period: .day, calendar: cal)
        #expect(totals.count == 1)
        #expect(abs(totals[0].total - 7.7) < 0.05)
    }

    @Test func emptyPeriodAndBothEdges() throws {
        let cal = try calendar("Europe/Moscow")
        let start = try localDate(year: 2026, month: 3, day: 1, in: cal)
        var values = [Float](repeating: 1, count: 72)
        for index in 25...48 { values[index] = .nan }
        let data = try grid(start: start, metric: .precipitation, values: values)
        let totals = Aggregation.rainTotals(
            in: data, range: interval(from: start, to: start.addingTimeInterval(3 * 86400)),
            period: .day, calendar: cal)
        #expect(totals.count == 2)
        #expect(totals[0].hours == 24)
        #expect(close(totals[0].total, 24))
        #expect(totals[1].hours == 23)
        #expect(close(totals[1].total, 23))
        #expect(totals[1].interval.start == start.addingTimeInterval(2 * 86400))
    }
}
