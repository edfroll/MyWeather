import ChartKitCore
import Foundation
import Testing

private func hours(_ value: Double) -> Date {
    Date(timeIntervalSinceReferenceDate: value * 3600)
}

private func interval(_ start: Double, _ end: Double) -> DateInterval {
    DateInterval(start: hours(start), end: hours(end))
}

private func isClose(_ lhs: Double, _ rhs: Double, tolerance: Double = 1e-9) -> Bool {
    abs(lhs - rhs) <= tolerance
}

private func fourHours() throws -> Decimation {
    try #require(Decimation(visible: interval(0, 40), plotWidth: 10, density: 1))
}

private func series(_ values: [Double?]) -> [ChartPoint] {
    values.enumerated().map { ChartPoint(date: hours(Double($0.offset)), value: $0.element) }
}

private func band(_ hour: Double, min: Double, avg: Double, max: Double, count: Int) -> ChartBand {
    ChartBand(date: hours(hour), min: min, avg: avg, max: max, count: count)
}

private struct SplitMix64: RandomNumberGenerator {
    var state: UInt64

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var value = state
        value = (value ^ (value >> 30)) &* 0xBF58_476D_1CE4_E5B9
        value = (value ^ (value >> 27)) &* 0x94D0_49BB_1331_11EB
        return value ^ (value >> 31)
    }
}

private func randomSeries() -> [ChartPoint] {
    var generator = SplitMix64(state: 42)
    return (0..<5000).map {
        ChartPoint(date: hours(Double($0)), value: Double.random(in: -30...40, using: &generator))
    }
}

@Suite("Decimation")
struct DecimationTests {
    @Test func bucketLength() throws {
        let decimation = try #require(Decimation(visible: interval(0, 24), plotWidth: 300, density: 3))
        #expect(isClose(decimation.bucketDuration, 96, tolerance: 1e-6))
    }

    @Test(arguments: [
        (0.0, 3.0), (-1.0, 3.0), (Double.nan, 3.0), (Double.infinity, 3.0),
        (300.0, 0.0), (300.0, -2.0), (-300.0, -3.0),
    ])
    func invalidParametersGiveNil(_ width: Double, _ density: Double) {
        #expect(Decimation(visible: interval(0, 24), plotWidth: width, density: density) == nil)
    }

    @Test func zeroLengthVisibleGivesNil() {
        #expect(Decimation(visible: interval(5, 5), plotWidth: 300, density: 3) == nil)
    }

    @Test func sparseSeriesIsNotThinned() throws {
        let input = (0..<168).map { ChartPoint(date: hours(Double($0)), value: Double($0 % 7)) }
        let decimation = try #require(Decimation(visible: interval(0, 168), plotWidth: 300, density: 3))
        #expect(decimation.points(input) == input)
    }

    @Test func extremaKeepInputOrder() throws {
        let output = try fourHours().points(series([5, 1, 9, 3, 8, 2, 8, 4]))
        let pairs = output.map { ($0.date.timeIntervalSinceReferenceDate / 3600, $0.value) }
        #expect(pairs.map(\.0) == [1, 2, 4, 5])
        #expect(pairs.map { $0.1 } == [1, 9, 8, 2])
    }

    @Test func flatBucketIsOnePoint() throws {
        let output = try fourHours().points(series([3, 3, 3, 3]))
        #expect(output == [ChartPoint(date: hours(0), value: 3)])
    }

    @Test(arguments: [nil, Double.nan])
    func gapStaysGap(_ gap: Double?) throws {
        let output = try fourHours().points(series([5, gap, 1, 9, 3]))
        #expect(output == series([5, nil, 1, 9, 3]))
    }

    @Test(arguments: [
        ([5, nil, nil, .nan, 1] as [Double?], [(0.0, 5.0), (1, nil), (4, 1)] as [(Double, Double?)]),
        ([nil, nil, 5] as [Double?], [(0.0, nil), (2, 5)] as [(Double, Double?)]),
    ])
    func consecutiveBreaksCollapse(_ input: [Double?], _ expected: [(Double, Double?)]) throws {
        let output = try fourHours().points(series(input))
        #expect(output == expected.map { ChartPoint(date: hours($0.0), value: $0.1) })
    }

