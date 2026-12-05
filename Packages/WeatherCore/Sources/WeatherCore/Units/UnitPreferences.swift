import Foundation

public enum TemperatureUnit: String, Sendable, CaseIterable { case celsius, fahrenheit }
public enum WindSpeedUnit: String, Sendable, CaseIterable {
    case metersPerSecond, kilometersPerHour, milesPerHour, knots
}
public enum PrecipitationUnit: String, Sendable, CaseIterable { case millimeters, inches }
public enum PressureUnit: String, Sendable, CaseIterable { case hectopascals, millimetersOfMercury }

/// Display units chosen by the user; storage stays SI (product §7.1, A-46).
public struct UnitPreferences: Sendable, Equatable {
    public var temperature: TemperatureUnit
    public var windSpeed: WindSpeedUnit
    public var precipitation: PrecipitationUnit
    public var pressure: PressureUnit

    public init(temperature: TemperatureUnit, windSpeed: WindSpeedUnit,
                precipitation: PrecipitationUnit, pressure: PressureUnit) {
        self.temperature = temperature
        self.windSpeed = windSpeed
        self.precipitation = precipitation
        self.pressure = pressure
    }

    /// RU, BY, KZ: m/s wind and mmHg pressure by default (UX S6).
    private static let localUnitRegions: Set<String> = ["RU", "BY", "KZ"]

    /// `value` in `metric.siUnit` → the chosen unit. Identity for percent, degrees, dimensionless.
    public func displayValue(_ value: Double, of metric: Metric) -> Double {
        switch metric.siUnit {
        case .celsius:
            Measurement(value: value, unit: UnitTemperature.celsius).converted(to: temperatureUnit).value
        case .metersPerSecond:
            Measurement(value: value, unit: UnitSpeed.metersPerSecond).converted(to: windSpeedUnit).value
        case .millimeters:
            Measurement(value: value, unit: UnitLength.millimeters).converted(to: precipitationUnit).value
        case .hectopascals:
            Measurement(value: value, unit: UnitPressure.hectopascals).converted(to: pressureUnit).value
        case .percent, .degrees, .dimensionless:
            value
        }
    }

    /// Foundation unit for formatters; nil for percent, degrees and dimensionless metrics.
    public func displayUnit(of metric: Metric) -> Dimension? {
        switch metric.siUnit {
        case .celsius: temperatureUnit
        case .metersPerSecond: windSpeedUnit
        case .millimeters: precipitationUnit
        case .hectopascals: pressureUnit
        case .percent, .degrees, .dimensionless: nil
        }
    }

    /// Defaults from the system (UX S6, §9 п. 22): reads `locale.measurementSystem`,
    /// `UnitTemperature(forLocale: locale, usage: .weather)` and `locale.region?.identifier`.
    public static func defaults(for locale: Locale) -> UnitPreferences {
        defaults(measurementSystem: locale.measurementSystem,
                 temperature: UnitTemperature(forLocale: locale, usage: .weather),
                 regionCode: locale.region?.identifier)
    }

    /// The UX S6 table (D-12):
    /// temperature — `.fahrenheit` if `temperature == .fahrenheit`, else `.celsius`;
    /// precipitation — `.us` → inches, otherwise millimetres;
    /// wind — `.us` or `.uk` → mph; region RU, BY, KZ → m/s; otherwise km/h;
    /// pressure — region RU, BY, KZ → mmHg; otherwise hPa.
    package static func defaults(measurementSystem: Locale.MeasurementSystem, temperature: UnitTemperature,
                                 regionCode: String?) -> UnitPreferences {
        let isUS = measurementSystem == .us
        let isUK = measurementSystem == .uk
        let usesLocalUnits = regionCode.map { localUnitRegions.contains($0) } ?? false
        let wind: WindSpeedUnit = if isUS || isUK {
            .milesPerHour
        } else if usesLocalUnits {
            .metersPerSecond
        } else {
            .kilometersPerHour
        }
        return UnitPreferences(
            temperature: temperature == .fahrenheit ? .fahrenheit : .celsius,
            windSpeed: wind,
            precipitation: isUS ? .inches : .millimeters,
            pressure: usesLocalUnits ? .millimetersOfMercury : .hectopascals
        )
    }

    private var temperatureUnit: UnitTemperature {
        switch temperature {
        case .celsius: .celsius
        case .fahrenheit: .fahrenheit
        }
    }

    private var windSpeedUnit: UnitSpeed {
        switch windSpeed {
        case .metersPerSecond: .metersPerSecond
        case .kilometersPerHour: .kilometersPerHour
        case .milesPerHour: .milesPerHour
        case .knots: .knots
        }
    }

    private var precipitationUnit: UnitLength {
        switch precipitation {
        case .millimeters: .millimeters
        case .inches: .inches
        }
    }

    private var pressureUnit: UnitPressure {
        switch pressure {
        case .hectopascals: .hectopascals
        case .millimetersOfMercury: .millimetersOfMercury
        }
    }
}
