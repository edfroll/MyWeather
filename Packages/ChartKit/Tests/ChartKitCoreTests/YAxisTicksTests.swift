import ChartKitCore
import Foundation
import Testing

private func isClose(_ lhs: Double, _ rhs: Double, tolerance: Double = 1e-9) -> Bool {
    abs(lhs - rhs) <= tolerance
}

private func expectTicks(
    _ values: [Double],
    digits: Int,
    cap: Double? = nil,
    maxCount: Int = 5,
    expected: [Double]
) throws {
    let scale = try #require(AxisScale(
        values: values,
        options: AxisOptions(upperCap: cap, labelFractionDigits: digits)
    ))
    let ticks = scale.ticks(maxCount: maxCount)
    #expect(ticks.count == expected.count)
    for (tick, wanted) in zip(ticks, expected) {
        #expect(isClose(tick, wanted))
    }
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

@Suite("Y axis ticks")
struct YAxisTicksTests {
    @Test func integerLabelsSkipTwoAndAHalf() throws {
        try expectTicks([10, 20], digits: 0, expected: [10, 15, 20])
    }

    @Test func stepTen() throws {
        try expectTicks([0, 30], digits: 0, expected: [0, 10, 20, 30])
    }

    @Test func stepTwentyUnderCap() throws {
        try expectTicks([40, 100], digits: 0, cap: 100, expected: [40, 60, 80, 100])
    }

    @Test func pressure() throws {
        try expectTicks([1005, 1020], digits: 0, expected: [1005, 1010, 1015, 1020])
    }

    @Test func millimetres() throws {
        try expectTicks([0, 2.4], digits: 1, expected: [0, 1, 2])
    }

    @Test func inches() throws {
        try expectTicks([0, 0.09], digits: 2, expected: [0, 0.05, 0.1])
    }

    @Test func stepTwentyFive() throws {
        try expectTicks([0, 100], digits: 0, expected: [0, 25, 50, 75, 100])
    }

    @Test func maxCountIsRespected() throws {
        try expectTicks([0, 100], digits: 0, maxCount: 3, expected: [0, 50, 100])
    }

    @Test func noNegativeZero() throws {
        let scale = try #require(AxisScale(values: [-0.0, 0], options: AxisOptions(labelFractionDigits: 0)))
        let ticks = scale.ticks()
        #expect(ticks == [0, 1, 2])
        #expect(try #require(ticks.first).sign == .plus)
    }

    @Test(arguments: [[1e30, 1e30 + 1e10], [1e300, 2e300]])
    func hugeValuesDoNotCrash(values: [Double]) throws {
        let scale = try #require(AxisScale(values: values, options: AxisOptions(labelFractionDigits: 0)))
        let ticks = scale.ticks()
        #expect(ticks.count <= 5)
        for tick in ticks {
            let tolerance = abs(tick) * 1e-9 + 1e-9
            #expect(scale.tickRange.lowerBound - tolerance <= tick && tick <= scale.tickRange.upperBound + tolerance)
        }
    }

    @Test func propertiesOnRandomRanges() throws {
        var generator = SplitMix64(state: 42)
        for _ in 0..<1000 {
            let low = Double.random(in: -1000...1000, using: &generator)
            let width = pow(10, Double.random(in: -3...3, using: &generator))
            let digits = Int.random(in: 0...2, using: &generator)
            let cap: Double? = Bool.random(using: &generator) ? 100 : nil
            let options = AxisOptions(upperCap: cap, labelFractionDigits: digits)
            let scale = try #require(AxisScale(values: [low, low + width], options: options))
            let ticks = scale.ticks()

            let capApplied = scale.tickRange.upperBound < scale.domain.upperBound
            #expect((1...5).contains(ticks.count))
            if !capApplied { #expect(ticks.count >= 2) }
            for tick in ticks {
                #expect(scale.tickRange.lowerBound - 1e-9 <= tick && tick <= scale.tickRange.upperBound + 1e-9)
            }
            guard ticks.count >= 2 else { continue }
            let step = ticks[1] - ticks[0]
            for (previous, next) in zip(ticks, ticks.dropFirst()) {
                #expect(isClose(next - previous, step, tolerance: 1e-7))
            }
            let exponent = floor(log10(step))
            let mantissa = step / pow(10, exponent)
            #expect([1, 2, 2.5, 5, 10].contains { isClose($0, mantissa, tolerance: 1e-6) })
            let ratio = step * pow(10, Double(digits))
            #expect(isClose(ratio, ratio.rounded(), tolerance: 1e-6))
        }
    }
}
