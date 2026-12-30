import Foundation
import WatchCore

/// Made-up watches, so someone can look round before adding their own.
extension Store {
    static let samplePrefix = "sample-"
    var hasSamples: Bool { saved.watches.contains { $0.id.hasPrefix(Self.samplePrefix) } }
    func removeSamples() { delete(Set(saved.watches.map(\.id).filter { $0.hasPrefix(Self.samplePrefix) })) }

    func addSamples() {
        let list: [(String, String, Movement, Double, Double, Double)] = [
            ("Black Diver", "Black", .automatic, 41, 1450, 2.1), ("Blue GMT", "Blue", .automatic, 40, 2300, -1.4),
            ("Orange Diver", "Orange", .automatic, 42, 640, 5.8), ("Green Field", "Green", .manual, 38, 460, 0.4),
            ("Silver Date", "Silver", .automatic, 39, 2100, 0.9), ("Red Chrono", "Red", .quartz, 40, 390, 0.1),
            ("Sky Diver", "Sky blue", .automatic, 39, 820, 3.2), ("Purple Dress", "Purple", .manual, 37, 510, -4.0),
        ]
        let cal = Calendar.current, now = Date.now, today = CalendarDay(now, calendar: cal)
        for (i, s) in list.enumerated() {
            var w = Watch(id: "\(Self.samplePrefix)\(i)", name: s.0)
            (w.dial, w.movement, w.caseSize, w.price) = (s.1, s.2, s.3, s.4)
            w.strap = s.2 == .manual ? "Brown leather" : i % 2 == 0 ? "Black rubber" : "Steel bracelet"
            w.powerReserveHours = s.2.isQuartzRegulated ? nil : 42
            w.waterResistance = s.0.contains("Diver") ? "200 m" : "50 m"
            w.purchased = today.adding(months: -7 * (i + 1)); w.lastService = today.adding(months: -40); w.serviceEveryYears = 5
            (w.hasBox, w.hasPapers) = (true, i % 3 != 2)
            w.readings = [0, 3, 6].map { d in
                Reading(id: "\(w.id)-r\(d)", at: now.addingTimeInterval(Double(d - 7) * 86400),
                        source: .manual(offset: Double(d) * s.5, isZero: d == 0), synced: true)
            }
            update(w)
        }
        let order = [0, 1, 0, 2, 4, 0, 3, 1, 1, 6, 0, 5, 7, 0, 2]
        for back in stride(from: 75, through: 1, by: -1) where back % 11 != 5 {
            let day = cal.startOfDay(for: cal.date(byAdding: .day, value: -back, to: now)!)
            let on = day.addingTimeInterval(8 * 3600 + Double(back * 37 % 60) * 60)
            putOn("\(Self.samplePrefix)\(order[back % order.count])", at: on)
            takeOff(at: on.addingTimeInterval(Double(6 + back * 5 % 9) * 3600))
        }
        putOn("\(Self.samplePrefix)0", at: max(cal.startOfDay(for: now), now.addingTimeInterval(-3 * 3600)))
    }
}
