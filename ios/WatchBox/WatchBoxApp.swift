import SwiftUI

@main struct WatchBoxApp: App {
    @State private var store = Store.forLaunch()
    @State private var clock = TrueTime()
    @AppStorage("look") private var lookID = Look.ember.id
    @Environment(\.scenePhase) private var phase

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(store)
                .environment(clock)
                .environment(\.look, Look.named(lookID))
                .tint(Look.named(lookID).accent)
                .preferredColorScheme(.dark)
        }
        .onChange(of: phase, initial: true) { _, now in
            if now == .active { Task { await clock.sync() } }
        }
    }
}

enum Tab: String, CaseIterable, Identifiable {
    case today, watches, time, calendar
    var id: Self { self }
    var title: String { rawValue.capitalized }
    var icon: String {
        switch self {
        case .today: "clock"
        case .watches: "square.grid.2x2"
        case .time: "waveform.path.ecg"
        case .calendar: "calendar"
        }
    }
}

struct RootView: View {
    @Environment(Store.self) private var store
    @State private var tab = Tab(rawValue: UserDefaults.standard.string(forKey: "startTab") ?? "") ?? .today
    @State private var adding = false

    var body: some View {
        if store.isEmpty {
            WelcomeView()
        } else {
            TabView(selection: $tab) {
                ForEach(Tab.allCases) { t in
                    NavigationStack {
                        screen(t).toolbar(.hidden, for: .tabBar)
                    }
                    .tag(t)
                }
            }
            .safeAreaInset(edge: .bottom, spacing: 0) { TabBar(tab: $tab, adding: $adding) }
            .safeAreaInset(edge: .top, spacing: 0) { if store.saveFailed { SaveWarning() } }
            .sheet(isPresented: $adding) { EditWatchView(watch: nil) }
        }
    }

    @ViewBuilder private func screen(_ t: Tab) -> some View {
        switch t {
        case .today: TodayView(tab: $tab)
        case .watches: WatchesView()
        case .time: TimeView()
        case .calendar: CalendarView()
        }
    }
}

struct SaveWarning: View {
    @Environment(Store.self) private var store
    var body: some View {
        HStack {
            Text("Your last change couldn’t be saved. Your iPhone may be full.").font(.footnote.weight(.medium))
            Spacer()
            Button("Try again") { store.save() }.font(.footnote.bold())
        }
        .padding(12).foregroundStyle(.white).tint(.white).background(Color(hex: 0xB3121D))
    }
}
