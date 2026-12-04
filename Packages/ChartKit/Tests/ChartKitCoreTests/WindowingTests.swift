import ChartKitCore
import Foundation
import Testing

private func hours(_ value: Double) -> Date {
    Date(timeIntervalSinceReferenceDate: value * 3600)
}

private func interval(_ start: Double, _ end: Double) -> DateInterval {
    DateInterval(start: hours(start), end: hours(end))
}

private let points = (0..<10).map { ChartPoint(date: hours(Double($0)), value: Double($0)) }

private func hoursOf<S: Sequence>(_ slice: S) -> [Double] where S.Element == ChartPoint {
    slice.map { $0.date.timeIntervalSinceReferenceDate / 3600 }
}

@Suite("Windowing")
struct WindowingTests {
    @Test(arguments: [
        (3.0, 5.0, [2.0, 3.0, 4.0, 5.0, 6.0]),
        (3.5, 5.5, [3.0, 4.0, 5.0, 6.0]),
        (-1.0, 20.0, [0.0, 1.0, 2.0, 3.0, 4.0, 5.0, 6.0, 7.0, 8.0, 9.0]),
    ])
    func edgesInsideDataGetNeighbours(_ start: Double, _ end: Double, _ expected: [Double]) {
        #expect(hoursOf(points.slice(covering: interval(start, end), by: \.date)) == expected)
    }

    @Test(arguments: [(-5.0, -2.0, [0.0]), (20.0, 30.0, [9.0])])
    func intervalOutsideDataGivesEdgeElement(_ start: Double, _ end: Double, _ expected: [Double]) {
        #expect(hoursOf(points.slice(covering: interval(start, end), by: \.date)) == expected)
    }

    @Test func equalDatesOnRightEdge() {
        let series = [0.0, 1, 2, 2, 2, 3, 4].map { ChartPoint(date: hours($0), value: $0) }
        #expect(hoursOf(series.slice(covering: interval(0.5, 2), by: \.date)) == [0, 1, 2, 2, 2, 3])
    }

    @Test func emptyCollection() {
        #expect([ChartPoint]().slice(covering: interval(0, 5), by: \.date).isEmpty)
    }

    @Test func sliceOfSlice() {
        let tail = points[4...]
        let slice = tail.slice(covering: interval(0, 5), by: \.date)
        #expect(hoursOf(slice) == [4, 5, 6])
        #expect(slice.startIndex == 4)
    }

    @Test func bandsUseTheSameCall() {
        let bands = (0..<5).map {
            ChartBand(date: hours(Double($0)), min: 0, avg: 1, max: 2, count: 1)
        }
        let slice = bands.slice(covering: interval(1, 2), by: \.date)
        #expect(slice.map { $0.date.timeIntervalSinceReferenceDate / 3600 } == [0, 1, 2, 3])
    }
}
