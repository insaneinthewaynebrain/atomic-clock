import Foundation

/// Gains and losses worked out from manual readings. Same rules as the web app's js/accuracy.js.
public struct AccuracySummary: Sendable, Equatable {
    public struct Step: Sendable, Equatable { public var readingID: String; public var at: Date; public var offset: Double; public var rate: Double? }
    public struct Run: Sendable, Equatable {
        public var steps: [Step]
        public var days: Double { steps.count > 1 ? steps.last!.at.timeIntervalSince(steps.first!.at) / 86400 : 0 }
        public var gain: Double { steps.count > 1 ? steps.last!.offset - steps.first!.offset : 0 }
        public var rate: Double? { days > 0 ? gain / days : nil }
    }
    public var runs: [Run]
    /// Seconds a day since the watch was last set.
    public var currentRate: Double? { runs.last?.rate }
    public var daysMeasured: Double { runs.reduce(0) { $0 + $1.days } }
    /// Seconds a day over every run, longer runs counting for more.
    public var overallRate: Double? {
        let timed = runs.filter { $0.days > 0 }, days = timed.reduce(0) { $0 + $1.days }
        return days > 0 ? timed.reduce(0) { $0 + $1.gain } / days : nil
    }

    public init(_ readings: [Reading]) {
        var runs: [Run] = []
        for r in readings.sorted(by: { $0.at < $1.at }) {
            guard case .manual(let offset, let isZero) = r.source else { continue }
            if isZero || runs.isEmpty { runs.append(Run(steps: [])) }
            var rate: Double?
            if let p = runs[runs.count - 1].steps.last {
                let days = r.at.timeIntervalSince(p.at) / 86400
                if days > 0 { rate = (offset - p.offset) / days }
            }
            runs[runs.count - 1].steps.append(Step(readingID: r.id, at: r.at, offset: offset, rate: rate))
        }
        self.runs = runs
    }

    public enum Health: Sendable, Equatable { case unknown, normal, outOfRange }
    /// Whether the rate is what this kind of movement should manage. A quartz watch that drifts 10 seconds a
    /// day is faulty; an automatic that does is ordinary, so one limit can't serve both.
    public static func health(rate: Double?, movement: Movement?) -> Health {
        guard let rate else { return .unknown }
        return abs(rate) <= (movement?.isQuartzRegulated == true ? 1 : 15) ? .normal : .outOfRange
    }
}
