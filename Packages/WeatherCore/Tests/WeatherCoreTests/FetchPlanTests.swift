import Foundation
import Testing
import WeatherCore

struct FetchPlanTests {
    private func zone(_ identifier: String) throws -> TimeZone {
        try #require(TimeZone(identifier: identifier))
    }

    /// 2026-12-07T15:00 MSK.
    private let now = Date(timeIntervalSince1970: 1_796_644_800)
    private let aucklandNow = Date(timeIntervalSince1970: 1_794_504_285) // 2026-11-12T17:24:45Z
    private let longAgo = Date(timeIntervalSince1970: 1_767_225_600) // 2026-01-01T00:00:00Z

    private func midnight(_ month: Int, _ day: Int, _ year: Int = 2026, zone: String = "Europe/Moscow") throws -> Date {
        try localDate(year: year, month: month, day: day, in: calendar(zone))
    }

    private func day(_ month: Int, _ day: Int, _ year: Int = 2026) -> LocalDate {
        LocalDate(year: year, month: month, day: day)
    }

    private func range(_ first: LocalDate, _ last: LocalDate, _ source: HistorySource = .archive) -> FetchRequest {
        FetchRequest(source: source, dates: first...last)
    }

    private func final(_ startMonth: Int, _ startDay: Int, _ endMonth: Int, _ endDay: Int) throws -> ChunkCoverage {
        let end = try midnight(endMonth, endDay)
        return try ChunkCoverage(start: midnight(startMonth, startDay), end: end, finalThrough: end, fetchedAt: longAgo)
    }

    private func tail(fetchedAgo: TimeInterval, finalThrough: Date? = nil, from: (Int, Int) = (12, 1),
                      until: (Int, Int) = (12, 8)) throws -> ChunkCoverage {
        try ChunkCoverage(start: midnight(from.0, from.1), end: midnight(until.0, until.1), finalThrough: finalThrough,
                          fetchedAt: now.addingTimeInterval(-fetchedAgo))
    }

    private func plan(_ source: HistorySource = .archive, requested: DateInterval, covered: [ChunkCoverage] = [],
                      zone: String = "Europe/Moscow", now: Date? = nil) throws -> [FetchRequest] {
        try FetchPlan.requests(for: source, requested: requested, covered: covered, timeZone: self.zone(zone),
                               now: now ?? self.now)
    }

    @Test func productExampleThirtyToThreeSixtyFiveDays() throws { // P1
        let covered = try ChunkCoverage(start: midnight(11, 8), end: midnight(12, 8), finalThrough: midnight(12, 5),
                                        fetchedAt: now.addingTimeInterval(-600))
        let requested = try interval(from: midnight(12, 8, 2025), to: now)
        #expect(try plan(requested: requested, covered: [covered]) == [range(day(12, 7, 2025), day(11, 8))])
    }

    @Test func emptyCacheThirtyDays() throws { // P2
        let requested = try interval(from: midnight(11, 8), to: now)
        #expect(try plan(requested: requested) == [range(day(11, 7), day(12, 7))])
    }

