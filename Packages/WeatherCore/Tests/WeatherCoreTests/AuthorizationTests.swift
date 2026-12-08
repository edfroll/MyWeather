import CoreLocation
import Testing
import WeatherCore

struct AuthorizationTests {
    @Test(arguments: [
        (CLAuthorizationStatus.notDetermined, Authorization.notDetermined),
        (.restricted, .denied),
        (.denied, .denied),
        (.authorizedAlways, .authorized),
    ])
    func mapsStatus(_ status: CLAuthorizationStatus, to expected: Authorization) {
        #expect(Authorization(status) == expected)
    }

    // `.authorizedWhenInUse` is unavailable on macOS, where `swift test` runs, so it is built from its raw value.
    @Test func whenInUseIsAuthorized() throws {
        let whenInUse = try #require(CLAuthorizationStatus(rawValue: 4))
        #expect(Authorization(whenInUse) == .authorized)
    }

    @Test func unknownStatusIsDenied() throws {
        let unknown = try #require(CLAuthorizationStatus(rawValue: 99))
        #expect(Authorization(unknown) == .denied)
    }
}
