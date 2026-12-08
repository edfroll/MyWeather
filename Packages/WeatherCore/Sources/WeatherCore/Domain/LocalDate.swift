import Foundation

/// A calendar day in some time zone; used for `start_date` / `end_date` (A-22: dates are local days).
public struct LocalDate: Sendable, Hashable, Comparable {
    public let year: Int
    public let month: Int
    public let day: Int

    public init(year: Int, month: Int, day: Int) {
        self.year = year
        self.month = month
        self.day = day
    }

    /// The day containing `instant` in `timeZone` (Gregorian calendar with that time zone,
    /// not Calendar.current — A-48).
    public init(_ instant: Date, in timeZone: TimeZone) {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let parts = calendar.dateComponents([.year, .month, .day], from: instant)
        self.init(year: parts.year ?? 0, month: parts.month ?? 0, day: parts.day ?? 0)
    }

    /// "yyyy-MM-dd", zero-padded. Built from the integers, no DateFormatter.
    public var iso8601: String {
        func pad(_ value: Int, _ width: Int) -> String {
            let text = String(value)
            return String(repeating: "0", count: max(0, width - text.count)) + text
        }
        return "\(pad(year, 4))-\(pad(month, 2))-\(pad(day, 2))"
    }

    public static func < (lhs: LocalDate, rhs: LocalDate) -> Bool {
        (lhs.year, lhs.month, lhs.day) < (rhs.year, rhs.month, rhs.day)
    }
}

extension LocalDate {
    /// This day shifted by `days` calendar days (D-6: Gregorian in GMT, every day is 86 400 s).
    package func adding(days: Int) -> LocalDate {
        guard let shifted = Self.gmtCalendar.date(byAdding: .day, value: days, to: midnightGMT) else {
            preconditionFailure("Gregorian day arithmetic on a valid day must succeed")
        }
        return LocalDate(shifted, in: .gmt)
    }

    /// Calendar days from `self` to `other`: positive if `other` is later, 0 for the same day.
    package func days(to other: LocalDate) -> Int {
        Int((other.midnightGMT.timeIntervalSince(midnightGMT) / 86_400).rounded())
    }

    private var midnightGMT: Date {
        guard let date = Self.gmtCalendar.date(from: DateComponents(year: year, month: month, day: day)) else {
            preconditionFailure("A LocalDate built from a calendar day must convert back")
        }
        return date
    }

    private static let gmtCalendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return calendar
    }()
}
