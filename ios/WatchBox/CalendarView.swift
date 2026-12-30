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
                ForEach((0..<7).map { $0 - 100 }, id: \.self) { Text(cal.veryShortStandaloneWeekdaySymbols[($0 + 100 + cal.firstWeekday - 1) % 7]).font(.caption).opacity(0.7).accessibilityHidden(true) }
                // One list for the empty squares and the days: two lists numbered from 0 would clash and hide days.
                ForEach(-lead..<count, id: \.self) { i in
                    if i < 0 { Color.clear.aspectRatio(1, contentMode: .fit).accessibilityHidden(true) } else { cell(days[i], worn[i]) }
                }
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
        return RoundedRectangle(cornerRadius: 13).fill(c?.light ?? .white.opacity(0.08)).aspectRatio(1, contentMode: .fit)
            .overlay {
                Text(day.formatted(.dateTime.day())).font(.callout.weight(.semibold)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.5)
                    .foregroundStyle(c?.ink ?? .white.opacity(0.65))
            }
            .overlay { if today { RoundedRectangle(cornerRadius: 13).strokeBorder(.white, lineWidth: 2.5) } }
            .accessibilityElement(children: .ignore).accessibilityLabel(day.formatted(.dateTime.day().month(.wide))).accessibilityValue(watch?.name ?? "Nothing worn")
    }
}
