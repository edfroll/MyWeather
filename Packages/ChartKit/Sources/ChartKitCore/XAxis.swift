import Foundation

/// Step of the X axis ticks, ascending (A-7, D-7).
public enum XAxisGranularity: Sendable, Equatable, CaseIterable {
    case oneHour, twoHours, threeHours, sixHours, twelveHours
    case day, twoDays, week
    case month, quarter, year

    fileprivate var hourStep: Int? {
        switch self {
        case .oneHour: 1
        case .twoHours: 2
        case .threeHours: 3
        case .sixHours: 6
        case .twelveHours: 12
        case .day, .twoDays, .week, .month, .quarter, .year: nil
        }
    }

    /// Only used to choose a step, never to compute dates.
    fileprivate var approximateDuration: TimeInterval {
        let month: TimeInterval = 2_629_746
        switch self {
        case .oneHour, .twoHours, .threeHours, .sixHours, .twelveHours:
            return hourStep.map { 3600 * Double($0) } ?? 0
        case .day: return 86_400
        case .twoDays: return 172_800
        case .week: return 604_800
        case .month: return month
        case .quarter: return 3 * month
        case .year: return 31_556_952
        }
    }
}

/// Ticks of the visible X domain and the step that produced them.
public struct XAxisTicks: Sendable, Equatable {
    public let granularity: XAxisGranularity
    public let dates: [Date]
}

/// X axis configuration of a chart (A-8, D-8). `calendar` carries the location's time zone
/// and the user's first weekday; there is no default for it or for the label format.
public struct XAxisConfiguration: Sendable {
    public let calendar: Calendar
    public let minimumTickSpacing: Double
    public let label: @Sendable (Date, XAxisGranularity) -> String

    public init(
        calendar: Calendar,
        minimumTickSpacing: Double = 32,
        label: @escaping @Sendable (Date, XAxisGranularity) -> String
    ) {
        self.calendar = calendar
        self.minimumTickSpacing = minimumTickSpacing
        self.label = label
    }

    /// `nil` when the interval is empty or the width is not positive.
    public func ticks(in visible: DateInterval, plotWidth: Double) -> XAxisTicks? {
        guard visible.duration > 0, plotWidth > 0 else { return nil }
        let granularity = XAxisGranularity.allCases.first { candidate in
            plotWidth * candidate.approximateDuration / visible.duration >= minimumTickSpacing
        } ?? .year
        let candidates = candidates(for: granularity, in: visible)
        let dates = candidates.filter { visible.start <= $0 && $0 <= visible.end }
        return XAxisTicks(granularity: granularity, dates: dates)
    }

    private func candidates(for granularity: XAxisGranularity, in visible: DateInterval) -> [Date] {
        switch granularity {
        case .oneHour, .twoHours, .threeHours, .sixHours, .twelveHours:
            return granularity.hourStep.map { hourTicks(step: $0, in: visible) } ?? []
        case .day: return dayTicks(every: 1, in: visible)
        case .twoDays: return dayTicks(every: 2, in: visible)
        case .week: return calendarTicks(component: .weekOfYear, in: visible, keep: { _ in true })
        case .month: return calendarTicks(component: .month, in: visible, keep: { _ in true })
        case .quarter: return calendarTicks(component: .month, in: visible, keep: { [1, 4, 7, 10].contains($0) })
        case .year: return calendarTicks(component: .year, in: visible, keep: { _ in true })
        }
    }

    private func hourTicks(step: Int, in visible: DateInterval) -> [Date] {
        var result: [Date] = []
        var day = calendar.startOfDay(for: visible.start)
        while day <= visible.end {
            let dayParts = calendar.dateComponents([.era, .year, .month, .day], from: day)
            for hour in stride(from: 0, to: 24, by: step) {
                var parts = dayParts
                parts.hour = hour
                parts.minute = 0
                parts.second = 0
                // A skipped hour of a DST jump resolves to another hour: drop it, no duplicates.
                if let date = calendar.date(from: parts), calendar.component(.hour, from: date) == hour,
                   result.last != date {
                    result.append(date)
                }
            }
            guard let next = calendar.date(byAdding: .day, value: 1, to: day) else { break }
            day = next
        }
        return result
    }

    private func dayTicks(every days: Int, in visible: DateInterval) -> [Date] {
        guard days == 1 || referenceDay != nil else { return [] }
        var result: [Date] = []
        var day = calendar.startOfDay(for: visible.start)
        while day <= visible.end {
            if days == 1 {
                result.append(day)
            } else {
                guard let isEven = isEvenDay(day) else { break }
                if isEven { result.append(day) }
            }
            guard let next = calendar.date(byAdding: .day, value: 1, to: day) else { break }
            day = next
        }
        return result
    }

    private var referenceDay: Date? {
        calendar.date(from: DateComponents(year: 2000, month: 1, day: 1))
    }

    private func isEvenDay(_ day: Date) -> Bool? {
        guard let referenceDay,
              let offset = calendar.dateComponents([.day], from: referenceDay, to: day).day else { return nil }
        return offset % 2 == 0
    }

    private func calendarTicks(
        component: Calendar.Component,
        in visible: DateInterval,
        keep: (Int) -> Bool
    ) -> [Date] {
        guard var current = calendar.dateInterval(of: component, for: visible.start)?.start else { return [] }
        var result: [Date] = []
        while current <= visible.end {
            if keep(calendar.component(.month, from: current)) { result.append(current) }
            guard let next = calendar.date(byAdding: component, value: 1, to: current) else { break }
            current = next
        }
        return result
    }
}

extension XAxisGranularity {
    /// The number of the step that contains `date` on a grid fixed in the calendar's local time (MW-37 reject-fix
    /// RF-9.1): consecutive ticks of one granularity get consecutive numbers, and a pan does not renumber them.
    /// Months and years are approximate, so the number is rounded to the nearest step. 0 for a date out of range.
    public func ordinal(of date: Date, in calendar: Calendar) -> Int {
        let local = date.timeIntervalSinceReferenceDate + Double(calendar.timeZone.secondsFromGMT(for: date))
        let step = (local / approximateDuration).rounded()
        guard step.isFinite, abs(step) < 1e15 else { return 0 }
        return Int(step)
    }
}
