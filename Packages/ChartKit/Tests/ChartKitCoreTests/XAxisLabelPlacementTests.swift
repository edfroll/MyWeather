import ChartKitCore
import Foundation
import Testing

private func place(_ centers: [Double], width: Double, ordinals: [Int], row: Double = 300) -> [Double?] {
    XAxisLabelPlacement.leadingEdges(
        centers: centers,
        widths: Array(repeating: width, count: centers.count),
        ordinals: ordinals,
        rowWidth: row,
        minimumGap: 4
    )
}

@Suite("X axis label placement")
struct XAxisLabelPlacementTests {
    @Test func everyLabelFitsCentred() {
        #expect(place([50, 100, 150], width: 20, ordinals: [0, 1, 2]) == [40, 90, 140])
    }

    @Test func edgeLabelsStayInsideRow() {
        #expect(place([5, 100, 295], width: 20, ordinals: [0, 1, 2]) == [0, 90, 280])
    }

    @Test func collisionThinsToEverySecondStep() {
        let centers: [Double] = [20, 60, 100, 140, 180, 220, 260]
        #expect(place(centers, width: 40, ordinals: Array(10...16)) == [0, nil, 80, nil, 160, nil, 240])
    }

    @Test func panKeepsTheSameSteps() {
        let centers: [Double] = [20, 60, 100, 140, 180, 220, 260]
        #expect(place(centers, width: 40, ordinals: Array(11...17)) == [nil, 40, nil, 120, nil, 200, nil])
    }

    @Test func negativeOrdinalsThinByTheSameRule() {
        let centers: [Double] = [20, 60, 100, 140, 180]
        #expect(place(centers, width: 40, ordinals: Array(-2...2)) == [0, nil, 80, nil, 160])
    }

    @Test func tooWideShowsFirstOnly() {
        #expect(place([100, 200], width: 250, ordinals: [0, 1]) == [0, nil])
    }

    @Test func emptyInput() {
        #expect(place([], width: 20, ordinals: []).isEmpty)
    }

    @Test func consecutiveDaysGetConsecutiveOrdinals() throws {
        var moscow = Calendar(identifier: .gregorian)
        moscow.timeZone = try #require(TimeZone(identifier: "Europe/Moscow"))
        let start = try #require(moscow.date(from: DateComponents(year: 2026, month: 12, day: 14)))
        let next = try #require(moscow.date(byAdding: .day, value: 1, to: start))
        let first = XAxisGranularity.day.ordinal(of: start, in: moscow)
        #expect(XAxisGranularity.day.ordinal(of: next, in: moscow) == first + 1)
    }

    @Test func edgeClampHidesOnlyTheEdgeLabel() {
        let centers: [Double] = [10, 50, 90, 130, 170, 210, 250, 290]
        #expect(
            place(centers, width: 34, ordinals: Array(0...7))
                == [nil, 33, 73, 113, 153, 193, 233, nil]
        )
    }
}