    @Test func panDoesNotMoveBuckets() throws {
        let input = (0..<40).map { ChartPoint(date: hours(Double($0)), value: Double(($0 * 37) % 11)) }
        let first = try #require(Decimation(visible: interval(0, 40), plotWidth: 10, density: 1))
        let second = try #require(Decimation(visible: interval(2, 42), plotWidth: 10, density: 1))
        #expect(first.points(input) == second.points(input))
        #expect(first.points(input).count < input.count)
    }

    @Test func randomSeriesProperties() throws {
        let input = randomSeries()
        let decimation = try #require(Decimation(visible: interval(0, 5000), plotWidth: 300, density: 3))
        let output = decimation.points(input)
        let inputDates = Set(input.map(\.date))
        #expect(output.allSatisfy { inputDates.contains($0.date) })
        #expect(zip(output, output.dropFirst()).allSatisfy { $0.date < $1.date })

        func key(_ point: ChartPoint) -> Double {
            (point.date.timeIntervalSinceReferenceDate / decimation.bucketDuration).rounded(.down)
        }
        let inputBuckets = Dictionary(grouping: input, by: key)
        let outputBuckets = Dictionary(grouping: output, by: key)
        for (bucketKey, members) in inputBuckets {
            let kept = try #require(outputBuckets[bucketKey])
            #expect(kept.count <= 2)
            let values = members.compactMap(\.value)
            let keptValues = kept.compactMap(\.value)
            #expect(keptValues.contains(try #require(values.min())))
            #expect(keptValues.contains(try #require(values.max())))
        }
        let all = input.compactMap(\.value)
        let kept = output.compactMap(\.value)
        #expect(kept.contains(try #require(all.min())))
        #expect(kept.contains(try #require(all.max())))
    }

    @Test func fewerPointsDuringGesture() throws {
        let input = randomSeries()
        let sharp = try #require(Decimation(visible: interval(0, 5000), plotWidth: 300, density: 3))
        let gesture = try #require(Decimation(visible: interval(0, 5000), plotWidth: 300, density: 1))
        #expect(gesture.points(input).count < sharp.points(input).count)
    }

    @Test func emptyInput() throws {
        let decimation = try fourHours()
        #expect(decimation.points([ChartPoint]()).isEmpty)
        #expect(decimation.bands([ChartBand]()).isEmpty)
    }

    @Test func weightedMeanOnUnequalBuckets() throws {
        let last = band(4, min: 2, avg: 3, max: 4, count: 24)
        let output = try fourHours().bands([
            band(0, min: 1, avg: 10, max: 12, count: 1),
            band(1, min: 5, avg: 20, max: 30, count: 3),
            last,
        ])
        #expect(output.count == 2)
        #expect(output[0].date == hours(0))
        #expect(output[0].min == 1)
        #expect(output[0].max == 30)
        #expect(output[0].count == 4)
        #expect(isClose(output[0].avg, 17.5))
        #expect(output[1] == last)
    }

    @Test func withoutCountsPlainMean() throws {
        let output = try fourHours().bands([
            band(0, min: 0, avg: 10, max: 20, count: 0),
            band(1, min: 0, avg: 20, max: 20, count: 0),
        ])
        #expect(output.count == 1)
        #expect(isClose(output[0].avg, 15))
        #expect(output[0].count == .zero)
    }

    @Test(arguments: [false, true])
    func nonFiniteBandValuesAreSkipped(_ reversed: Bool) throws {
        let broken = band(reversed ? 1 : 0, min: .nan, avg: .nan, max: .nan, count: 24)
        let good = band(reversed ? 0 : 1, min: 5, avg: 10, max: 15, count: 24)
        let output = try fourHours().bands(reversed ? [good, broken] : [broken, good])
        #expect(output.count == 1)
        #expect(isClose(output[0].min, 5))
        #expect(isClose(output[0].avg, 10))
        #expect(isClose(output[0].max, 15))
        #expect(output[0].count == 24)
    }

    @Test func oneBandPerBucketInOrder() throws {
        let input = (0..<30).map { band(Double($0), min: 0, avg: 1, max: 2, count: 1) }
        let output = try fourHours().bands(input)
        #expect(output.count == 8)
        #expect(output.map { $0.date.timeIntervalSinceReferenceDate / 3600 } == [0, 4, 8, 12, 16, 20, 24, 28])
    }
}
