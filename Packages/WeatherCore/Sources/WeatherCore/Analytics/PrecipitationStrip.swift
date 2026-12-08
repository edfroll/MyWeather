import Foundation

/// One column of the S1 «Осадки» card (A-25, UX S1).
public struct PrecipitationDay: Sendable, Equatable {
    public enum Source: Sendable, Equatable {
        /// Archive (`ecmwf_ifs`) through the cache: D−7…D−1.
        case archive
        /// Forecast (`best_match`): today and D+1…D+9.
        case forecast
    }

    /// Days from today in the location calendar, −7…9; 0 is «Сегодня».
    public let offset: Int
    /// The calendar day.
    public let interval: DateInterval
    public let source: Source
    /// Millimetres; nil — no hour of the day has a value (not zero, MW-41 D-4).
    public let total: Double?
    /// Hours with a value; 23 or 25 on daylight-saving days.
    public let hours: Int

    package init(offset: Int, interval: DateInterval, source: Source, total: Double?, hours: Int) {
        self.offset = offset
        self.interval = interval
        self.source = source
        self.total = total
        self.hours = hours
    }
}

extension Aggregation {
    /// Columns of the card relative to today: 7 past days, today, 9 next (UX S1 «от −7 до +10 дней»).
    package static let precipitationStripOffsets = -7...9

    /// Daily precipitation sums for `precipitationStripOffsets` (A-25, D-8): days before today from `history`,
    /// today and later from `forecast`. The seam is the start of today: every day comes from one grid, none is
    /// skipped or doubled; a day without a value stays with `total == nil`. Sums as `rainTotals` (MW-41 D-3):
    /// an hour counts by `t − 1 h`, so yesterday's last hour is `history`'s value at today 00:00 — the caller
    /// keeps that moment in `history`; east of UTC it is NaN until the UTC day turns, and yesterday has 23 hours
    /// (D-9). Empty only if `calendar` returns nil (D-11).
    package static func precipitationStrip(history: HourlyGrid, forecast: HourlyGrid, now: Date,
                                           calendar: Calendar) -> [PrecipitationDay] {
        guard let today = calendar.dateInterval(of: .day, for: now) else { return [] }
        var days: [(offset: Int, interval: DateInterval)] = []
        for offset in precipitationStripOffsets {
            guard let date = calendar.date(byAdding: .day, value: offset, to: today.start),
                  let day = calendar.dateInterval(of: .day, for: date) else { return [] }
            days.append((offset, day))
        }
        guard let first = days.first?.interval, let last = days.last?.interval else { return [] }
        let past = rainTotals(in: history, range: DateInterval(start: first.start, end: today.start),
                              period: .day, calendar: calendar)
        let future = rainTotals(in: forecast, range: DateInterval(start: today.start, end: last.end),
                                period: .day, calendar: calendar)
        let byStart = Dictionary((past + future).map { ($0.interval.start, $0) }) { kept, _ in kept }
        return days.map { day in
            let sum = byStart[day.interval.start]
            return PrecipitationDay(offset: day.offset, interval: day.interval,
                                    source: day.offset < 0 ? .archive : .forecast,
                                    total: sum?.total, hours: sum?.hours ?? 0)
        }
    }
}
