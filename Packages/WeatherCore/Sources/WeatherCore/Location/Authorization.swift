import CoreLocation

/// Location permission as the app sees it (A-36, MW-47 D-1). Crosses from the delegate to `AppModel`, so `Sendable`.
public enum Authorization: Sendable, Equatable {
    /// The user has not answered the system prompt yet.
    case notDetermined
    /// No access: denied, restricted by parental controls or MDM, or location services are off.
    case denied
    /// "When In Use" or "Always": both are enough for a foreground weather app.
    case authorized
}

extension Authorization {
    package init(_ status: CLAuthorizationStatus) {
        switch status {
        case .notDetermined:
            self = .notDetermined
        case .restricted, .denied:
            self = .denied
        case .authorizedWhenInUse, .authorizedAlways:
            self = .authorized
        @unknown default:
            // A future status is treated as "no access": never ask for coordinates we may not be allowed to use.
            self = .denied
        }
    }
}
