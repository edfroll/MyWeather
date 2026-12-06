import Foundation

public enum RainPeriod: Sendable, CaseIterable {
    case day, week, month
}

/// Precipitation sum of one period (UX S4, A-49).
public struct RainTotal: Sendable, Equatable {
    /// The calendar period clipped to the requested range (D-5).
    public let interval: DateInterval
    /// The calendar period extends beyond the range — an edge week or month.
    public let isPartial: Bool
    /// Millimetres.
    public let total: Double
    /// Hours with a value.
    public let hours: Int

    package init(interval: DateInterval, isPartial: Bool, total: Double, hours: Int) {
        self.interval = interval
        self.isPartial = isPartial
        self.total = total
        self.hours = hours
    }
}

extension Aggregation {
    /// Precipitation sums per `period`. Hourly `precipitation` at `t` measures `[t − 1 h, t)` (D-3):
    /// the hour counts toward the range and the period by `t − HourlyGrid.step`.
    /// Weeks start on `calendar.firstWeekday`. Periods without a value are skipped (D-4). Ascending.
    /// Empty if the grid has no precipitation.
    package static func rainTotals(in grid: HourlyGrid, range: DateInterval, period: RainPeriod,
                                   calendar: Calendar) -> [RainTotal] {
        guard let column = grid.values[.precipitation] else { return [] }
        let component: Calendar.Component = switch period {
        case .day: .day
        case .week: .weekOfYear
        case .month: .month
        }
        var cursor = PeriodCursor(calendar: calendar, component: component)
        var totals: [RainTotal] = []
        var open: DateInterval?
        var sum = 0.0
        var hours = 0

        func close() {
            if let open, hours > 0 {
                let clipped = DateInterval(start: Swift.max(open.start, range.start),
                                           end: Swift.min(open.end, range.end))
                totals.append(RainTotal(interval: clipped,
                                        isPartial: open.start < range.start || open.end > range.end,
                                        total: sum, hours: hours))
            }
            sum = 0
            hours = 0
        }

        for index in 0..<grid.count {
            let measuredStart = grid.date(at: index).addingTimeInterval(-HourlyGrid.step)
            guard range.start <= measuredStart, measuredStart < range.end else { continue }
            let raw = column[index]
            guard !raw.isNaN, let current = cursor.period(containing: measuredStart) else { continue }
            if open?.start != current.start {
                close()
                open = current
            }
            sum += Double(raw)
            hours += 1
        }
        close()
        return totals
    }
}
