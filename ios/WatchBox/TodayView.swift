import SwiftUI
import WatchCore

struct TodayView: View {
    @Environment(Store.self) private var store
    @Environment(\.look) private var look
    @Binding var tab: Tab
    @State private var settings = false
    @State private var picking = false

    var body: some View {
        Page {
            if let w = store.wearing { wearing(w) } else { nothingOn }
            if let wear = store.currentWear, wear.looksForgotten(now: .now) { forgotten(wear) }
            week
            ideas
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) { Button("Settings", systemImage: "gearshape") { settings = true } }
        }
        .sheet(isPresented: $settings) { SettingsView() }
        .sheet(isPresented: $picking) { PickWatchView() }
        .navigationDestination(for: String.self) { WatchView(id: $0) }
    }

    private func wearing(_ w: Watch) -> some View {
        let note = AccuracyNote(w)
        return VStack(alignment: .leading, spacing: 14) {
            NavigationLink(value: w.id) {
                HStack(alignment: .top, spacing: 0) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("On your wrist").opacity(0.8)
                        Text(w.name).font(.largeTitle.weight(.medium)).multilineTextAlignment(.leading)
                        Spacer(minLength: 40)
                        Text(note.rate?.signed ?? "–").font(.system(size: 50, weight: .light)).monospacedDigit().minimumScaleFactor(0.5).lineLimit(1)
                        Text(note.rate == nil ? note.text : "seconds a day").fontWeight(.medium).foregroundStyle(look.accent)
                        Spacer(minLength: 0)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    WatchPicture(watch: w, height: 322).fixedSize().frame(width: 172, height: 300, alignment: .leading)
                }
                .frame(height: 300)
            }
            .foregroundStyle(.white).accessibilityElement(children: .combine)
            HStack(spacing: 10) {
                Button("Take it off") { store.takeOff() }.buttonStyle(BigButton())
                Button("Swap") { picking = true }.buttonStyle(BigButton(quiet: true))
            }
        }
    }

    private var nothingOn: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Nothing on your wrist").font(.largeTitle.weight(.medium))
            Text("Pick a watch and the app will count the days you wear it.").opacity(0.8)
            Button("Choose a watch") { picking = true }.buttonStyle(BigButton()).padding(.top, 10)
        }
        .padding(.top, 8)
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

    private var week: some View {
        let cal = Calendar.current
        let days = (0..<7).reversed().map { back -> (label: String, name: String, hours: Double) in
            let d = cal.date(byAdding: .day, value: -back, to: .now)!
            return (d.formatted(.dateTime.weekday(.narrow)), d.formatted(.dateTime.weekday(.wide)), store.worn(on: d).hours)
        }
        let total = Int(days.map(\.hours).reduce(0, +).rounded())
        return VStack(spacing: 14) {
            HStack { Text("Worn in the last week"); Spacer(); Text("\(total) hours").fontWeight(.semibold).foregroundStyle(look.accent) }
            WeekBars(days: days, highlight: 6)
        }
        .card()
    }

    @ViewBuilder private var ideas: some View {
        let monthAgo = Date.now.addingTimeInterval(-30 * 86400)
        let resting = store.owned.filter { $0.id != store.wearing?.id && store.wear($0.id, from: monthAgo).days.isEmpty }
        if let w = resting.first {
            NavigationLink(value: w.id) {
                HStack(spacing: 14) {
                    WatchPicture(watch: w, height: 74)
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Give \(w.name) a turn").font(.headline).multilineTextAlignment(.leading)
                        Text("Not worn in the last month").font(.subheadline).opacity(0.8)
                    }
                    Spacer()
                    Image(systemName: "chevron.right").opacity(0.6)
                }
                .card(14)
            }
            .foregroundStyle(.white)
        }
    }
}

struct PickWatchView: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            List(store.owned) { w in
                Button { store.putOn(w.id); dismiss() } label: {
                    HStack(spacing: 14) {
                        WatchPicture(watch: w, height: 58)
                        Text(w.name).foregroundStyle(.white)
                        Spacer()
                        if store.wearing?.id == w.id { Text("On now").foregroundStyle(.secondary) }
                    }
                }
            }
            .navigationTitle("Which one today?").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
        }
    }
}
