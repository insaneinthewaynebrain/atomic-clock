import SwiftUI
import WatchCore

/// Each day shows the watch worn longest.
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
                Button(name(-1)) { move(-1) }.accessibilityLabel("Go to \(name(-1))")
                Spacer()
                Text(month.formatted(.dateTime.month(.wide).year())).font(.title2.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.7)
                Spacer()
                Button(name(1)) { move(1) }.disabled(isNow).accessibilityLabel("Go to \(name(1))")
            }
            .buttonStyle(.bordered).buttonBorderShape(.capsule).font(.subheadline).lineLimit(1).frame(minHeight: 44)
            LazyVGrid(columns: Array(repeating: GridItem(spacing: 4), count: 7), spacing: 8) {
                ForEach((0..<7).map { $0 - 100 }, id: \.self) { Text(cal.veryShortStandaloneWeekdaySymbols[($0 + 100 + cal.firstWeekday - 1) % 7]).font(.caption).opacity(0.7).accessibilityHidden(true) }
                // One list for the empty squares and the days: two lists numbered from 0 would clash and hide days.
                ForEach(-lead..<count, id: \.self) { i in
                    if i < 0 { Color.clear.frame(height: 62).accessibilityHidden(true) } else { cell(days[i], worn[i]) }
                }
            }
            let totals = Dictionary(grouping: worn.compactMap { $0 }, by: \.id).map { (watch: $0.value[0], days: $0.value.count) }.sorted { ($0.days, $1.watch.name) > ($1.days, $0.watch.name) }
            SectionTitle(totals.isEmpty ? "Nothing worn this month" : "Most worn this month")
            if !totals.isEmpty {
                VStack(spacing: 12) {
                    ForEach(totals, id: \.watch.id) { t in
                        HStack(spacing: 12) {
                            WatchPicture(watch: t.watch, size: 42)
                            Text(t.watch.name).lineLimit(1); Spacer(); Text(t.days == 1 ? "1 day" : "\(t.days) days").fontWeight(.semibold)
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
                .card()
            }
        }
        .navigationTitle("Calendar").navigationBarTitleDisplayMode(.inline)
    }

    private func name(_ by: Int) -> String { Calendar.current.date(byAdding: .month, value: by, to: month)!.formatted(.dateTime.month(.abbreviated)) }
    private func move(_ by: Int) { month = Calendar.current.date(byAdding: .month, value: by, to: month)! }

    private func cell(_ day: Date, _ watch: Watch?) -> some View {
        let today = Calendar.current.isDateInToday(day)
        return VStack(spacing: 3) {
            Text(day.formatted(.dateTime.day())).font(.caption.weight(today ? .bold : .medium)).monospacedDigit()
                .foregroundStyle(today ? look.onAccent : .white.opacity(watch == nil ? 0.6 : 0.9))
                .padding(.horizontal, 7).padding(.vertical, 1).background(today ? look.accent : .clear, in: .capsule)
            if let watch { WatchPicture(watch: watch, size: 41) } else { Circle().fill(.white.opacity(0.07)).frame(width: 40, height: 41) }
        }
        .frame(maxWidth: .infinity).frame(height: 62)
        .accessibilityElement(children: .ignore).accessibilityLabel(day.formatted(.dateTime.day().month(.wide))).accessibilityValue(watch?.name ?? "Nothing worn")
    }
}
