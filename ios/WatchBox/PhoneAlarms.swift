import ActivityKit
import AlarmKit
import AppIntents
import SwiftUI

/// One alarm or timer as the page describes it: either a single moment, or a time on certain weekdays.
nonisolated struct AlarmItem: Codable, Hashable, Sendable {
    var key: String, title: String, tone: String, snooze: Bool
    /// Milliseconds since 1970.
    var at: Double?
    /// 0 is Monday. Follows the phone's time zone.
    var days: [Int]?
    var time: String?
}
nonisolated struct AlarmExtra: AlarmMetadata {}

/// Hands the app's alarms and timers to the iPhone's own alarm system, so they ring when the phone is locked, on
/// silent, or the app has been closed.
final class PhoneAlarms {
    static let shared = PhoneAlarms()
    static let snoozeMinutes = 9
    private struct Record: Codable { var id: UUID, item: AlarmItem }
    nonisolated struct Event: Codable, Sendable { var key: String, did: String, at: Double }
    nonisolated struct Outcome: Sendable {
        var on: Bool, denied: Bool, failed = 0, events: [Event] = []
        var forPage: [String: Any] { ["on": on, "denied": denied, "failed": failed, "events": events.map { ["key": $0.key, "did": $0.did, "at": $0.at] }] }
    }

    /// Apple's one shared manager, made to be called from anywhere but not yet marked that way.
    nonisolated(unsafe) private let manager = AlarmManager.shared
    private var last: Task<Outcome, Never>?
    private var quietUntil = Date.distantPast

    var isOn: Bool { manager.authorizationState == .authorized }
    var isDenied: Bool { manager.authorizationState == .denied }

    private init() {
        Task {
            for await all in manager.alarmUpdates where Date.now < quietUntil { stopRinging(all) }
        }
    }

    // MARK: Remembered between launches

    private func load<T: Decodable>(_ key: String) -> [T] { UserDefaults.standard.data(forKey: key).flatMap { try? JSONDecoder().decode([T].self, from: $0) } ?? [] }
    private func store<T: Encodable>(_ v: [T], _ key: String) { UserDefaults.standard.set(try? JSONEncoder().encode(v), forKey: key) }
    private var records: [Record] { get { load("alarmRecords") } set { store(newValue, "alarmRecords") } }
    private var events: [Event] { get { load("alarmEvents") } set { store(newValue, "alarmEvents") } }

    // MARK: Matching the page's list

    /// Makes the iPhone's list match `items`. If something was pressed on the lock screen since last time, changes
    /// nothing and returns that instead: the page's list doesn't know about it yet.
    func sync(_ items: [AlarmItem]) async -> Outcome {
        let before = last
        let task = Task { _ = await before?.value; return await match(items) }
        last = task
        return await task.value
    }

    private func match(_ items: [AlarmItem]) async -> Outcome {
        let waiting = events
        if !waiting.isEmpty {
            events = []
            return Outcome(on: isOn, denied: isDenied, events: waiting)
        }
        if manager.authorizationState == .notDetermined, !items.isEmpty { _ = try? await manager.requestAuthorization() }
        guard isOn, let live = try? manager.alarms else { return Outcome(on: false, denied: isDenied) }
        let states = Dictionary(live.map { ($0.id, $0.state) }, uniquingKeysWith: { a, _ in a })
        let wanted = Set(items)
        var kept: [Record] = []
        for r in records {
            guard let state = states[r.id] else { continue }
            if wanted.contains(r.item) || state == .alerting { kept.append(r) } else { try? manager.cancel(id: r.id) }
        }
        records = kept
        let have = Set(kept.map(\.item))
        var failed = Set<String>()
        // Soonest first, so if the iPhone has a limit it's the furthest away that miss out.
        for item in wanted.subtracting(have).sorted(by: { $0.at ?? 0 < $1.at ?? 0 }) {
            if let at = item.at, at <= Date.now.timeIntervalSince1970 * 1000 { continue }
            do { try await add(item) } catch { failed.insert(item.key) }
        }
        return Outcome(on: true, denied: false, failed: failed.count)
    }

    private static let weekdays: [Locale.Weekday] = [.monday, .tuesday, .wednesday, .thursday, .friday, .saturday, .sunday]

