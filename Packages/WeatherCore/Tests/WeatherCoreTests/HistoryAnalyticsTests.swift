import Foundation
import Testing
@testable import WeatherCore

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
        let (data, range, cal) = (env.grid, env.range, env.calendar)
        let result = await HistoryAnalytics().dailyBands(.temperature, in: data, range: range, calendar: cal)
        #expect(result == Aggregation.dailyBands(.temperature, in: data, range: range, calendar: cal))
        #expect(!result.isEmpty)
    }

    @Test func rainTotals() async throws {
        let env = try setup()
        let (data, range, cal) = (env.grid, env.range, env.calendar)
        let result = await HistoryAnalytics().rainTotals(in: data, range: range, period: .month, calendar: cal)
        #expect(result == Aggregation.rainTotals(in: data, range: range, period: .month, calendar: cal))
        #expect(result.count == 12)
    }

    @Test func windRose() async throws {
        let env = try setup()
        let (data, range) = (env.grid, env.range)
        let result = await HistoryAnalytics().windRose(in: data, range: range)
        #expect(result == Aggregation.windRose(in: data, range: range))
        #expect(result != nil)
    }
}
