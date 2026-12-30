import SwiftUI
import WatchCore

extension Double {
    /// "+2.1", "−0.4", "0.0"
    var signed: String {
        let r = (self * 10).rounded() / 10
        return (r > 0 ? "+" : r < 0 ? "−" : "") + abs(r).formatted(.number.precision(.fractionLength(1)))
    }
}
extension CalendarDay {
    var date: Date { Calendar.current.date(from: DateComponents(year: year, month: month, day: day, hour: 12)) ?? .now }
    var text: String { date.formatted(.dateTime.day().month(.wide).year()) }
}
extension Movement {
    var title: String {
        switch self {
        case .automatic: "Automatic"
        case .manual: "Hand-wound"
        case .quartz: "Quartz"
        case .solar: "Solar"
        case .springdrive: "Spring drive"
        case .kinetic: "Kinetic"
        case .other: "Other"
        }
    }
}

struct AccuracyNote {
    var rate: Double?
    var text: String
    init(_ w: Watch) {
        let s = AccuracySummary(w.readings), quartz = w.movement?.isQuartzRegulated == true
        let steps = s.runs.last?.steps.count ?? 0
        guard let r = s.overallRate else { rate = nil; text = steps == 0 ? "Not checked yet" : "Check again tomorrow"; return }
        rate = r
        // A quartz watch drifts so slowly that a day or two of readings mostly measures the tap, not the watch.
        if quartz && s.daysMeasured < 4 || s.daysMeasured < 0.5 { text = "Too soon to tell" }
        else if AccuracySummary.health(rate: r, movement: w.movement) == .outOfRange { text = quartz ? "Check the battery" : "Could need a service" }
        else { text = abs(r) <= (quartz ? 0.5 : 5) ? "Very good" : "Normal" }
    }
}

struct SectionTitle: View {
    var text: String
    init(_ text: String) { self.text = text }
    var body: some View { Text(text).font(.title3.weight(.semibold)).padding(.top, 8).accessibilityAddTraits(.isHeader) }
}

/// One fact: small label, big answer, short note.
struct Fact: View {
    @Environment(\.look) private var look
    var title: String, value: String, note: String?
    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title).font(.subheadline).opacity(0.8)
            Text(value).font(.title2.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.6)
            Text(note ?? " ").font(.footnote).foregroundStyle(look.accent).lineLimit(1).minimumScaleFactor(0.8)
        }
        .card(14).accessibilityElement(children: .combine)
    }
}

/// Fine tick marks like a bezel, with one tall marker. `position` runs from 0 to 1.
struct TickGauge: View {
    @Environment(\.look) private var look
    var position: Double?
    var body: some View {
        Canvas { g, size in
            let n = 31, step = size.width / CGFloat(n)
            let hit = position.map { Int((min(max($0, 0), 1) * Double(n - 1)).rounded()) }
            for i in 0..<n {
                let x = (CGFloat(i) + 0.5) * step, on = i == hit, middle = i == n / 2
                let fade = 0.25 + 0.6 * (1 - abs(Double(i) - Double(n / 2)) / Double(n / 2))
                g.stroke(Path { $0.move(to: .init(x: x, y: on ? 1 : 12)); $0.addLine(to: .init(x: x, y: middle ? size.height - 1 : size.height - 6)) },
                         with: .color(on ? look.accent : Color.white.opacity(fade * 0.75)),
                         style: .init(lineWidth: on ? 3 : 1.5, lineCap: .round))
            }
        }
        .frame(height: 38).accessibilityHidden(true)
    }
}
