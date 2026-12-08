import Foundation
import Testing
import WeatherCore

private let hour: TimeInterval = 3600

private func ramp(_ count: Int, from base: Float = 0) -> [Float] {
    (0..<count).map { base + Float($0) }
}

private func archivePart(start: Date, values: [Float]) throws -> HourlyGrid {
    let columns = Dictionary(uniqueKeysWithValues: HistoryAssembler.archiveMetrics.map { ($0, values) })
    return try grid(start: start, columns: columns)
}

private func uvPart(start: Date, values: [Float]) throws -> HourlyGrid {
    try grid(start: start, metric: .uvIndex, values: values)
}

struct HistoryAssemblerTests {
    /// 2026-11-04 00:00 UTC.
    private let origin = Date(timeIntervalSince1970: 1_793_750_400)
    private let farFuture = Date(timeIntervalSince1970: 1_900_000_000)
    private var twoDays: DateInterval { DateInterval(start: origin, duration: 48 * hour) }

    @Test func seamWithoutDuplicateOrSkip() throws {
        // Two adjacent archive parts (a month boundary): moments 0…23 and 24…48.
        let archive = [try archivePart(start: origin, values: ramp(24)),
                       try archivePart(start: origin + 24 * hour, values: ramp(25, from: 24)),
                      ]
        let uvParts = [try uvPart(start: origin, values: ramp(49))]
        let history = try HistoryAssembler.assemble(archive: archive, uv: uvParts, range: twoDays, now: farFuture)
        #expect(history.grid.start == origin)
        #expect(history.grid.count == 49) // the end moment is in (D-2)
        for index in 0..<49 {
            #expect(history.grid.value(.temperature, at: index) == Float(index))
            #expect(history.grid.value(.uvIndex, at: index) == Float(index))
        }
        #expect(history.grid.metrics == Set(HistoryAssembler.archiveMetrics + [.uvIndex]))
        #expect(history.gaps.isEmpty)
    }

    @Test func laterPartWinsOnOverlap() throws {
        let archive = [try archivePart(start: origin, values: ramp(31)), // up to 06:00 of day 2
                       try archivePart(start: origin + 24 * hour, values: ramp(25, from: 100)),
                      ]
        let uvParts = [try uvPart(start: origin, values: ramp(49))]
        let history = try HistoryAssembler.assemble(archive: archive, uv: uvParts, range: twoDays, now: farFuture)
        #expect(history.grid.count == 49)
        #expect(history.grid.value(.temperature, at: 23) == 23)
        #expect(history.grid.value(.temperature, at: 24) == 100)
        #expect(history.grid.value(.temperature, at: 30) == 106)
        #expect(history.grid.value(.temperature, at: 48) == 124)
        #expect(history.gaps.isEmpty)
    }

    @Test func uvMissingOnPartOfRange() throws {
        let archive = [try archivePart(start: origin, values: ramp(49))]
        let uvParts = [try uvPart(start: origin + 24 * hour, values: ramp(25))]
        let history = try HistoryAssembler.assemble(archive: archive, uv: uvParts, range: twoDays, now: farFuture)
        let uvGap = SourceGap(interval: DateInterval(start: origin, end: origin + 24 * hour), metrics: [.uvIndex])
        #expect(history.gaps == [uvGap])
        #expect(history.grid.value(.uvIndex, at: 23) == nil)
        #expect(history.grid.value(.uvIndex, at: 24) == 0)
        for metric in HistoryAssembler.archiveMetrics {
            #expect(history.grid.value(metric, at: 23) == 23)
        }
    }

    @Test func sourceWithoutPartsIsOneGap() throws {
        let archive = [try archivePart(start: origin, values: ramp(49))]
        let history = try HistoryAssembler.assemble(archive: archive, uv: [], range: twoDays, now: farFuture)
        let uvGap = SourceGap(interval: DateInterval(start: origin, end: origin + 49 * hour), metrics: [.uvIndex])
        #expect(history.gaps == [uvGap])
        #expect(history.grid.metrics.contains(.uvIndex))
        #expect((0..<49).allSatisfy { history.grid.value(.uvIndex, at: $0) == nil })
    }

    @Test func gapsPerRunArchiveFirst() throws {
        // Archive parts 0…10 and 20…48 (a hole between them), uv only 30…48.
        let archive = [
            try archivePart(start: origin, values: ramp(11)),
            try archivePart(start: origin + 20 * hour, values: ramp(29)),
        ]
        let uvParts = [try uvPart(start: origin + 30 * hour, values: ramp(19))]
        let history = try HistoryAssembler.assemble(archive: archive, uv: uvParts, range: twoDays, now: farFuture)
        let archiveGap = SourceGap(interval: DateInterval(start: origin + 11 * hour, end: origin + 20 * hour),
                                   metrics: Set(HistoryAssembler.archiveMetrics))
        let uvGap = SourceGap(interval: DateInterval(start: origin, end: origin + 30 * hour), metrics: [.uvIndex])
        #expect(history.gaps == [archiveGap, uvGap])
    }

