import ChartKitCore
import Foundation
import Testing

private let origin = Date(timeIntervalSince1970: 0)

private func hour(_ value: Double) -> Date {
    origin.addingTimeInterval(value * 3600)
}

private struct SplitMix64: RandomNumberGenerator {
    var state: UInt64

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var result = state
        result = (result ^ (result >> 30)) &* 0xBF58_476D_1CE4_E5B9
        result = (result ^ (result >> 27)) &* 0x94D0_49BB_1331_11EB
        return result ^ (result >> 31)
    }
}

@Suite("Binary search")
struct BinarySearchTests {
    private let dates = [hour(0), hour(1), hour(1), hour(3)]

    @Test func emptyCollection() {
        let empty: [Date] = []
        #expect(empty.firstIndex(onOrAfter: hour(0)) { $0 } == 0)
    }

    @Test func beforeFirst() {
        #expect(dates.firstIndex(onOrAfter: hour(-1)) { $0 } == 0)
    }

    @Test func afterLast() {
        #expect(dates.firstIndex(onOrAfter: hour(4)) { $0 } == 4)
    }

    @Test func exactHit() {
        #expect(dates.firstIndex(onOrAfter: hour(3)) { $0 } == 3)
    }

    @Test func between() {
        #expect(dates.firstIndex(onOrAfter: hour(2)) { $0 } == 3)
    }

    @Test func equalDatesReturnTheFirst() {
        #expect(dates.firstIndex(onOrAfter: hour(1)) { $0 } == 1)
    }

    @Test func sliceKeepsBaseIndices() {
        let slice = dates[1...]
        #expect(slice.firstIndex(onOrAfter: hour(3)) { $0 } == 3)
    }

    @Test func keyThroughClosure() {
        let points = [ChartPoint(date: hour(0), value: 1), ChartPoint(date: hour(2), value: 2)]
        #expect(points.firstIndex(onOrAfter: hour(1), by: \.date) == 1)
    }

    @Test func matchesLinearSearchOnRandomArrays() {
        var generator = SplitMix64(state: 42)
        for _ in 0..<200 {
            let length = Int.random(in: 0...50, using: &generator)
            let sorted = (0..<length).map { _ in Int.random(in: 0...30, using: &generator) }.sorted()
            let array = sorted.map { hour(Double($0)) }
            let query = hour(Double(Int.random(in: -2...32, using: &generator)))
            let expected = array.firstIndex { $0 >= query } ?? array.endIndex
            #expect(array.firstIndex(onOrAfter: query) { $0 } == expected)
        }
    }
}
