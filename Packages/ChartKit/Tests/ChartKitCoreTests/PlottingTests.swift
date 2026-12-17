import ChartKitCore
import Foundation
import Testing

private func hours(_ value: Double) -> Date {
    Date(timeIntervalSinceReferenceDate: value * 3600)
}

/// One point per hour from hour 0.
private func line(_ values: [Double?]) -> [ChartPoint] {
    values.enumerated().map { ChartPoint(date: hours(Double($0.offset)), value: $0.element) }
}

private func plotted(_ pairs: [(Double, Double)]) -> [PlottedPoint] {
    pairs.map { PlottedPoint(date: hours($0.0), value: $0.1) }
}

/// One band per day from day 0 with the given maxima.
private func bands(_ maxima: [Double]) -> [ChartBand] {
    maxima.enumerated().map {
        ChartBand(date: hours(Double($0.offset) * 24), min: 0, avg: 0, max: $0.element, count: 1)
    }
}

@Suite("Plotting")
struct PlottingTests {
    @Test func runsSplitAtBreaks() {
        let runs = line([1, 2, nil, 3, .nan, .infinity, 4, 5]).runs()
        #expect(runs == [plotted([(0, 1), (1, 2)]), plotted([(3, 3)]), plotted([(6, 4), (7, 5)])])
    }

    @Test func runsWithoutValues() {
        #expect(line([nil, nil]).runs().isEmpty)
        #expect([ChartPoint]().runs().isEmpty)
    }

    /// The ticket's acceptance test (A-17): points at or above the threshold in the window.
    @Test func pointsAtOrAboveThresholdInWindow() {
        let series = line([10, 16, 15, 14.9, nil, 20, 30, 15])
        let window = DateInterval(start: hours(1), end: hours(5))
        // The window slice is hours 0…6: the neighbours on both sides are included (A-12, D-4 of MW-36).
        let selected = series.slice(covering: window, by: \.date).atOrAbove(15)
        #expect(selected == plotted([(1, 16), (2, 15), (5, 20), (6, 30)]))
    }

    @Test func decimatedPeakKeepsItsMarker() throws {
        let series = line((0..<1000).map { Double?($0 == 500 ? 25 : 10) })
        let visible = DateInterval(start: hours(0), end: hours(1000))
        let decimation = try #require(Decimation(visible: visible, plotWidth: 10, density: 1))
        #expect(decimation.points(series).atOrAbove(15) == plotted([(500, 25)]))
    }

    @Test func bandsAtOrAboveByMaximum() {
        #expect(bands([14, 15, .nan, 20]).atOrAbove(15).map(\.max) == [15, 20])
    }

    @Test(arguments: [Double.nan, .infinity, -.infinity])
    func nonFiniteThresholdSelectsNothing(_ threshold: Double) {
        #expect(line([1, 100]).atOrAbove(threshold).isEmpty)
        #expect(bands([1, 100]).atOrAbove(threshold).isEmpty)
    }

    @Test func indexKeepsItsContent() {
        let series = LineSeries(
            key: 1, side: .leading, segments: [ChartSegment(elements: line([1, 2]))], threshold: 15
        )
        let content = ChartContent<Int>.lines([series], decorations: LineDecorations())
        let options = AxisOptions(labelFractionDigits: 0)
        let index = ChartDataIndex(
            content: content, calendar: Calendar(identifier: .gregorian), leading: options, trailing: options
        )
        #expect(index.content == content)
    }
}
