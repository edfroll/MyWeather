import Foundation

/// A Geocoding search result (A-27). UX §4 S2 shows `name`, below it "region, country".
public struct City: Sendable, Hashable {
    /// Geocoding id, part of the location key (A-31).
    public let id: Int
    public let name: String
    /// `admin1`.
    public let region: String?
    public let country: String?
    public let coordinate: Coordinate
    /// From the IANA `timezone`.
    public let timeZone: TimeZone
}
