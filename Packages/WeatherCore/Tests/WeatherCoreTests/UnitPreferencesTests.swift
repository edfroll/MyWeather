import Foundation
import Testing
@testable import WeatherCore

struct UnitPreferencesTests {
    private let siUnits = UnitPreferences(temperature: .celsius, windSpeed: .metersPerSecond,
                                     precipitation: .millimeters, pressure: .hectopascals)
    private let imperial = UnitPreferences(temperature: .fahrenheit, windSpeed: .milesPerHour,
                                           precipitation: .inches, pressure: .millimetersOfMercury)

    @Test func temperature() {
        #expect(abs(imperial.displayValue(0, of: .temperature) - 32) < 1e-6)
        #expect(abs(imperial.displayValue(100, of: .temperature) - 212) < 1e-6)
        #expect(abs(imperial.displayValue(-40, of: .apparentTemperature) + 40) < 1e-6)
    }

    @Test func wind() {
        var prefs = siUnits
        prefs.windSpeed = .kilometersPerHour
        #expect(abs(prefs.displayValue(10, of: .windSpeed) - 36) < 1e-3)
        #expect(abs(imperial.displayValue(10, of: .windGusts) - 22.3694) < 1e-3)
        prefs.windSpeed = .knots
        #expect(abs(prefs.displayValue(10, of: .windSpeed) - 19.4384) < 1e-3)
    }

    @Test func precipitationAndPressure() {
        #expect(abs(imperial.displayValue(25.4, of: .precipitation) - 1) < 1e-6)
        #expect(abs(imperial.displayValue(1013.25, of: .pressure) - 760.0) < 0.01)
    }

    @Test func identity() {
        #expect(imperial.displayValue(55, of: .relativeHumidity) == 55)
        #expect(imperial.displayValue(270, of: .windDirection) == 270)
        #expect(imperial.displayValue(7, of: .uvIndex) == 7)
        #expect(siUnits.displayValue(12.5, of: .temperature) == 12.5)
        #expect(siUnits.displayValue(4, of: .windSpeed) == 4)
        #expect(siUnits.displayValue(3, of: .precipitation) == 3)
        #expect(siUnits.displayValue(1000, of: .pressure) == 1000)
    }

    @Test func displayUnits() {
        #expect(imperial.displayUnit(of: .temperature) as? UnitTemperature == .fahrenheit)
        #expect(siUnits.displayUnit(of: .windSpeed) as? UnitSpeed == .metersPerSecond)
        #expect(imperial.displayUnit(of: .precipitation) as? UnitLength == .inches)
        #expect(imperial.displayUnit(of: .pressure) as? UnitPressure == .millimetersOfMercury)
        #expect(imperial.displayUnit(of: .cloudCover) == nil)
        #expect(imperial.displayUnit(of: .windDirection) == nil)
        #expect(imperial.displayUnit(of: .uvIndex) == nil)
    }

    private func table(_ system: Locale.MeasurementSystem, _ temp: UnitTemperature, _ region: String?)
        -> UnitPreferences {
        UnitPreferences.defaults(measurementSystem: system, temperature: temp, regionCode: region)
    }

    @Test func rule() {
        #expect(table(.metric, .celsius, "RU") == UnitPreferences(
            temperature: .celsius, windSpeed: .metersPerSecond, precipitation: .millimeters,
            pressure: .millimetersOfMercury))
        #expect(table(.us, .fahrenheit, "US") == UnitPreferences(
            temperature: .fahrenheit, windSpeed: .milesPerHour, precipitation: .inches, pressure: .hectopascals))
        #expect(table(.uk, .celsius, "GB") == UnitPreferences(
            temperature: .celsius, windSpeed: .milesPerHour, precipitation: .millimeters, pressure: .hectopascals))
        #expect(table(.metric, .celsius, "DE") == UnitPreferences(
            temperature: .celsius, windSpeed: .kilometersPerHour, precipitation: .millimeters,
            pressure: .hectopascals))
        let kazakhstan = table(.metric, .celsius, "KZ")
        #expect(kazakhstan.windSpeed == .metersPerSecond)
        #expect(kazakhstan.pressure == .millimetersOfMercury)
        let none = table(.metric, .celsius, nil)
        #expect(none.windSpeed == .kilometersPerHour)
        #expect(none.pressure == .hectopascals)
    }

    @Test func fromLocale() {
        #expect(UnitPreferences.defaults(for: Locale(identifier: "ru_RU")) == table(.metric, .celsius, "RU"))
        #expect(UnitPreferences.defaults(for: Locale(identifier: "en_US")) == table(.us, .fahrenheit, "US"))
        #expect(UnitPreferences.defaults(for: Locale(identifier: "en_GB")) == table(.uk, .celsius, "GB"))
    }
}
