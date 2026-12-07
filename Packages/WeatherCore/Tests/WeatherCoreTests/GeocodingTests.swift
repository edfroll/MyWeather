import Foundation
import Testing
import WeatherCore

struct SearchDecodingTests {
    @Test func berlinRussian() throws {
        let cities = try OpenMeteoDecoding.decodeSearch(Fixture.data("geocoding-berlin-ru"))
        #expect(cities.count == 10)
        let first = try #require(cities.first)
        #expect(first.id == 2_950_159)
        #expect(first.name == "Берлин")
        #expect(first.region == "Берлин")
        #expect(first.country == "Германия")
        #expect(first.timeZone.identifier == "Europe/Berlin")
        #expect(first.coordinate == Coordinate(latitude: 52.52437, longitude: 13.41053))
    }

    @Test func berlinEnglish() throws {
        let cities = try OpenMeteoDecoding.decodeSearch(Fixture.data("geocoding-berlin-en"))
        let first = try #require(cities.first)
        #expect(first.id == 2_950_159)
        #expect(first.name == "Berlin")
        #expect(first.region == "State of Berlin")
        #expect(first.country == "Germany")
    }

    @Test func moscowWithoutRegion() throws {
        let cities = try OpenMeteoDecoding.decodeSearch(Fixture.data("geocoding-moscow-ru"))
        #expect(cities.count == 10)
        #expect(cities[0].region == "Москва")
        #expect(cities[5].id == 601_545)
        #expect(cities[5].region == nil)
        #expect(cities[5].country == "Туркменистан")
        #expect(cities.filter { $0.region == nil }.count == 5)
    }

    @Test func springfieldOrder() throws {
        let cities = try OpenMeteoDecoding.decodeSearch(Fixture.data("geocoding-springfield-en"))
        #expect(cities.map(\.id) == [
            4_409_896, 4_250_542, 4_951_788, 4_525_353, 4_659_557,
            4_309_329, 4_224_162, 5_440_032, 5_754_005, 4_787_117,
        ])
        #expect(cities.map(\.region) == [
            "Missouri", "Illinois", "Massachusetts", "Ohio", "Tennessee",
            "Kentucky", "Georgia", "Colorado", "Oregon", "Virginia",
        ])
    }

    @Test func emptyResults() throws {
        #expect(try OpenMeteoDecoding.decodeSearch(Fixture.data("geocoding-empty-en")).isEmpty)
    }

    @Test func missingTimeZone() {
        let json = #"{"results":[{"id":1,"name":"X","latitude":1.0,"longitude":2.0}]}"#
        #expect(throws: WeatherError.decoding) {
            try OpenMeteoDecoding.decodeSearch(Data(json.utf8))
        }
    }

    @Test func unknownTimeZone() {
        let json = #"{"results":[{"id":1,"name":"X","latitude":1.0,"longitude":2.0,"timezone":"Mars/Olympus"}]}"#
        #expect(throws: WeatherError.decoding) {
            try OpenMeteoDecoding.decodeSearch(Data(json.utf8))
        }
    }

    @Test func garbage() {
        #expect(throws: WeatherError.decoding) {
            try OpenMeteoDecoding.decodeSearch(Data("not json".utf8))
        }
    }
}

struct SearchClientTests {
    @Test func sendsTrimmedName() async throws {
        let log = CallLog()
        let client = OpenMeteoClient(transport: StubTransport { request in
            await log.record(request)
            return (try Fixture.data("geocoding-berlin-ru"), try httpResponse(200))
        })
        let cities = try await client.search("  Берлин\n", language: .ru)
        #expect(cities.count == 10)
        let requests = await log.requests
        #expect(requests.count == 1)
        #expect(requests.first?.url == OpenMeteoRequest.search(name: "Берлин", language: .ru).url)
    }

    @Test func blankNameMakesNoRequest() async throws {
        let log = CallLog()
        let client = OpenMeteoClient(transport: StubTransport { request in
            await log.record(request)
            return (try Fixture.data("geocoding-berlin-en"), try httpResponse(200))
        })
        #expect(try await client.search("   ", language: .en).isEmpty)
        #expect(await log.requests.isEmpty)
    }

    @Test func rateLimited() async {
        let client = OpenMeteoClient(transport: StubTransport { request in
            (try Fixture.data("error-429"), try httpResponse(429, url: request.url ?? URL(fileURLWithPath: "/")))
        })
        await #expect(throws: WeatherError.rateLimited) {
            try await client.search("Berlin", language: .en)
        }
    }
}

struct SearchLanguageTests {
    @Test(arguments: [
        (["ru"], SearchLanguage.ru),
        (["ru-RU"], .ru),
        (["en"], .en),
        (["de", "ru"], .en),
        ([], .en),
    ])
    func fromPreferredLocalizations(_ localizations: [String], expected: SearchLanguage) {
        #expect(SearchLanguage(preferredLocalizations: localizations) == expected)
    }
}
