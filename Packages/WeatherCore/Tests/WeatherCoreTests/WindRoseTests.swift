import Foundation
import Testing
@testable import WeatherCore

struct WindRoseTests {
    @Test(arguments: [
        (0.0, CompassDirection.north), (22.4999, .north), (22.5, .northEast), (67.5, .east),
        (337.4999, .northWest), (337.5, .north), (360, .north), (-22.5, .north), (-22.6, .northWest),
        (405, .northEast), (-22.500000000000004, .north),
    ])
    func sectorBoundaries(degrees: Double, expected: CompassDirection) {
        #expect(CompassDirection(degrees: degrees) == expected)
    }

    @Test func nonFiniteDegrees() {
        #expect(CompassDirection(degrees: .nan) == nil)
        #expect(CompassDirection(degrees: .infinity) == nil)
    }

    private let wideRange = DateInterval(start: Date(timeIntervalSince1970: 0), duration: 10_000_000)

    @Test func calm() throws {
        let data = try grid(start: Date(timeIntervalSince1970: 0), columns: [
            .windSpeed: [0.49, 0.5, 3, 0], .windDirection: [90, 90, 90, .nan],
        ])
        let rose = try #require(Aggregation.windRose(in: data, range: wideRange))
        #expect(rose.hours == 4)
        #expect(rose.calmShare == 0.5)
        let east = rose.sectors[CompassDirection.east.rawValue]
        #expect(east.share == 0.5)
        #expect(east.meanSpeed == 1.75)
        for sector in rose.sectors where sector.direction != .east {
            #expect(sector.share == 0)
            #expect(sector.meanSpeed == nil)
        }
    }

    @Test func skippedHours() throws {
        let data = try grid(start: Date(timeIntervalSince1970: 0), columns: [
            .windSpeed: [.nan, 2], .windDirection: [90, .nan],
        ])
        #expect(Aggregation.windRose(in: data, range: wideRange) == nil)
    }

    @Test func berlinFixture() throws {
        let archive = try OpenMeteoDecoding.decodeArchive(Fixture.data("archive-berlin-year"))
        let cal = try calendar("Europe/Berlin")
        let range = interval(from: try localDate(year: 2025, month: 1, day: 1, in: cal),
                             to: try localDate(year: 2026, month: 1, day: 1, in: cal))
        let rose = try #require(Aggregation.windRose(in: archive.hourly, range: range))
        #expect(rose.hours == 8760)
        #expect(abs(rose.calmShare - 118.0 / 8760) < 1e-9)
        let counts = [417, 638, 995, 804, 1128, 1398, 2106, 1156]
        for (sector, count) in zip(rose.sectors, counts) {
            #expect(abs(sector.share - Double(count) / 8760) < 1e-9)
        }
        #expect(abs((rose.sectors[0].meanSpeed ?? 0) - 2.5738) < 1e-3)
        #expect(abs((rose.sectors[6].meanSpeed ?? 0) - 3.3451) < 1e-3)
        #expect(abs(rose.calmShare + rose.sectors.reduce(0) { $0 + $1.share } - 1) < 1e-9)
        #expect(rose.sectors.map(\.direction) == CompassDirection.allCases)
    }

    @Test func noData() throws {
        let noDirection = try grid(start: Date(timeIntervalSince1970: 0), metric: .windSpeed, values: [1, 2])
        #expect(Aggregation.windRose(in: noDirection, range: wideRange) == nil)
        let full = try grid(start: Date(timeIntervalSince1970: 0),
                            columns: [.windSpeed: [1, 2], .windDirection: [10, 20]])
        let outside = DateInterval(start: Date(timeIntervalSince1970: 1_000_000), duration: 3600)
        #expect(Aggregation.windRose(in: full, range: outside) == nil)
    }
}
