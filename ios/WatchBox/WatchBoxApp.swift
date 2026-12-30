import SwiftUI

@main struct WatchBoxApp: App {
    @State private var store = Store.forLaunch()
    @State private var clock = TrueTime()
    @AppStorage("look") private var lookID = Look.standard.id
    @Environment(\.scenePhase) private var phase

    var body: some Scene {
        WindowGroup {
            Group {
                #if DEBUG
                if UserDefaults.standard.string(forKey: "testData") == "frame" { FramingTest() } else { RootView() }
                #else
                RootView()
                #endif
            }
                .environment(store)
                .environment(clock)
                .environment(\.look, Look.named(lookID))
                .tint(Look.named(lookID).accent)
                .foregroundStyle(.white).preferredColorScheme(.dark)
        }
        .onChange(of: phase, initial: true) { _, now in
            if now == .active { Task { await clock.sync() } }
        }
    }
}

enum Screen: String, CaseIterable, Identifiable {
    case today, watches, time, calendar
    var id: Self { self }
    var title: String {
        switch self {
        case .today: "Today"
        case .watches: "Watches"
        case .time: "Time check"
        case .calendar: "Calendar"
        }
    }
    var icon: String {
        switch self {
        case .today: "sun.max"
        case .watches: "square.grid.2x2"
        case .time: "stopwatch"
        case .calendar: "calendar"
        }
    }
}

struct RootView: View {
    @Environment(Store.self) private var store
    @State private var screen = Screen(rawValue: UserDefaults.standard.string(forKey: "startTab") ?? "") ?? .today

    var body: some View {
        if store.isEmpty {
            WelcomeView()
        } else {
            TabView(selection: $screen) {
                ForEach(Screen.allCases) { s in
                    Tab(s.title, systemImage: s.icon, value: s) { NavigationStack { view(s) } }
                }
            }
            .safeAreaInset(edge: .top, spacing: 0) { if store.saveFailed { SaveWarning() } }
        }
    }

    @ViewBuilder private func view(_ s: Screen) -> some View {
        switch s {
        case .today: TodayView(screen: $screen)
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
