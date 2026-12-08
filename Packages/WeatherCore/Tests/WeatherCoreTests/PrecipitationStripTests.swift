import Foundation
import Testing
import WeatherCore

private let hour: TimeInterval = 3600

struct PrecipitationStripTests {
    private struct Setup {
        let calendar: Calendar
        let today: Date
        let now: Date
    }

    /// Berlin, now = 10.11.2026 14:20 local.
    private func berlin() throws -> Setup {
        let cal = try calendar("Europe/Berlin")
        let today = try localDate(year: 2026, month: 11, day: 10, in: cal)
        return Setup(calendar: cal, today: today, now: today + 14 * hour + 20 * 60)
    }

    @Test func seamYesterdayToday() throws {
        let env = try berlin()
        // Archive 1 mm every hour from D−8 00:00 up to now (14:00 today), forecast 0.5 mm from today 00:00, 16 days.
        let historyStart = env.today - 8 * 24 * hour
        let history = try grid(start: historyStart, metric: .precipitation,
                               values: [Float](repeating: 1, count: 8 * 24 + 15))
        let forecast = try grid(start: env.today, metric: .precipitation,
                                values: [Float](repeating: 0.5, count: 16 * 24))
        let strip = Aggregation.precipitationStrip(history: history, forecast: forecast, now: env.now,
                                                   calendar: env.calendar)
        #expect(strip.map(\.offset) == Array(-7...9))
        #expect(zip(strip, strip.dropFirst()).allSatisfy { $0.interval.end == $1.interval.start })
        #expect(strip[0].interval.start == env.today - 7 * 24 * hour)
        #expect(strip[7].interval.start == env.today)
        let sources = [PrecipitationDay.Source](repeating: .archive, count: 7)
            + [PrecipitationDay.Source](repeating: .forecast, count: 10)
        #expect(strip.map(\.source) == sources)
        // Yesterday: 24 archive hours, its last one is the value at today 00:00; forecast 00:00 does not leak in.
        for day in strip[0..<7] {
            #expect(day.total == 24)
            #expect(day.hours == 24)
        }
        // Today: 24 forecast hours; archive hours of today (01:00…14:00) do not leak in.
        for day in strip[7...] {
            #expect(day.total == 12)
            #expect(day.hours == 24)
        }
    }

    @Test func missingDaysStayAsColumns() throws {
        let env = try berlin()
        // Archive up to D−1 00:00 only: yesterday has no hour.
        let history = try grid(start: env.today - 8 * 24 * hour, metric: .precipitation,
                               values: [Float](repeating: 1, count: 7 * 24 + 1))
        // Forecast without values on D+3.
        var values = [Float](repeating: 0.5, count: 16 * 24)
        for index in (3 * 24 + 1)...(4 * 24) {
            values[index] = .nan
        }
        let forecast = try grid(start: env.today, metric: .precipitation, values: values)
        let strip = Aggregation.precipitationStrip(history: history, forecast: forecast, now: env.now,
                                                   calendar: env.calendar)
        #expect(strip.count == 17)
        #expect(strip[5].total == 24)
        #expect(strip[6].offset == -1)
        #expect(strip[6].total == nil)
        #expect(strip[6].hours == 0)
        #expect(strip[10].offset == 3)
        #expect(strip[10].total == nil)
        #expect(strip[10].hours == 0)
        #expect(strip[11].total == 12)
    }

    @Test func daylightSavingDay() throws {
        let cal = try calendar("Europe/Berlin")
        let today = try localDate(year: 2026, month: 10, day: 28, in: cal)
        let now = today + 12 * hour
        let historyStart = try localDate(year: 2026, month: 10, day: 20, in: cal)
        let count = Int(today.timeIntervalSince(historyStart) / hour) + 1 // 194: 25.10 has 25 hours
        let history = try grid(start: historyStart, metric: .precipitation,
                               values: [Float](repeating: 1, count: count))
        let forecast = try grid(start: today, metric: .precipitation,
                                values: [Float](repeating: 0.5, count: 16 * 24))
        let strip = Aggregation.precipitationStrip(history: history, forecast: forecast, now: now, calendar: cal)
        #expect(strip[4].offset == -3)
        #expect(strip[4].hours == 25)
        #expect(strip[4].total == 25)
        #expect(strip[4].interval.duration == 25 * hour)
        #expect(strip[3].hours == 24)
    }

    @Test func yesterdayShortEastOfUTC() throws {
        let env = try berlin()
        // Archive ends at yesterday 23:00 (A-22 east of UTC): the moment today 00:00 has no value.
        let history = try grid(start: env.today - 8 * 24 * hour, metric: .precipitation,
                               values: [Float](repeating: 1, count: 8 * 24))
        let forecast = try grid(start: env.today, metric: .precipitation,
                                values: [Float](repeating: 0.5, count: 16 * 24))
        let strip = Aggregation.precipitationStrip(history: history, forecast: forecast, now: env.now,
                                                   calendar: env.calendar)
        #expect(strip[6].offset == -1)
        #expect(strip[6].source == .archive)
        #expect(strip[6].hours == 23)
        #expect(strip[6].total == 23)
        #expect(strip[5].hours == 24)
        #expect(strip[7].hours == 24)
        #expect(strip[7].total == 12)
    }
}
