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

/// Fine tick marks like a bezel, with one tall marker. `position` runs from 0 to 1.
struct TickGauge: View {
    @Environment(\.look) private var look
    var position: Double?
    var onWhite = false
    var body: some View {
        Canvas { g, size in
            let n = 31, step = size.width / CGFloat(n)
            let hit = position.map { Int((min(max($0, 0), 1) * Double(n - 1)).rounded()) }
            for i in 0..<n {
                let x = (CGFloat(i) + 0.5) * step, on = i == hit, middle = i == n / 2
                let fade = 0.25 + 0.6 * (1 - abs(Double(i) - Double(n / 2)) / Double(n / 2))
                g.stroke(Path { $0.move(to: .init(x: x, y: on ? 1 : 12)); $0.addLine(to: .init(x: x, y: middle ? size.height - 1 : size.height - 6)) },
                         with: .color(on ? marker : (onWhite ? Color.black : .white).opacity(fade * 0.75)),
                         style: .init(lineWidth: on ? 3 : 1.5, lineCap: .round))
            }
        }
        .frame(height: 38).accessibilityHidden(true)
    }
    private var marker: Color { onWhite ? (look == .steel ? .black : Color(hex: 0xE65C00)) : look.accent }
}

struct GaugeTile: View {
    @Environment(\.look) private var look
    var title: String, value: String, note: String, position: Double?
    var white = false
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.subheadline)
            Text(value).font(.title2.weight(.medium)).padding(.top, 6).lineLimit(1).minimumScaleFactor(0.6)
            Text(note).font(.subheadline.weight(.medium)).foregroundStyle(white ? (look == .steel ? Color(hex: 0x4A4D52) : Color(hex: 0xB84700)) : look.accent)
            Spacer(minLength: 4)
            TickGauge(position: position, onWhite: white)
        }
        .foregroundStyle(white ? Color.black : .white)
        .padding(16).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .background(white ? AnyShapeStyle(look == .steel ? AnyShapeStyle(look.fill) : AnyShapeStyle(.white)) : AnyShapeStyle(look.card), in: .rect(cornerRadius: 28))
        .overlay { if !white { RoundedRectangle(cornerRadius: 28).strokeBorder(look.cardEdge) } }
        .accessibilityElement(children: .combine)
    }
}

/// The panel with the dip and grab-bar in its top edge.
nonisolated struct NotchedPanel: Shape {
    func path(in r: CGRect) -> Path {
        Path { p in
            let c: CGFloat = 40, m = r.midX, dip: CGFloat = 22
            p.move(to: .init(x: 0, y: c)); p.addQuadCurve(to: .init(x: c, y: 0), control: .zero)
            p.addLine(to: .init(x: m - 64, y: 0))
            p.addCurve(to: .init(x: m, y: dip), control1: .init(x: m - 36, y: 0), control2: .init(x: m - 28, y: dip))
            p.addCurve(to: .init(x: m + 64, y: 0), control1: .init(x: m + 28, y: dip), control2: .init(x: m + 36, y: 0))
            p.addLine(to: .init(x: r.maxX - c, y: 0)); p.addQuadCurve(to: .init(x: r.maxX, y: c), control: .init(x: r.maxX, y: 0))
            p.addLine(to: .init(x: r.maxX, y: r.maxY - c)); p.addQuadCurve(to: .init(x: r.maxX - c, y: r.maxY), control: .init(x: r.maxX, y: r.maxY))
            p.addLine(to: .init(x: c, y: r.maxY)); p.addQuadCurve(to: .init(x: 0, y: r.maxY - c), control: .init(x: 0, y: r.maxY))
            p.closeSubpath()
        }
    }
}

struct WeekBars: View {
    @Environment(\.look) private var look
    var days: [(label: String, name: String, hours: Double)]
    var highlight: Int
    var body: some View {
        let top = max(days.map(\.hours).max() ?? 0, 1)
        HStack(alignment: .bottom, spacing: 8) {
            ForEach(days.indices, id: \.self) { i in
                VStack(spacing: 6) {
                    RoundedRectangle(cornerRadius: 9).fill(i == highlight ? AnyShapeStyle(look.fill) : AnyShapeStyle(look.bar))
                        .frame(height: max(6, 104 * days[i].hours / top))
                    Text(days[i].label).font(.caption).opacity(0.8)
                }
                .accessibilityElement().accessibilityLabel(days[i].name).accessibilityValue("\(Int(days[i].hours.rounded())) hours")
            }
        }
        .frame(height: 130, alignment: .bottom)
    }
}