    @Test func holesAtEdgesAndInMiddle() throws { // P3
        let requested = try interval(from: midnight(1, 1), to: midnight(10, 1))
        let covered = try [final(3, 1, 4, 1), final(6, 1, 7, 1)]
        #expect(try plan(requested: requested, covered: covered) == [
            range(day(6, 30), day(10, 1)), range(day(3, 31), day(6, 1)), range(day(12, 31, 2025), day(3, 1))
        ])
    }

    @Test func holesThirteenDaysApartMerge() throws { // P4
        let requested = try interval(from: midnight(3, 1), to: midnight(5, 1))
        #expect(try plan(requested: requested, covered: [final(3, 10, 3, 23)]) == [range(day(2, 28), day(5, 1))])
    }

    @Test func holesFourteenDaysApartStaySeparate() throws { // P4b
        let requested = try interval(from: midnight(3, 1), to: midnight(5, 1))
        #expect(try plan(requested: requested, covered: [final(3, 10, 3, 24)]) == [
            range(day(3, 23), day(5, 1)), range(day(2, 28), day(3, 10))
        ])
    }

    @Test(arguments: [HistorySource.archive, .historicalUV])
    func fiveYearsSplitIntoFivePieces(source: HistorySource) throws { // P5
        let requested = try interval(from: midnight(12, 7, 2021), to: now)
        #expect(try plan(source, requested: requested) == [
            range(day(12, 7, 2025), day(12, 7), source), range(day(12, 6, 2024), day(12, 6, 2025), source),
            range(day(12, 6, 2023), day(12, 5, 2024), source), range(day(12, 5, 2022), day(12, 5, 2023), source),
            range(day(12, 6, 2021), day(12, 4, 2022), source),
        ])
    }

    @Test func thirtyDaysToFiveYearsBothSources() throws { // P6
        let requested = try interval(from: midnight(12, 7, 2021), to: now)
        let covered = try tail(fetchedAgo: 300, finalThrough: midnight(12, 5), from: (11, 8), until: (12, 8))
        for source in [HistorySource.archive, .historicalUV] {
            let requests = try plan(source, requested: requested, covered: [covered])
            #expect(requests.count <= 5)
            #expect(requests.allSatisfy { $0.source == source })
            #expect(requests.allSatisfy { $0.dates.lowerBound.days(to: $0.dates.upperBound) + 1 <= 366 })
            #expect(requests.allSatisfy { $0.dates.upperBound <= day(11, 8) })
            #expect(requests.map(\.dates.upperBound) == requests.map(\.dates.upperBound).sorted(by: >))
        }
    }

    @Test(arguments: [HistorySource.archive, .historicalUV])
    func onlyStaleTail(source: HistorySource) throws { // P7
        let covered = try [final(11, 1, 12, 1), tail(fetchedAgo: 7200, finalThrough: midnight(12, 5))]
        let requested = try interval(from: midnight(11, 1), to: now)
        #expect(try plan(source, requested: requested, covered: covered) == [range(day(12, 4), day(12, 7), source)])
    }

    @Test func freshTailIsCovered() throws { // P7b
        let covered = try [final(11, 1, 12, 1), tail(fetchedAgo: 1800, finalThrough: midnight(12, 5))]
        let requested = try interval(from: midnight(11, 1), to: now)
        #expect(try plan(requested: requested, covered: covered) == [])
    }

    @Test func tailExactlyOneHourOldIsStale() throws { // P7c
        let covered = try [final(11, 1, 12, 1), tail(fetchedAgo: 3600, finalThrough: midnight(12, 5))]
        let requested = try interval(from: midnight(11, 1), to: now)
        #expect(try plan(requested: requested, covered: covered) == [range(day(12, 4), day(12, 7))])
    }

    @Test func staleTailWithoutFinalHours() throws { // P7d
        let covered = try tail(fetchedAgo: 7200, finalThrough: nil, from: (12, 5), until: (12, 8))
        let requested = try interval(from: midnight(12, 5), to: now)
        #expect(try plan(requested: requested, covered: [covered]) == [range(day(12, 4), day(12, 7))])
    }

    @Test func aucklandMarginDoesNotReachCoveredDay() throws { // P8
        let start = try midnight(11, 1, zone: "Pacific/Auckland")
        let end = try midnight(11, 13, zone: "Pacific/Auckland")
        let finalThrough = try midnight(11, 11, zone: "Pacific/Auckland")
        let covered = ChunkCoverage(start: start, end: end, finalThrough: finalThrough,
                                    fetchedAt: aucklandNow.addingTimeInterval(-600))
        let requested = DateInterval(start: start, end: aucklandNow)
        let archive = try plan(.archive, requested: requested, covered: [covered], zone: "Pacific/Auckland",
                               now: aucklandNow)
        let uvPlan = try plan(.historicalUV, requested: requested, covered: [covered], zone: "Pacific/Auckland",
                          now: aucklandNow)
        #expect(archive == [])
        #expect(uvPlan == [range(day(11, 12), day(11, 13), .historicalUV)])
    }

    @Test func everythingCovered() throws { // P9
        let requested = try interval(from: midnight(2, 1), to: midnight(6, 1))
        #expect(try plan(requested: requested, covered: [final(1, 1, 7, 1)]) == [])
    }

    @Test func emptyRequest() throws { // P10
        #expect(try plan(requested: DateInterval(start: now, duration: 0)) == [])
    }

    @Test func requestInTheFutureIsClamped() throws { // P11
        let requested = try interval(from: midnight(12, 1), to: midnight(12, 10))
        #expect(try plan(requested: requested) == [range(day(11, 30), day(12, 7))])
    }
}
