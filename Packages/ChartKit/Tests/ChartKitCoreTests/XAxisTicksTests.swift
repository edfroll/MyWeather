import ChartKitCore
import Foundation
import Testing

private func calendar(_ identifier: String, firstWeekday: Int = 2) throws -> Calendar {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = try #require(TimeZone(identifier: identifier))
    calendar.firstWeekday = firstWeekday
    return calendar
}

private func configuration(_ calendar: Calendar) -> XAxisConfiguration {
    XAxisConfiguration(calendar: calendar, label: { _, _ in "" })
}

private func date(_ iso: String) throws -> Date {
    try Date.ISO8601FormatStyle().parse(iso)
}

private func dates(_ isos: [String]) throws -> [Date] {
    try isos.map(date)
}

private func localStarts(_ calendar: Calendar, _ days: [DateComponents]) throws -> [Date] {
    try days.map { try #require(calendar.date(from: $0)) }
}

private func day(_ year: Int, _ month: Int, _ day: Int) -> DateComponents {
    DateComponents(year: year, month: month, day: day)
}

private func interval(_ start: String, _ end: String) throws -> DateInterval {
    try DateInterval(start: date(start), end: date(end))
}

@Suite("X axis ticks")
struct XAxisTicksTests {
    @Test func narrowCardShowsSixHours() throws {
        let moscow = try calendar("Europe/Moscow")
        let ticks = try #require(configuration(moscow).ticks(
            in: interval("2026-12-01T21:00:00Z", "2026-12-02T21:00:00Z"), plotWidth: 250))
        #expect(ticks.granularity == .sixHours)
        #expect(ticks.dates == (try dates([
            "2026-12-01T21:00:00Z", "2026-12-02T03:00:00Z", "2026-12-02T09:00:00Z",
            "2026-12-02T15:00:00Z", "2026-12-02T21:00:00Z",
        ])))
    }

    @Test func wideCardShowsThreeHours() throws {
        let moscow = try calendar("Europe/Moscow")
        let ticks = try #require(configuration(moscow).ticks(
            in: interval("2026-12-01T21:00:00Z", "2026-12-02T21:00:00Z"), plotWidth: 300))
        #expect(ticks.granularity == .threeHours)
        #expect(ticks.dates.count == 9)
        #expect(ticks.dates.allSatisfy { moscow.component(.hour, from: $0) % 3 == 0 })
    }

    @Test func tokyoMidnightWithMoscowDeviceZone() throws {
        let saved = NSTimeZone.default
        NSTimeZone.default = try #require(TimeZone(identifier: "Europe/Moscow"))
        defer { NSTimeZone.default = saved }

        let tokyo = try calendar("Asia/Tokyo")
        let ticks = try #require(configuration(tokyo).ticks(
            in: interval("2026-12-01T09:00:00Z", "2026-12-02T09:00:00Z"), plotWidth: 100))
        #expect(ticks.granularity == .twelveHours)
        #expect(ticks.dates == (try dates(["2026-12-01T15:00:00Z", "2026-12-02T03:00:00Z"])))
        #expect(!ticks.dates.contains(try date("2026-12-01T21:00:00Z")))
    }

    @Test func springForward() throws {
        let berlin = try calendar("Europe/Berlin")
        let ticks = try #require(configuration(berlin).ticks(
            in: interval("2026-03-28T23:00:00Z", "2026-03-29T04:00:00Z"), plotWidth: 600))
        #expect(ticks.granularity == .oneHour)
        #expect(ticks.dates == (try dates([
            "2026-03-28T23:00:00Z", "2026-03-29T00:00:00Z", "2026-03-29T01:00:00Z",
            "2026-03-29T02:00:00Z", "2026-03-29T03:00:00Z", "2026-03-29T04:00:00Z",
        ])))
    }

    @Test func fallBack() throws {
        let berlin = try calendar("Europe/Berlin")
        let ticks = try #require(configuration(berlin).ticks(
            in: interval("2026-10-24T22:00:00Z", "2026-10-25T02:00:00Z"), plotWidth: 600))
        #expect(ticks.granularity == .oneHour)
        #expect(ticks.dates.count == 4)
        #expect(zip(ticks.dates, ticks.dates.dropFirst()).allSatisfy { $0 < $1 })
        #expect(ticks.dates.map { berlin.component(.hour, from: $0) } == [0, 1, 2, 3])
    }

    @Test func tenDaysOnNarrowCard() throws {
        let moscow = try calendar("Europe/Moscow")
        let start = try #require(moscow.date(from: DateComponents(year: 2026, month: 12, day: 2)))
        let visible = DateInterval(start: start, duration: 10 * 86_400)
        let ticks = try #require(configuration(moscow).ticks(in: visible, plotWidth: 250))
        #expect(ticks.granularity == .twoDays)
        #expect(ticks.dates.count > 1)
        for (previous, next) in zip(ticks.dates, ticks.dates.dropFirst()) {
            #expect(next.timeIntervalSince(previous) == 2 * 86_400)
        }
        #expect(ticks.dates.allSatisfy { moscow.startOfDay(for: $0) == $0 })
    }

    @Test func twoDayParityDoesNotShiftOnPan() throws {
        let moscow = try calendar("Europe/Moscow")
        let start = try #require(moscow.date(from: DateComponents(year: 2026, month: 12, day: 2)))
        let shifted = try #require(moscow.date(byAdding: .day, value: 1, to: start))
        let windowA = DateInterval(start: start, duration: 10 * 86_400)
        let windowB = DateInterval(start: shifted, duration: 10 * 86_400)
        let ticksA = try #require(configuration(moscow).ticks(in: windowA, plotWidth: 250))
        let ticksB = try #require(configuration(moscow).ticks(in: windowB, plotWidth: 250))
        #expect(ticksA.granularity == .twoDays)
        #expect(ticksB.granularity == .twoDays)
        let overlap = try #require(windowA.intersection(with: windowB))
        let inA = Set(ticksA.dates.filter { overlap.contains($0) })
        let inB = Set(ticksB.dates.filter { overlap.contains($0) })
        #expect(!inA.isEmpty)
        #expect(inA == inB)
    }

    @Test func tenDaysOnWiderCard() throws {
        let moscow = try calendar("Europe/Moscow")
        let start = try #require(moscow.date(from: DateComponents(year: 2026, month: 12, day: 2)))
        let visible = DateInterval(start: start, duration: 10 * 86_400)
        let ticks = try #require(configuration(moscow).ticks(in: visible, plotWidth: 400))
        #expect(ticks.granularity == .day)
        #expect(ticks.dates.count == 11)
    }

    @Test(arguments: [(2, [2, 9, 16, 23, 30]), (1, [1, 8, 15, 22, 29])])
    func weekStartsOnFirstWeekday(firstWeekday: Int, days: [Int]) throws {
        let moscow = try calendar("Europe/Moscow", firstWeekday: firstWeekday)
        let start = try #require(moscow.date(from: DateComponents(year: 2026, month: 11, day: 1)))
        let end = try #require(moscow.date(from: DateComponents(year: 2026, month: 12, day: 1)))
        let ticks = try #require(configuration(moscow).ticks(in: DateInterval(start: start, end: end), plotWidth: 300))
        #expect(ticks.granularity == .week)
        #expect(ticks.dates == (try localStarts(moscow, days.map { day(2026, 11, $0) })))
    }

    @Test func yearShowsQuarters() throws {
        let tokyo = try calendar("Asia/Tokyo")
        let visible = try DateInterval(
            start: #require(tokyo.date(from: DateComponents(year: 2026, month: 1, day: 1))),
            end: #require(tokyo.date(from: DateComponents(year: 2027, month: 1, day: 1)))
        )
        let ticks = try #require(configuration(tokyo).ticks(in: visible, plotWidth: 300))
        #expect(ticks.granularity == .quarter)
        let expected = [day(2026, 1, 1), day(2026, 4, 1), day(2026, 7, 1), day(2026, 10, 1), day(2027, 1, 1)]
        #expect(ticks.dates == (try localStarts(tokyo, expected)))
    }

    @Test func fiveYearsShowYears() throws {
        let tokyo = try calendar("Asia/Tokyo")
        let visible = try DateInterval(
            start: #require(tokyo.date(from: DateComponents(year: 2022, month: 1, day: 1))),
            end: #require(tokyo.date(from: DateComponents(year: 2027, month: 1, day: 1)))
        )
        let ticks = try #require(configuration(tokyo).ticks(in: visible, plotWidth: 300))
        #expect(ticks.granularity == .year)
        #expect(ticks.dates == (try localStarts(tokyo, (2022...2027).map { day($0, 1, 1) })))
    }

    @Test func emptyWindowGivesNil() throws {
        let utc = try calendar("UTC")
        let start = try date("2026-12-01T00:00:00Z")
        #expect(configuration(utc).ticks(in: DateInterval(start: start, duration: 0), plotWidth: 250) == nil)
        #expect(configuration(utc).ticks(in: DateInterval(start: start, duration: 3600), plotWidth: 0) == nil)
    }
}
