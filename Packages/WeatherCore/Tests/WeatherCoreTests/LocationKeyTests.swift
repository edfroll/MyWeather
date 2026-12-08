import Foundation
import Testing
import WeatherCore

struct LocationKeyTests {
    private func cell(_ latitude: Double, _ longitude: Double) -> GeoCell {
        GeoCell(containing: Coordinate(latitude: latitude, longitude: longitude))
    }

    private func metresToDegrees(_ metres: Double) -> Double { metres / 6_371_000 * 180 / .pi }

    @Test(arguments: [
        (55.7, 37.7, 557, 377), (55.79999, 37.69999, 557, 376), (55.8, 37.8, 558, 378), (0, 0, 0, 0),
        (-0.05, -0.05, -1, -1), (-37.8, 174.8, -378, 1748), (-37.85, -0.1, -379, -1),
    ])
    func borderRounding(latitude: Double, longitude: Double, latitudeIndex: Int, longitudeIndex: Int) {
        let result = cell(latitude, longitude)
        #expect(result.latitudeIndex == latitudeIndex)
        #expect(result.longitudeIndex == longitudeIndex)
    }

    @Test func everyBorderIsExact() {
        for index in -1800...1800 {
            let value = Double(index) / 10
            let result = cell(value, value)
            #expect(result.latitudeIndex == index)
            #expect(result.longitudeIndex == index)
        }
    }

    @Test func distance() {
        let home = GeoCell(latitudeIndex: 557, longitudeIndex: 376)
        #expect(home.distance(to: Coordinate(latitude: 55.75, longitude: 37.65)) == 0)
        let north = Coordinate(latitude: 55.8 + metresToDegrees(1000), longitude: 37.65)
        #expect(abs(home.distance(to: north) - 1000) < 1)
    }

    @Test func hysteresisNorth() {
        let current = cell(55.75, 37.65)
        #expect(current == GeoCell(latitudeIndex: 557, longitudeIndex: 376))
        let near = Coordinate(latitude: 55.8 + metresToDegrees(1000), longitude: 37.65)
        let far = Coordinate(latitude: 55.8 + metresToDegrees(6000), longitude: 37.65)
        #expect(GeoCell.resolve(near, current: current) == current)
        #expect(GeoCell.resolve(far, current: current) == GeoCell(latitudeIndex: 558, longitudeIndex: 376))
    }

    @Test func hysteresisEast() {
        let current = cell(55.75, 37.65)
        let perMetre = 1 / (6_371_000 * cos(55.75 * .pi / 180)) * 180 / .pi
        let near = Coordinate(latitude: 55.75, longitude: 37.7 + 1000 * perMetre)
        let far = Coordinate(latitude: 55.75, longitude: 37.7 + 6000 * perMetre)
        #expect(GeoCell.resolve(near, current: current) == current)
        #expect(GeoCell.resolve(far, current: current) == GeoCell(latitudeIndex: 557, longitudeIndex: 377))
    }

    @Test func hysteresisNegativeCoordinates() {
        let current = cell(-36.85, 174.76)
        #expect(current == GeoCell(latitudeIndex: -369, longitudeIndex: 1747))
        let near = Coordinate(latitude: -36.9 - metresToDegrees(1000), longitude: 174.76)
        let far = Coordinate(latitude: -36.9 - metresToDegrees(6000), longitude: 174.76)
        #expect(GeoCell.resolve(near, current: current) == current)
        #expect(GeoCell.resolve(far, current: current) == GeoCell(latitudeIndex: -370, longitudeIndex: 1747))
    }

    @Test func noCurrentCellOrFarAway() {
        let berlin = Coordinate(latitude: 52.52437, longitude: 13.41053)
        #expect(GeoCell.resolve(berlin, current: nil) == GeoCell(containing: berlin))
        #expect(GeoCell.resolve(berlin, current: cell(55.75, 37.65)) == GeoCell(containing: berlin))
    }

    @Test func cityKey() throws {
        let city = try #require(OpenMeteoDecoding.decodeSearch(Fixture.data("geocoding-berlin-en")).first)
        let coordinate = Coordinate(latitude: 52.52437, longitude: 13.41053)
        let key = LocationKey(city: city)
        #expect(key == .city(id: 2_950_159, coordinate: coordinate))
        #expect(key.storageID == "city/2950159/52.52437/13.41053")
        #expect(key != .city(id: 1, coordinate: coordinate))
    }

    @Test func geolocationStorageID() {
        let key = LocationKey.geolocation(GeoCell(latitudeIndex: -379, longitudeIndex: 1747))
        #expect(key.storageID == "geo/-379/1747")
    }
}
