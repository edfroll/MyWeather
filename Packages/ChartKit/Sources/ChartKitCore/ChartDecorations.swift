import Foundation

/// A mark at the top edge of a line chart (sunrise, sunset). Its look is the app's view (A-16).
public struct TopMark: Sendable, Hashable {
    public let date: Date
    public let id: Int

    public init(date: Date, id: Int) {
        self.date = date
        self.id = id
    }
}

/// Background intervals (night) and top marks of a line chart (A-16).
public struct LineDecorations: Sendable, Equatable {
    public let backgroundIntervals: [DateInterval]
    public let topMarks: [TopMark]

    public init(backgroundIntervals: [DateInterval] = [], topMarks: [TopMark] = []) {
        self.backgroundIntervals = backgroundIntervals
        self.topMarks = topMarks
    }
}

/// A part of the axis domain without data yet (A-14).
public struct DataGap: Sendable, Equatable {
    public enum Kind: Sendable, Equatable {
        case loading
        case failed
    }

    public let interval: DateInterval
    public let kind: Kind

    public init(interval: DateInterval, kind: Kind) {
        self.interval = interval
        self.kind = kind
    }
}
