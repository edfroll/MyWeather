import Foundation

/// Cache key of a location (A-31). A city: Geocoding coordinates as is plus its `id`; the geolocation: a 0.1° cell.
package enum LocationKey: Sendable, Hashable {
    case city(id: Int, coordinate: Coordinate)
    case geolocation(GeoCell)

    package init(city: City) {
        self = .city(id: city.id, coordinate: city.coordinate)
    }

    /// Text form for the store (A-28 `SeriesChunk.locationKey`, `StoredLocation.key`; D-8).
    /// Doubles via interpolation: shortest round-trip form, no locale.
    package var storageID: String {
        switch self {
        case let .city(id, coordinate): "city/\(id)/\(coordinate.latitude)/\(coordinate.longitude)"
        case let .geolocation(cell): "geo/\(cell.latitudeIndex)/\(cell.longitudeIndex)"
        }
    }
}

/// A 0.1° × 0.1° cell (A-31): `[index / 10, (index + 1) / 10)` on both axes.
package struct GeoCell: Sendable, Hashable {
    /// A new fix keeps the current cell while it is at most this far outside it, metres (A-31).
    package static let hysteresis: Double = 5_000

    package let latitudeIndex: Int
    package let longitudeIndex: Int

    package init(latitudeIndex: Int, longitudeIndex: Int) {
        self.latitudeIndex = latitudeIndex
        self.longitudeIndex = longitudeIndex
    }

    /// The cell holding `coordinate`. `* 10`, not `/ 0.1`: exact on every border `k / 10` (D-7).
    package init(containing coordinate: Coordinate) {
        latitudeIndex = Int((coordinate.latitude * 10).rounded(.down))
        longitudeIndex = Int((coordinate.longitude * 10).rounded(.down))
    }

    /// The key cell after a new fix (A-31): `current` while the fix is inside it or within `hysteresis`
    /// of its border, otherwise the cell holding the fix. No current cell — the cell holding the fix.
    package static func resolve(_ coordinate: Coordinate, current: GeoCell?) -> GeoCell {
        if let current, current.distance(to: coordinate) <= hysteresis {
            return current
        }
        return GeoCell(containing: coordinate)
    }

    /// Metres from `coordinate` to the nearest point of the cell, 0 inside:
    /// haversine to the coordinate clamped into the cell's bounds (D-7).
    package func distance(to coordinate: Coordinate) -> Double {
        let south = Double(latitudeIndex) / 10
        let north = Double(latitudeIndex + 1) / 10
        let west = Double(longitudeIndex) / 10
        let east = Double(longitudeIndex + 1) / 10
        let nearest = Coordinate(latitude: min(max(coordinate.latitude, south), north),
                                 longitude: min(max(coordinate.longitude, west), east))
        return Self.haversine(coordinate, nearest)
    }

    private static let earthRadius: Double = 6_371_000

    private static func haversine(_ first: Coordinate, _ second: Coordinate) -> Double {
        let phi1 = first.latitude * .pi / 180
        let phi2 = second.latitude * .pi / 180
        let deltaPhi = phi2 - phi1
        let deltaLambda = (second.longitude - first.longitude) * .pi / 180
        let chord = sin(deltaPhi / 2) * sin(deltaPhi / 2)
            + cos(phi1) * cos(phi2) * sin(deltaLambda / 2) * sin(deltaLambda / 2)
        return 2 * earthRadius * asin(min(1, chord.squareRoot()))
    }
}
