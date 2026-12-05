import Foundation

/// Walks calendar periods for ascending instants; asks the calendar once per period, not per hour (D-9).
struct PeriodCursor {
    let calendar: Calendar
    let component: Calendar.Component
    private(set) var current: DateInterval?

    init(calendar: Calendar, component: Calendar.Component) {
        self.calendar = calendar
        self.component = component
    }

    /// The calendar period containing `instant`: `current` if `current.start <= instant < current.end`,
    /// otherwise `calendar.dateInterval(of: component, for: instant)` stored as the new `current`.
    /// nil only if the calendar returns nil.
    mutating func period(containing instant: Date) -> DateInterval? {
        if let current, current.start <= instant, instant < current.end { return current }
        current = calendar.dateInterval(of: component, for: instant)
        return current
    }
}
