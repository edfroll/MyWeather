import Foundation
import Testing
import WeatherCore

func calendar(_ zone: String, locale: String = "en_US_POSIX") throws -> Calendar {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = try #require(TimeZone(identifier: zone))
    calendar.locale = Locale(identifier: locale)
    return calendar
}

func grid(start: Date, metric: Metric, values: [Float]) throws -> HourlyGrid {
    try grid(start: start, columns: [metric: values])
}

func grid(start: Date, columns: [Metric: [Float]]) throws -> HourlyGrid {
    try HourlyGrid(start: start, count: columns.values.first?.count ?? 0, values: columns)
}

func localDate(year: Int, month: Int, day: Int, hour: Int = 0, in calendar: Calendar) throws -> Date {
    try #require(calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour)))
}

func interval(from start: Date, to end: Date) -> DateInterval {
    DateInterval(start: start, end: end)
}

func close(_ lhs: Double, _ rhs: Double) -> Bool { abs(lhs - rhs) < 1e-3 }
