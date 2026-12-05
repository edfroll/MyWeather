import Foundation
import Testing
@testable import WeatherCore

struct DailyBandsTests {
    private struct DayCase {
        let month: Int, day: Int, count: Int
        let low: Double, mean: Double, high: Double
    }

    private func close(_ lhs: Double, _ rhs: Double) -> Bool { abs(lhs - rhs) < 1e-3 }

    @Test func berlinDaylightSaving() throws {
        let archive = try OpenMeteoDecoding.decodeArchive(Fixture.data("archive-berlin-year"))
        let cal = try calendar("Europe/Berlin")
        let range = interval(from: try localDate(year: 2025, month: 1, day: 1, in: cal),
                             to: try localDate(year: 2026, month: 1, day: 1, in: cal))
        let bands = Aggregation.dailyBands(.temperature, in: archive.hourly, range: range, calendar: cal)
        #expect(bands.count == 365)
        let cases: [DayCase] = [
            DayCase(month: 3, day: 30, count: 23, low: 2.3, mean: 5.734783, high: 8.9),
            DayCase(month: 10, day: 26, count: 25, low: 4.8, mean: 7.828, high: 9.3),
            DayCase(month: 7, day: 15, count: 24, low: 16.7, mean: 18.908333, high: 22.1),
        ]
        for item in cases {
            let (month, day, count) = (item.month, item.day, item.count)
            let (low, mean, high) = (item.low, item.mean, item.high)
            let date = try localDate(year: 2025, month: month, day: day, in: cal)
            let band = try #require(bands.first { $0.date == date })
            #expect(band.count == count)
            #expect(close(band.min, low))
            #expect(close(band.avg, mean))
            #expect(close(band.max, high))
        }
    }

    @Test func mumbaiHalfHourZone() throws {
        let forecast = try OpenMeteoDecoding.decodeForecast(Fixture.data("forecast-mumbai"))
        let cal = try calendar("Asia/Kolkata")
        let start = try localDate(year: 2026, month: 11, day: 12, in: cal)
        let range = interval(from: start, to: start.addingTimeInterval(10 * 86400))
        let bands = Aggregation.dailyBands(.temperature, in: forecast.hourly, range: range, calendar: cal)
        #expect(bands.count == 10)
        #expect(bands.allSatisfy { $0.count == 24 })
        #expect(close(bands[0].min, 23.7))
        #expect(close(bands[0].avg, 29.291667))
        #expect(close(bands[0].max, 35.2))
    }

    @Test func halfOpenRange() throws {
        let cal = try calendar("Europe/Moscow")
        let start = try localDate(year: 2026, month: 3, day: 1, in: cal)
        let data = try grid(start: start, metric: .temperature, values: [Float](repeating: 1, count: 48))
        let bands = Aggregation.dailyBands(.temperature, in: data,
                                           range: interval(from: start, to: start.addingTimeInterval(86400)),
                                           calendar: cal)
        #expect(bands.count == 1)
        #expect(bands[0].count == 24)
    }

    @Test func nanAndEmptyDays() throws {
        let cal = try calendar("Europe/Moscow")
        let start = try localDate(year: 2026, month: 3, day: 1, in: cal)
        var values = [Float](repeating: 1, count: 72)
        for index in [3, 4, 5] + Array(24..<48) { values[index] = .nan }
        let data = try grid(start: start, metric: .temperature, values: values)
        let bands = Aggregation.dailyBands(.temperature, in: data,
                                           range: interval(from: start, to: start.addingTimeInterval(3 * 86400)),
                                           calendar: cal)
        #expect(bands.map(\.count) == [21, 24])
        #expect(bands[0].date == start)
        #expect(bands[1].date == start.addingTimeInterval(2 * 86400))
    }

    @Test func missingMetric() throws {
        let archive = try OpenMeteoDecoding.decodeArchive(Fixture.data("archive-berlin-year"))
        let cal = try calendar("Europe/Berlin")
        let range = interval(from: archive.hourly.start, to: archive.hourly.date(at: archive.hourly.count))
        #expect(Aggregation.dailyBands(.uvIndex, in: archive.hourly, range: range, calendar: cal).isEmpty)
    }
}
