import CoreLocation
import Foundation
import MapKit

/// Name of the place at a coordinate (UX §9 п. 9). `nil` on any failure: the UI then shows "My location" (UX §4 S1).
/// MapKit stays in this file (A-2); no UIKit (A-40). No cache (MW-43/44).
public struct ReverseGeocoder: Sendable {
    public init() {}

    package func placeName(at coordinate: Coordinate, language: SearchLanguage) async -> String? {
        let location = CLLocation(latitude: coordinate.latitude, longitude: coordinate.longitude)
        let locale = Locale(identifier: language.rawValue)
        let name: String?
        if #available(iOS 26, macOS 26, *) {
            name = await mapKitName(of: location, locale: locale)
        } else {
            name = await coreLocationName(of: location, locale: locale)
        }
        guard let name, !name.isEmpty, !Task.isCancelled else { return nil }
        return name
    }

    @available(iOS 26, macOS 26, *)
    private func mapKitName(of location: CLLocation, locale: Locale) async -> String? {
        guard let request = MKReverseGeocodingRequest(location: location) else { return nil }
        request.preferredLocale = locale
        let items = try? await request.mapItems
        return items?.first?.addressRepresentations?.cityName
    }

    /// The geocoder is created per call: it is not Sendable and must not be stored.
    private func coreLocationName(of location: CLLocation, locale: Locale) async -> String? {
        let placemarks = try? await CLGeocoder().reverseGeocodeLocation(location, preferredLocale: locale)
        guard let placemark = placemarks?.first else { return nil }
        return placemark.locality ?? placemark.subAdministrativeArea
    }
}
