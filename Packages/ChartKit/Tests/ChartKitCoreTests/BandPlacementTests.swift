import ChartKitCore
import Foundation
import Testing

private func utc() throws -> Calendar {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = try #require(TimeZone(identifier: "UTC"))
    return calendar
}

private func day(_ value: Double) -> Date {
    Date(timeIntervalSinceReferenceDate: value * 86_400)
}

private func band(on value: Double) -> ChartBand {
    ChartBand(date: day(value), min: 0, avg: 1, max: 2, count: 24)
}

/// Buckets of exactly ten days: 100 days on 10 pt at density 1.
private func tenDays() throws -> Decimation {
    try #require(Decimation(visible: DateInterval(start: day(0), duration: 100 * 86_400), plotWidth: 10, density: 1))
}

@Suite("Band placement")
struct BandPlacementTests {
    @Test func dayBucketKeepsMiddleOfDay() throws {
        let decimation = try #require(
            Decimation(visible: DateInterval(start: day(0), duration: 30 * 86_400), plotWidth: 290, density: 0.25)
        )
        let place = try BandPlacement(calendar: utc(), decimation: decimation, lastDate: day(29))
        #expect(place.date(of: band(on: 3)) == day(3.5))
    }

    @Test func foldedBandStandsInMiddleOfBucket() throws {
        let place = try BandPlacement(calendar: utc(), decimation: tenDays(), lastDate: day(99))
        #expect(place.date(of: band(on: 20)) == day(25))
    }

    @Test func lastBucketStopsAtLastDay() throws {
        let place = try BandPlacement(calendar: utc(), decimation: tenDays(), lastDate: day(92))
        #expect(place.date(of: band(on: 90)) == day(92.5))
    }

    @Test func bucketStartingMidwayStaysOnItsFirstDay() throws {
        let place = try BandPlacement(calendar: utc(), decimation: tenDays(), lastDate: day(99))
        #expect(place.date(of: band(on: 28)) == day(28.5))
    }

    @Test func singleBandSliceStaysOnItsDay() throws {
        let place = try BandPlacement(calendar: utc(), decimation: tenDays(), lastDate: day(90))
        #expect(place.date(of: band(on: 90)) == day(90.5))
    }
}
