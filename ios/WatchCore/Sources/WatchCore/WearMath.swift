import Foundation

public struct WearSummary: Sendable, Equatable {
    public var days: Set<CalendarDay> = []
    public var seconds: TimeInterval = 0
    public var hours: Double { seconds / 3600 }

    /// Days and time a watch was worn within a period.
    public init(_ wears: [Wear], watchID: String, from: Date, to: Date, now: Date, calendar: Calendar) {
        for w in wears where w.watchID == watchID {
            let a = max(w.on, from), b = min(w.off ?? now, to)
            guard b > a else { continue }
            seconds += b.timeIntervalSince(a)
            var d = calendar.startOfDay(for: a)
            while d < b { days.insert(CalendarDay(d, calendar: calendar)); d = calendar.date(byAdding: .day, value: 1, to: d)! }
        }
    }
}

public extension Wear {
    /// Still marked as worn long after anyone would have taken it off, so probably never logged off.
    /// The app should ask, rather than count the hours.
    func looksForgotten(now: Date, after hours: Double = 36) -> Bool { off == nil && now.timeIntervalSince(on) > hours * 3600 }
}

public enum PowerReserve {
    /// When a mechanical watch will stop, counting from when it came off the wrist or was last wound by hand.
    public static func stops(_ w: Watch, wears: [Wear]) -> Date? {
        guard w.movement?.isQuartzRegulated != true, let hours = w.powerReserveHours, hours > 0 else { return nil }
        let mine = wears.filter { $0.watchID == w.id }
        if mine.contains(where: { $0.off == nil }) { return nil }
        guard let from = (mine.compactMap(\.off) + [w.lastWound].compactMap { $0 }).max() else { return nil }
        return from.addingTimeInterval(hours * 3600)
    }
}

public extension Watch {
    var nextService: CalendarDay? {
        guard let lastService, let years = serviceEveryYears, years > 0 else { return nil }
        return lastService.adding(months: Int((years * 12).rounded()))
    }
    var latestValue: ValueEntry? { values.max { $0.day < $1.day } }
}
