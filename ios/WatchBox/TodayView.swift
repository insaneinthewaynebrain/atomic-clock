import SwiftUI
import WatchCore

struct TodayView: View {
    @Environment(Store.self) private var store
    @Environment(\.look) private var look
    @Binding var screen: Screen
    @State private var settings = false
    @State private var picking = false

    var body: some View {
        Page {
            if let w = store.wearing { wearing(w) } else { nothingOn }
            week
            resting
        }
        .navigationTitle(Date.now.formatted(.dateTime.weekday(.wide).day().month(.wide))).navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Settings") { settings = true } } }
        .sheet(isPresented: $settings) { SettingsView() }
        .sheet(isPresented: $picking) { PickWatchView() }
        .navigationDestination(for: String.self) { WatchView(id: $0) }
    }

    @ViewBuilder private func wearing(_ w: Watch) -> some View {
        let note = AccuracyNote(w), days = store.daysThisYear(w.id)
        NavigationLink(value: w.id) {
            VStack(spacing: 4) {
                WatchPicture(watch: w, size: 236).padding(.bottom, 14)
                Text(w.name).font(.largeTitle.weight(.semibold)).multilineTextAlignment(.center)
                if let on = store.currentWear?.on { Text(since(on)).foregroundStyle(look.accent) }
            }
            .frame(maxWidth: .infinity).padding(.top, 6)
        }
        .foregroundStyle(.white).accessibilityElement(children: .combine)
        if let wear = store.currentWear, wear.looksForgotten(now: .now) { forgotten(wear) }
        HStack(spacing: 10) {
            Button("Change watch") { picking = true }.buttonStyle(BigButton())
            Button("Take it off") { store.takeOff() }.buttonStyle(BigButton(quiet: true))
        }
        HStack(spacing: 10) {
            Fact(title: "Keeping time", value: note.rate.map { "\($0.signed) s a day" } ?? "Not known", note: note.text)
            Fact(title: "Worn this year", value: days == 1 ? "1 day" : "\(days) days", note: rank(w, days))
        }
        if note.rate == nil { Button("Check its time now") { screen = .time }.buttonStyle(BigButton(quiet: true)) }
    }

    private func since(_ on: Date) -> String {
        let time = on.formatted(date: .omitted, time: .shortened)
        if Calendar.current.isDateInToday(on) { return "On your wrist since \(time)" }
        if Calendar.current.isDateInYesterday(on) { return "On your wrist since yesterday, \(time)" }
        return "On your wrist since \(on.formatted(.dateTime.weekday(.wide).day().month()))"
    }
    private func rank(_ w: Watch, _ days: Int) -> String? {
        let above = store.owned.filter { store.daysThisYear($0.id) > days }.count
        return days > 0 && above == 0 ? "Your most worn" : days > 0 ? "\(above) watch\(above == 1 ? "" : "es") worn more" : nil
    }

    private var nothingOn: some View {
        VStack(spacing: 8) {
            Circle().strokeBorder(.white.opacity(0.35), style: .init(lineWidth: 2, dash: [3, 9])).frame(width: 190, height: 190)
                .overlay { Text("Nothing\non your wrist").font(.title3.weight(.semibold)).multilineTextAlignment(.center) }.padding(.vertical, 10)
            Text("Pick a watch and the app will count the days you wear it.").opacity(0.8).multilineTextAlignment(.center)
            Button("Choose a watch") { picking = true }.buttonStyle(BigButton()).padding(.top, 8)
        }
        .frame(maxWidth: .infinity)
    }

    private func forgotten(_ wear: Wear) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Still wearing it?").font(.headline)
            Text("It’s been on since \(wear.on.formatted(.dateTime.weekday(.wide).hour().minute())).").opacity(0.85)
            Button("I took it off that evening") {
                let evening = Calendar.current.date(bySettingHour: 22, minute: 0, second: 0, of: wear.on) ?? wear.on
                store.takeOff(at: max(evening, wear.on.addingTimeInterval(3600)))
            }
            .buttonStyle(BigButton(quiet: true))
        }
        .card()
    }

    /// The last seven days, each showing the watch that was worn.
    private var week: some View {
        let days = (0..<7).reversed().map { Calendar.current.date(byAdding: .day, value: -$0, to: .now)! }
        return VStack(alignment: .leading, spacing: 12) {
            HStack { SectionTitle("Your week"); Spacer(); Button("See calendar") { screen = .calendar }.frame(minHeight: 44) }
            HStack(spacing: 6) {
                ForEach(days, id: \.self) { d in
                    let w = store.worn(on: d).watch, today = Calendar.current.isDateInToday(d)
                    VStack(spacing: 7) {
                        ZStack {
                            if let w { WatchPicture(watch: w, size: 40) } else { Circle().strokeBorder(.white.opacity(0.3), style: .init(lineWidth: 1.5, dash: [2, 4])).frame(width: 38, height: 38) }
                        }
                        .frame(height: 42)
                        Text(today ? "Today" : d.formatted(.dateTime.weekday(.abbreviated))).font(.caption2.weight(today ? .bold : .regular)).lineLimit(1).minimumScaleFactor(0.7)
                    }
                    .frame(maxWidth: .infinity)
                    .accessibilityElement().accessibilityLabel(d.formatted(.dateTime.weekday(.wide))).accessibilityValue(w?.name ?? "Nothing worn")
                }
            }
            .card(12)
        }
    }

    @ViewBuilder private var resting: some View {
        let list = store.owned.filter { $0.id != store.wearing?.id }.map { (watch: $0, last: store.lastWorn($0.id)) }
            .sorted { ($0.last ?? .distantPast) < ($1.last ?? .distantPast) }.prefix(8)
        if !list.isEmpty {
            SectionTitle("Waiting for a turn")
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: 16) {
                    ForEach(list, id: \.watch.id) { item in
                        NavigationLink(value: item.watch.id) {
                            VStack(spacing: 3) {
                                WatchPicture(watch: item.watch, size: 96).padding(.bottom, 8)
                                Text(item.watch.name).font(.subheadline.weight(.semibold)).lineLimit(1)
                                Text(item.last.map(ago) ?? "Not worn yet").font(.footnote).opacity(0.8).lineLimit(1)
                            }
                            .frame(width: 116)
                        }
                        .foregroundStyle(.white).accessibilityElement(children: .combine)
                    }
                }
                .padding(.vertical, 6)
            }
            .scrollClipDisabled()
        }
    }
    private func ago(_ d: Date) -> String {
        let n = Calendar.current.dateComponents([.day], from: Calendar.current.startOfDay(for: d), to: Calendar.current.startOfDay(for: .now)).day ?? 0
        return n <= 0 ? "Worn today" : n == 1 ? "Worn yesterday" : "\(n) days ago"
    }
}

struct PickWatchView: View {
    @Environment(Store.self) private var store
    @Environment(\.look) private var look
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            Page {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 104), spacing: 12, alignment: .top)], spacing: 20) {
                    ForEach(store.owned) { w in
                        Button { store.putOn(w.id); dismiss() } label: {
                            VStack(spacing: 6) {
                                WatchPicture(watch: w, size: 96)
                                Text(w.name).font(.subheadline.weight(.semibold)).multilineTextAlignment(.center).lineLimit(2)
                                if store.wearing?.id == w.id { Text("On now").font(.footnote).foregroundStyle(look.accent) }
                            }
                            .frame(maxWidth: .infinity)
                        }
                        .foregroundStyle(.white)
                    }
                }
                .padding(.top, 12)
            }
            .navigationTitle("Tap the one you’re wearing").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
        }
    }
}