    @Test func nullInsidePartIsNotGap() throws {
        var values = ramp(49)
        values[10] = .nan
        let archive = [try archivePart(start: origin, values: values)]
        let uvParts = [try uvPart(start: origin, values: ramp(49))]
        let history = try HistoryAssembler.assemble(archive: archive, uv: uvParts, range: twoDays, now: farFuture)
        #expect(history.grid.value(.temperature, at: 10) == nil)
        #expect(history.gaps.isEmpty)
    }

    @Test func gridShiftNotWholeHourThrows() throws {
        let archive = [try archivePart(start: origin, values: ramp(49))]
        let uvParts = [try uvPart(start: origin, values: ramp(49))]
        let halfHourUV = [try uvPart(start: origin + 1800, values: ramp(48))]
        #expect(throws: WeatherError.decoding) {
            try HistoryAssembler.assemble(archive: archive, uv: halfHourUV, range: twoDays, now: farFuture)
        }
        let minuteArchive = [try archivePart(start: origin + 3 * hour + 60, values: ramp(10))]
        #expect(throws: WeatherError.decoding) {
            try HistoryAssembler.assemble(archive: minuteArchive, uv: uvParts, range: twoDays, now: farFuture)
        }
    }

    @Test func partWithoutSourceMetricThrows() throws {
        let temperatureOnly = try grid(start: origin, metric: .temperature, values: ramp(49))
        #expect(throws: WeatherError.decoding) {
            try HistoryAssembler.assemble(archive: [temperatureOnly], uv: [], range: twoDays, now: farFuture)
        }
    }

    @Test func emptyBeforeRangeStarts() throws {
        let archive = [try archivePart(start: origin, values: ramp(49))]
        let history = try HistoryAssembler.assemble(archive: archive, uv: [], range: twoDays, now: origin - hour)
        #expect(history.grid.count == .zero) // `.zero`, not `0`: swiftlint empty_count
        #expect(history.gaps.isEmpty)
        let empty = DateInterval(start: origin, duration: 0)
        let none = try HistoryAssembler.assemble(archive: archive, uv: [], range: empty, now: farFuture)
        #expect(none.grid.count == .zero)
    }

    @Test func cutAtCurrentHourInLocationZone() throws {
        // Mumbai, +05:30: grid moments are on :30 UTC.
        let archive = try OpenMeteoDecoding.decodeArchive(Fixture.data("archive-mumbai-recent")).hourly
        let uvGrid = try OpenMeteoDecoding.decodeHistoricalUV(Fixture.data("historical-forecast-mumbai-recent"))
        let range = DateInterval(start: Date(timeIntervalSince1970: 1_793_730_600), // 04.11 00:00 IST
                                 end: Date(timeIntervalSince1970: 1_794_508_200))              // 13.11 00:00 IST
        let now = Date(timeIntervalSince1970: 1_794_504_268) // 12.11 22:54:28 IST, fixture fetch time
        let history = try HistoryAssembler.assemble(archive: [archive], uv: [uvGrid], range: range, now: now)
        #expect(history.grid.count == 215)
        #expect(history.grid.date(at: 214) == Date(timeIntervalSince1970: 1_794_501_000)) // 22:00 IST = 16:30 UTC
        #expect(history.gaps.isEmpty)
        for index in [0, 107, 214] {
            #expect(history.grid.value(.temperature, at: index) == archive.value(.temperature, at: index))
            #expect(history.grid.value(.uvIndex, at: index) == uvGrid.value(.uvIndex, at: index))
        }
    }

    @Test func aucklandArchiveEndsBeforeCurrentHour() throws {
        // Archive end_date 12.11 (UTC "today", A-22): last hour 12.11 23:00 NZDT. UV runs to 13.11 23:00.
        let archive = try OpenMeteoDecoding.decodeArchive(Fixture.data("archive-auckland-recent")).hourly
        let uvGrid = try OpenMeteoDecoding.decodeHistoricalUV(Fixture.data("historical-forecast-auckland-end-today"))
        let range = DateInterval(start: Date(timeIntervalSince1970: 1_794_394_800), // 12.11 00:00 NZDT
                                 end: Date(timeIntervalSince1970: 1_794_567_600))   // 14.11 00:00 NZDT
        let now = Date(timeIntervalSince1970: 1_794_504_274) // 13.11 06:24:34 NZDT
        let history = try HistoryAssembler.assemble(archive: [archive], uv: [uvGrid], range: range, now: now)
        #expect(history.grid.count == 31) // 12.11 00:00 … 13.11 06:00
        let archiveGap = SourceGap(
            interval: DateInterval(start: Date(timeIntervalSince1970: 1_794_481_200),  // 13.11 00:00 NZDT
                                   end: Date(timeIntervalSince1970: 1_794_506_400)),   // 13.11 07:00 NZDT
            metrics: Set(HistoryAssembler.archiveMetrics))
        #expect(history.gaps == [archiveGap])
        #expect(history.grid.value(.temperature, at: 23) != nil)
        #expect(history.grid.value(.temperature, at: 24) == nil)
        #expect(history.grid.value(.uvIndex, at: 30) != nil)
    }
}
