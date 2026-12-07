import Foundation

/// One calendar day of a metric: min, mean and max of its hourly values, and how many hours went in (A-49).
public struct DailyBand: Sendable, Equatable {
    /// Start of the calendar day in the location calendar — the `ChartBand.date` of the mapper (A-5).
    public let date: Date
    public let min: Double
    public let avg: Double
    public let max: Double
    /// Hours with a value; 23 or 25 on daylight-saving days.
    public let count: Int

    package init(date: Date, min: Double, avg: Double, max: Double, count: Int) {
        self.date = date
        self.min = min
        self.avg = avg
        self.max = max
        self.count = count
    }
}

/// Synchronous aggregations; the app reaches them only through `HistoryAnalytics` (A-38).
package enum Aggregation {}

extension Aggregation {
    /// Daily min / mean / max of `metric` over hours `t` with `range.start <= t < range.end` (D-1),
    /// grouped by `calendar` days (D-2). Days without a value are skipped (D-4). Ascending by `date`.
    /// Empty if the grid has no such metric.
    package static func dailyBands(_ metric: Metric, in grid: HourlyGrid, range: DateInterval,
                                   calendar: Calendar) -> [DailyBand] {
        guard let column = grid.values[metric] else { return [] }
        var cursor = PeriodCursor(calendar: calendar, component: .day)
        var bands: [DailyBand] = []
        var openDay: Date?
        var lowest = Double.infinity
        var highest = -Double.infinity
        var sum = 0.0
        var count = 0

        func close() {
            if let openDay, count > 0 {
                bands.append(DailyBand(date: openDay, min: lowest, avg: sum / Double(count),
                                       max: highest, count: count))
            }
            lowest = .infinity
            highest = -.infinity
            sum = 0
            count = 0
        }

        for index in 0..<grid.count {
            let instant = grid.date(at: index)
            guard range.start <= instant, instant < range.end else { continue }
            let raw = column[index]
            guard !raw.isNaN, let day = cursor.period(containing: instant) else { continue }
            if openDay != day.start {
                close()
                openDay = day.start
            }
            let value = Double(raw)
            lowest = Swift.min(lowest, value)
            highest = Swift.max(highest, value)
            sum += value
            count += 1
        }
        close()
        return bands
    }
}
