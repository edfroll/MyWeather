import CoreLocation

/// Why `currentCoordinate()` failed (MW-47 D-4). Cancellation of the caller is a plain `CancellationError`.
public enum LocationError: Error, Sendable, Equatable {
    /// Permission is missing, or was revoked while searching (iOS 18+).
    case notAuthorized
    /// No coordinate within 15 seconds.
    case timeout
    /// Location updates ended without a coordinate.
    case unavailable
}

/// Device location for the geolocation page (A-36). The only main-actor type in `WeatherCore` (A-38).
///
/// Why the main actor: `CLLocationManager` delivers delegate callbacks on the run loop of the thread that created it.
/// The main thread always runs one. An `actor` owning the manager would not work: its executor has no run loop, and
/// the callbacks would never arrive.
@MainActor
public final class LocationService {
    /// Authorization changes, starting with the current status right after `init` (MW-47 D-5).
    /// Exactly one consumer — `AppModel` (A-36, A-37): a second iterator would not get a copy, the values would be
    /// split between the two.
    public let authorization: AsyncStream<Authorization>

    private static let timeout: Duration = .seconds(15)

    private let manager: CLLocationManager
    /// `CLLocationManager.delegate` is weak: the service keeps the delegate alive.
    private let delegate: AuthorizationDelegate

    public init() {
        let (stream, continuation) = AsyncStream.makeStream(
            of: Authorization.self,
            bufferingPolicy: .bufferingNewest(1)
        )
        authorization = stream
        delegate = AuthorizationDelegate(continuation: continuation)
        manager = CLLocationManager()
        manager.delegate = delegate
    }

    /// Shows the system prompt if the user has not answered yet. The answer arrives through `authorization`.
    public func requestWhenInUseAuthorization() {
        manager.requestWhenInUseAuthorization()
    }

    /// The first live coordinate, then location updates stop.
    /// Throws `LocationError.notAuthorized` at once without permission, `.timeout` after 15 seconds.
    public func currentCoordinate() async throws -> Coordinate {
        // Without permission `liveUpdates()` stays silent on iOS 17 and would only end by timeout (MW-47 D-3).
        guard Authorization(manager.authorizationStatus) == .authorized else {
            throw LocationError.notAuthorized
        }
        let timeout = Self.timeout
        return try await withThrowingTaskGroup(of: Coordinate.self) { group in
            group.addTask { try await LocationService.firstLiveCoordinate() }
            group.addTask {
                try await Task.sleep(for: timeout)
                throw LocationError.timeout
            }
            // The first finished child wins; the other one is cancelled instead of being awaited.
            defer { group.cancelAll() }
            guard let coordinate = try await group.next() else {
                throw LocationError.unavailable
            }
            return coordinate
        }
    }

    /// Runs off the main actor (`@concurrent`, A-38): it needs neither the service nor the manager.
    /// Returning from the loop cancels the live updates.
    @concurrent
    nonisolated private static func firstLiveCoordinate() async throws -> Coordinate {
        for try await update in CLLocationUpdate.liveUpdates() {
            if #available(iOS 18, macOS 15, *), isDenied(update) {
                throw LocationError.notAuthorized
            }
            // iOS 17 may deliver updates without a location (for example, `isStationary`).
            if let location = update.location {
                return Coordinate(latitude: location.coordinate.latitude, longitude: location.coordinate.longitude)
            }
        }
        try Task.checkCancellation()
        throw LocationError.unavailable
    }

    /// The same three "no access" cases as `Authorization.denied` (MW-47 D-1, D-3).
    @available(iOS 18, macOS 15, *)
    nonisolated private static func isDenied(_ update: CLLocationUpdate) -> Bool {
        update.authorizationDenied || update.authorizationDeniedGlobally || update.authorizationRestricted
    }
}

/// Turns delegate callbacks into `AsyncStream` values (A-36).
///
/// Why `nonisolated`: the manager is created on the main thread, so CoreLocation calls this delegate there, but the
/// compiler cannot know that — the protocol has no actor annotation. The method touches no main-actor state, so it
/// needs no isolation at all.
///
/// Why the `Continuation` may cross from here to the main actor's consumer: `AsyncStream.Continuation` is `Sendable`
/// (`yield` is thread-safe by design), and it is the delegate's only stored property, a `let`. There is no shared
/// mutable state, so no `@unchecked Sendable`, `nonisolated(unsafe)` or `@preconcurrency` is needed (A-39).
private final class AuthorizationDelegate: NSObject, CLLocationManagerDelegate {
    private let continuation: AsyncStream<Authorization>.Continuation

    init(continuation: AsyncStream<Authorization>.Continuation) {
        self.continuation = continuation
        super.init()
    }

    deinit {
        // The service owns the delegate: when it goes away, the consumer's `for await` ends.
        continuation.finish()
    }

    /// Called right after the manager is created (iOS 14+) and on every change.
    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        continuation.yield(Authorization(manager.authorizationStatus))
    }
}
