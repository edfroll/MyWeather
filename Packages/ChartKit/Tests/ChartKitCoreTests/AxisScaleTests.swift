import ChartKitCore
import Foundation
import Testing

private enum TestKey: Hashable, Sendable { case first, second, third }

private func isClose(_ lhs: Double, _ rhs: Double, tolerance: Double = 1e-9) -> Bool {
    abs(lhs - rhs) <= tolerance
}

private func isClose(_ range: ClosedRange<Double>, _ lower: Double, _ upper: Double, tolerance: Double = 1e-9) -> Bool {
    isClose(range.lowerBound, lower, tolerance: tolerance) && isClose(range.upperBound, upper, tolerance: tolerance)
}

private let integers = AxisOptions(labelFractionDigits: 0)
private let origin = Date(timeIntervalSince1970: 0)

private func makeScale(_ values: [Double], _ options: AxisOptions = integers) throws -> AxisScale {
    try #require(AxisScale(values: values, options: options))
}

private func line(_ key: TestKey, _ side: AxisSide, _ values: [Double?]) -> LineSeries<TestKey> {
    let points = values.enumerated().map { index, value in
        ChartPoint(date: origin.addingTimeInterval(Double(index) * 3600), value: value)
    }
    return LineSeries(key: key, side: side, segments: [ChartSegment(elements: points)])
}

private func lines(_ series: [LineSeries<TestKey>]) -> ChartContent<TestKey> {
    .lines(series, decorations: LineDecorations())
}

@Suite("AxisScale")
struct AxisScaleTests {
    @Test func normalizationIsReversible() throws {
        let scale = try makeScale([10, 20])
        #expect(isClose(scale.domain, 8.5, 21.5))
        for value in [8.5, 10, 15, 20, 21.5, -3, 40] {
            #expect(isClose(scale.value(atNormalized: scale.normalized(value)), value))
        }
        #expect(isClose(scale.normalized(8.5), 0))
        #expect(isClose(scale.normalized(21.5), 1))
    }

    @Test func capAtHundred() throws {
        let scale = try makeScale([40, 100], AxisOptions(upperCap: 100, labelFractionDigits: 0))
        #expect(isClose(scale.tickRange, 31, 100))
        #expect(isClose(scale.domain.upperBound, 105.52))
        #expect(isClose(scale.normalized(100), 1 / 1.08))
        #expect(try #require(scale.ticks().max()) <= 100)
    }

    @Test func capNotReached() throws {
        let scale = try makeScale([30, 60], AxisOptions(upperCap: 100, labelFractionDigits: 0))
        #expect(isClose(scale.domain, 25.5, 64.5))
        #expect(isClose(scale.tickRange, 25.5, 64.5))
    }

    @Test func dataAboveCapIgnoresCap() throws {
        let scale = try makeScale([40, 105], AxisOptions(upperCap: 100, labelFractionDigits: 0))
        #expect(isClose(scale.domain, scale.tickRange.lowerBound, scale.tickRange.upperBound))
        #expect(isClose(scale.domain.upperBound, 114.75))
        #expect(scale.normalized(105) < 1)
    }

    @Test func constantSeriesAtCap() throws {
        let scale = try makeScale([100, 100], AxisOptions(upperCap: 100, labelFractionDigits: 0))
        #expect(isClose(scale.tickRange, 98.7, 100))
        #expect(scale.ticks() == [99, 100])
    }

    @Test func constantZero() throws {
        let scale = try makeScale([0, 0, 0])
        #expect(isClose(scale.domain, -0.3, 2.3))
        #expect(scale.ticks() == [0, 1, 2])
    }

    @Test func constantSeries() throws {
        #expect(isClose(try makeScale([20]).domain, 18.7, 21.3))
    }

    @Test func narrowNonNegative() throws {
        #expect(isClose(try makeScale([0.3, 0.5]).domain, -0.3, 2.3))
    }

    @Test func constantNegative() throws {
        #expect(isClose(try makeScale([-3]).domain, -4.3, -1.7))
    }

    @Test func narrowWithOneFractionDigit() throws {
        let scale = try makeScale([0, 2.4], AxisOptions(labelFractionDigits: 1))
        #expect(isClose(scale.domain, -0.36, 2.76))
    }

    @Test func skipsNonFiniteValues() throws {
        let scale = try makeScale([.nan, 10, .infinity, 20, -.infinity])
        #expect(isClose(scale.domain, 8.5, 21.5))
    }

    @Test(arguments: [[Double](), [Double.nan]])
    func noFiniteValuesGiveNoScale(values: [Double]) {
        #expect(AxisScale(values: values, options: integers) == nil)
    }

    @Test func sideSharesOneScale() throws {
        let scales = AxisScales(
            content: lines([
                line(.first, .leading, [0, 10]),
                line(.second, .leading, [20, 30]),
                line(.third, .trailing, [1000, 1010]),
            ]),
            leading: integers,
            trailing: integers
        )
        #expect(isClose(try #require(scales.leading).domain, -4.5, 34.5))
        #expect(isClose(try #require(scales.trailing).domain, 998.5, 1011.5))
        #expect(scales[.leading] == scales.leading)
    }

    @Test func nilPointsDoNotAffectScale() throws {
        let scales = AxisScales(
            content: lines([line(.first, .leading, [nil, 10, nil, 20])]),
            leading: integers,
            trailing: integers
        )
        #expect(isClose(try #require(scales.leading).domain, 8.5, 21.5))
    }

    @Test func sideWithoutSeriesHasNoScale() {
        let scales = AxisScales(
            content: lines([line(.first, .leading, [1, 2])]),
            leading: integers,
            trailing: integers
        )
        #expect(scales.trailing == nil)
        #expect(scales[.trailing] == nil)
    }

    @Test func bandsUseMinAndMax() throws {
        let bands = [
            ChartBand(date: origin, min: 5, avg: 8, max: 11, count: 3),
            ChartBand(date: origin.addingTimeInterval(3600), min: 2, avg: 10, max: 20, count: 3),
        ]
        let series = BandSeries(key: TestKey.first, side: .leading, segments: [ChartSegment(elements: bands)])
        let scales = AxisScales(content: .bands([series]), leading: integers, trailing: integers)
        #expect(isClose(try #require(scales.leading).domain, -0.7, 22.7))
    }

    @Test func sideOptionsAreIndependent() throws {
        let scales = AxisScales(
            content: lines([line(.first, .leading, [40, 100]), line(.second, .trailing, [40, 100])]),
            leading: AxisOptions(upperCap: 100, labelFractionDigits: 0),
            trailing: integers
        )
        let leading = try #require(scales.leading)
        let trailing = try #require(scales.trailing)
        #expect(isClose(leading.tickRange.upperBound, 100))
        #expect(isClose(trailing.domain, trailing.tickRange.lowerBound, trailing.tickRange.upperBound))
        #expect(isClose(trailing.domain, 31, 109))
    }

    @Test func optionsClampInvalidValues() {
        let options = AxisOptions(upperCap: 100, headroom: 0.5, labelFractionDigits: -2)
        #expect(options.headroom == 1)
        #expect(options.labelFractionDigits == 0)
        #expect(AxisOptions(labelFractionDigits: 400).labelFractionDigits == 15)
    }
}
