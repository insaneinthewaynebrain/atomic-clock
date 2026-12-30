import SwiftUI
import WatchCore

/// Each day takes the colour of the watch worn longest.
struct CalendarView: View {
    @Environment(Store.self) private var store
    @Environment(\.look) private var look
    @State private var month = Calendar.current.dateInterval(of: .month, for: .now)!.start

    var body: some View {
        let cal = Calendar.current, count = cal.range(of: .day, in: .month, for: month)!.count
        let lead = (cal.component(.weekday, from: month) - cal.firstWeekday + 7) % 7
        let days = (0..<count).map { cal.date(byAdding: .day, value: $0, to: month)! }
        let worn = days.map { $0 > .now ? nil : store.worn(on: $0).watch }
        let isNow = cal.isDate(month, equalTo: .now, toGranularity: .month)
        Page {
            HStack {
                Text(month.formatted(.dateTime.month(.wide).year())).font(.title.weight(.medium)).lineLimit(1).minimumScaleFactor(0.7)
                Spacer()
                Button("Earlier month", systemImage: "chevron.left") { move(-1) }.labelStyle(.iconOnly).frame(width: 44, height: 44)
                Button("Later month", systemImage: "chevron.right") { move(1) }.labelStyle(.iconOnly).frame(width: 44, height: 44).disabled(isNow)
            }
            LazyVGrid(columns: Array(repeating: GridItem(spacing: 5), count: 7), spacing: 5) {
                ForEach(0..<7, id: \.self) { Text(cal.veryShortStandaloneWeekdaySymbols[($0 + cal.firstWeekday - 1) % 7]).font(.caption).opacity(0.7).accessibilityHidden(true) }
                ForEach(0..<lead, id: \.self) { _ in Color.clear.accessibilityHidden(true) }.id("lead-\(month)")
                ForEach(days.indices, id: \.self) { i in cell(days[i], worn[i]) }
            }
            let totals = Dictionary(grouping: worn.compactMap { $0 }, by: \.id).map { (watch: $0.value[0], days: $0.value.count) }.sorted { ($0.days, $1.watch.name) > ($1.days, $0.watch.name) }
            VStack(alignment: .leading, spacing: 12) {
                Text(totals.isEmpty ? "Nothing worn this month" : "Worn most").font(.title3.weight(.medium))
                ForEach(totals, id: \.watch.id) { t in
                    let c = DialColour.of(t.watch)
                    HStack {
                        Circle().fill(LinearGradient(colors: [c.light, c.dark], startPoint: .topLeading, endPoint: .bottomTrailing)).frame(width: 22).overlay { Circle().strokeBorder(.white.opacity(0.5)) }
                        Text(t.watch.name); Spacer(); Text(t.days == 1 ? "1 day" : "\(t.days) days").fontWeight(.semibold)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            .card()
        }
    }

    private func move(_ by: Int) { month = Calendar.current.date(byAdding: .month, value: by, to: month)! }

    private func cell(_ day: Date, _ watch: Watch?) -> some View {
        let c = watch.map(DialColour.of), today = Calendar.current.isDateInToday(day)
        return Text(day.formatted(.dateTime.day())).font(.callout.weight(.semibold)).monospacedDigit()
            .frame(maxWidth: .infinity).aspectRatio(1, contentMode: .fit)
            .foregroundStyle(c?.ink ?? .white.opacity(0.6)).background(c?.light ?? .white.opacity(0.08), in: .rect(cornerRadius: 13))
            .overlay { if today { RoundedRectangle(cornerRadius: 13).strokeBorder(.white, lineWidth: 2.5) } }
            .accessibilityLabel(day.formatted(.dateTime.day().month(.wide))).accessibilityValue(watch?.name ?? "Nothing worn")
    }
}
