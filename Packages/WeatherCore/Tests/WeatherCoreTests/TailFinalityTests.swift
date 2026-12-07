import Foundation
import Testing
import WeatherCore

struct TailFinalityTests {
    private func zone(_ identifier: String) throws -> TimeZone {
        try #require(TimeZone(identifier: identifier))
    }

    /// Berlin chunk `[01.11.2026, 01.12.2026)`, fetched at `day`.`month` `hour`.
    private func finalThrough(day: Int, month: Int = 12, hour: Int = 0, seconds: TimeInterval = 0) throws -> Date? {
        let berlin = try calendar("Europe/Berlin")
        let start = try localDate(year: 2026, month: 11, day: 1, in: berlin)
        let end = try localDate(year: 2026, month: 12, day: 1, in: berlin)
        let fetchedAt = try localDate(year: 2026, month: month, day: day, hour: hour, in: berlin)
            .addingTimeInterval(seconds)
        return try TailFinality.finalThrough(chunkStart: start, chunkEnd: end, fetchedAt: fetchedAt,
                                             timeZone: zone("Europe/Berlin"))
    }

    private func berlinDate(day: Int, month: Int = 11) throws -> Date {
        try localDate(year: 2026, month: month, day: day, in: calendar("Europe/Berlin"))
    }

    @Test func oneHourAfterEnd() throws { // T1
        #expect(try finalThrough(day: 1, hour: 1) == berlinDate(day: 29))
    }

    @Test func oneDayAfterEnd() throws { // T2
        #expect(try finalThrough(day: 2) == berlinDate(day: 30))
    }

    @Test func lastSecondOfDay() throws { // T3
        #expect(try finalThrough(day: 3, seconds: -1) == berlinDate(day: 30))
    }

    @Test func twoDaysAfterEnd() throws { // T4
        #expect(try finalThrough(day: 3) == berlinDate(day: 1, month: 12))
    }

    @Test func threeDaysAfterEnd() throws { // T4b
        #expect(try finalThrough(day: 4) == berlinDate(day: 1, month: 12))
    }

    @Test func thirtyDaysAfterEnd() throws { // T5
        #expect(try finalThrough(day: 31) == berlinDate(day: 1, month: 12))
    }

    @Test func repeatableAndMonotonic() throws { // T6
        let first = try finalThrough(day: 1, hour: 1)
        #expect(try finalThrough(day: 1, hour: 1) == first)
        let second = try #require(try finalThrough(day: 2))
        #expect(try second >= #require(first))
    }

    @Test func dayAfterDaylightSavingChange() throws { // T7
        let berlin = try calendar("Europe/Berlin")
        let start = try localDate(year: 2026, month: 10, day: 1, in: berlin)
        let end = try localDate(year: 2026, month: 11, day: 1, in: berlin)
        let fetchedAt = try localDate(year: 2026, month: 10, day: 27, hour: 12, in: berlin)
        let result = try TailFinality.finalThrough(chunkStart: start, chunkEnd: end, fetchedAt: fetchedAt,
                                                   timeZone: zone("Europe/Berlin"))
        #expect(result == Date(timeIntervalSince1970: 1_792_879_200)) // 2026-10-24T22:00:00Z
    }

    @Test func auckland() throws { // T8
        let auckland = try calendar("Pacific/Auckland")
        let start = try localDate(year: 2026, month: 11, day: 1, in: auckland)
        let end = try localDate(year: 2026, month: 12, day: 1, in: auckland)
        let fetchedAt = Date(timeIntervalSince1970: 1_794_504_285) // 2026-11-12T17:24:45Z
        let result = TailFinality.finalThrough(chunkStart: start, chunkEnd: end, fetchedAt: fetchedAt,
                                                timeZone: auckland.timeZone)
        #expect(result == Date(timeIntervalSince1970: 1_794_308_400)) // 2026-11-10T11:00:00Z
    }

    @Test func chunkEntirelyInTail() throws { // T9
        let berlin = try calendar("Europe/Berlin")
        let start = try localDate(year: 2026, month: 12, day: 1, in: berlin)
        let end = try localDate(year: 2026, month: 12, day: 1, hour: 10, in: berlin)
        let fetchedAt = try localDate(year: 2026, month: 12, day: 1, hour: 11, in: berlin)
        let result = try TailFinality.finalThrough(chunkStart: start, chunkEnd: end, fetchedAt: fetchedAt,
                                                   timeZone: zone("Europe/Berlin"))
        #expect(result == nil)
    }
}