    private func add(_ item: AlarmItem) async throws {
        let schedule: Alarm.Schedule
        if let at = item.at { schedule = .fixed(Date(timeIntervalSince1970: at / 1000)) } else {
            let t = (item.time ?? "").split(separator: ":").compactMap { Int($0) }
            guard t.count == 2, let days = item.days, days.allSatisfy(Self.weekdays.indices.contains) else { throw Bridge.Failure("Bad alarm") }
            schedule = .relative(.init(time: .init(hour: t[0], minute: t[1]), repeats: .weekly(days.map { Self.weekdays[$0] })))
        }
        let snooze = AlarmButton(text: "Snooze \(Self.snoozeMinutes) min", textColor: .white, systemImageName: "zzz")
        let alert = AlarmPresentation.Alert(title: "\(item.title)", secondaryButton: item.snooze ? snooze : nil, secondaryButtonBehavior: item.snooze ? .custom : nil)
        let id = UUID()
        _ = try await manager.schedule(id: id, configuration: .alarm(
            schedule: schedule,
            attributes: AlarmAttributes<AlarmExtra>(presentation: AlarmPresentation(alert: alert), tintColor: Color(red: 0.79, green: 0.66, blue: 0.43)),
            stopIntent: StopAlarm(alarm: id.uuidString),
            secondaryIntent: item.snooze ? SnoozeAlarm(alarm: id.uuidString) : nil,
            sound: .named("\(item.tone).wav")))
        records.append(Record(id: id, item: item))
    }

    // MARK: Pressed on the lock screen

    func stopped(_ alarm: String) {
        guard let id = UUID(uuidString: alarm) else { return }
        try? manager.stop(id: id)
        note(id, "stop", at: .now)
    }

    func snoozed(_ alarm: String) async {
        guard let id = UUID(uuidString: alarm), var item = records.first(where: { $0.id == id })?.item else { return }
        try? manager.stop(id: id)
        let at = (Date.now.addingTimeInterval(Double(Self.snoozeMinutes) * 60).timeIntervalSince1970 * 1000).rounded()
        item.at = at
        item.days = nil
        item.time = nil
        try? await add(item)
        note(id, "snooze", at: Date(timeIntervalSince1970: at / 1000))
    }

    private func note(_ id: UUID, _ did: String, at: Date) {
        guard let r = records.first(where: { $0.id == id }) else { return }
        events.append(Event(key: r.item.key, did: did, at: (at.timeIntervalSince1970 * 1000).rounded()))
    }

    // MARK: While the app is open

    /// The app's own ringing screen has taken over, so don't sound twice.
    func quiet() {
        quietUntil = .now + 3
        if let all = try? manager.alarms { stopRinging(all) }
    }
    private func stopRinging(_ all: [Alarm]) { for a in all where a.state == .alerting { try? manager.stop(id: a.id) } }

    /// Rings in ten seconds, for real. False if the iPhone won't allow it.
    func test(tone: String) async -> Bool {
        if manager.authorizationState == .notDetermined { _ = try? await manager.requestAuthorization() }
        guard isOn else { return false }
        let at = Date.now.addingTimeInterval(10).timeIntervalSince1970 * 1000
        do { try await add(AlarmItem(key: "test", title: "Test alarm", tone: tone, snooze: false, at: at)); return true } catch { return false }
    }
}

struct StopAlarm: LiveActivityIntent {
    static let title: LocalizedStringResource = "Stop the alarm"
    static let isDiscoverable = false
    @Parameter(title: "Alarm") var alarm: String
    init() {}
    init(alarm: String) { self.alarm = alarm }
    func perform() async throws -> some IntentResult {
        await PhoneAlarms.shared.stopped(alarm)
        return .result()
    }
}

struct SnoozeAlarm: LiveActivityIntent {
    static let title: LocalizedStringResource = "Snooze the alarm"
    static let isDiscoverable = false
    @Parameter(title: "Alarm") var alarm: String
    init() {}
    init(alarm: String) { self.alarm = alarm }
    func perform() async throws -> some IntentResult {
        await PhoneAlarms.shared.snoozed(alarm)
        return .result()
    }
}
