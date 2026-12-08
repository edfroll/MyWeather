import Foundation

/// The app's only way into aggregations: every method leaves the caller's actor (A-38).
/// Grids are up to five years of hours (43 824 points); never aggregate on the main actor.
nonisolated public struct HistoryAnalytics: Sendable {
    public init() {}

    @concurrent
    public func dailyBands(_ metric: Metric, in grid: HourlyGrid, range: DateInterval,
                           calendar: Calendar) async -> [DailyBand] {
        Aggregation.dailyBands(metric, in: grid, range: range, calendar: calendar)
    }

    @concurrent
    public func rainTotals(in grid: HourlyGrid, range: DateInterval, period: RainPeriod,
                           calendar: Calendar) async -> [RainTotal] {
        Aggregation.rainTotals(in: grid, range: range, period: period, calendar: calendar)
    }

    @concurrent
    public func windRose(in grid: HourlyGrid, range: DateInterval) async -> WindRose? {
        Aggregation.windRose(in: grid, range: range)
    }

    /// S1 «Осадки» (A-25): `history` must hold the moment today 00:00 (MW-40 D-9).
    @concurrent
    public func precipitationStrip(history: HourlyGrid, forecast: HourlyGrid, now: Date,
                                   calendar: Calendar) async -> [PrecipitationDay] {
        Aggregation.precipitationStrip(history: history, forecast: forecast, now: now, calendar: calendar)
    }
}
