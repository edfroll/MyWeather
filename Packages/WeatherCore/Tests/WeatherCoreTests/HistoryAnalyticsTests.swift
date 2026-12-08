import Foundation
import Testing
import WeatherCore

struct HistoryAnalyticsTests {
    private struct Setup {
        let grid: HourlyGrid
        let range: DateInterval
        let calendar: Calendar
    }

    private func setup() throws -> Setup {
        let archive = try OpenMeteoDecoding.decodeArchive(Fixture.data("archive-berlin-year"))
        let cal = try calendar("Europe/Berlin")
        let range = interval(from: try localDate(year: 2025, month: 1, day: 1, in: cal),
                             to: try localDate(year: 2026, month: 1, day: 1, in: cal))
        return Setup(grid: archive.hourly, range: range, calendar: cal)
    }

    @Test func dailyBands() async throws {
        let env = try setup()
        let result = await HistoryAnalytics().dailyBands(
            .temperature, in: env.grid, range: env.range, calendar: env.calendar)
        #expect(result == Aggregation.dailyBands(.temperature, in: env.grid, range: env.range, calendar: env.calendar))
        #expect(!result.isEmpty)
    }

    @Test func rainTotals() async throws {
        let env = try setup()
        let result = await HistoryAnalytics().rainTotals(
            in: env.grid, range: env.range, period: .month, calendar: env.calendar)
        #expect(result == Aggregation.rainTotals(
            in: env.grid, range: env.range, period: .month, calendar: env.calendar))
        #expect(result.count == 12)
    }

    @Test func windRose() async throws {
        let env = try setup()
        let result = await HistoryAnalytics().windRose(in: env.grid, range: env.range)
        #expect(result == Aggregation.windRose(in: env.grid, range: env.range))
        #expect(result != nil)
    }

    @Test func precipitationStrip() async throws {
        let cal = try calendar("Europe/Berlin")
        let today = try localDate(year: 2026, month: 11, day: 10, in: cal)
        let history = try grid(start: today.addingTimeInterval(-8 * 86_400), metric: .precipitation,
                               values: [Float](repeating: 1, count: 8 * 24 + 1))
        let forecast = try grid(start: today, metric: .precipitation, values: [Float](repeating: 0.5, count: 384))
        let now = today.addingTimeInterval(3600)
        let result = await HistoryAnalytics().precipitationStrip(
            history: history, forecast: forecast, now: now, calendar: cal)
        let direct = Aggregation.precipitationStrip(history: history, forecast: forecast, now: now, calendar: cal)
        #expect(result == direct)
        #expect(result.count == 17)
    }
}
