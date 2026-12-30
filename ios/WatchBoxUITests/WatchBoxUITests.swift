import XCTest

/// Runs the real app on a simulator with throwaway data.
nonisolated class AppTestCase: XCTestCase {
    @MainActor func open(_ screen: String = "home", extra: [String: Any] = [:]) throws -> XCUIApplication {
        continueAfterFailure = false
        let now = (Date.now.timeIntervalSince1970 * 1000).rounded(), day = 86_400_000.0
        func watch(_ id: String, _ brand: String, _ model: String, _ more: [String: Any] = [:]) -> [String: Any] {
            ["id": id, "name": "\(brand) \(model)", "brand": brand, "model": model, "status": "owned", "movement": "automatic", "powerReserve": 70,
             "bph": 28800, "runs": [Any](), "photos": [Any](), "added": now - 300 * day].merging(more) { $1 }
        }
        let checks = [0, 1.5, 3, 4, 6.5].enumerated().map { i, s -> [String: Any] in
            ["id": "r\(i)", "timestamp": now - Double(20 - i * 4) * day, "offsetSeconds": s, "source": "manual", "setToZero": i == 0, "synced": true]
        }
        let wear = (1..<120).map { i -> [String: Any] in
            let on = now - Double(i) * day
            return ["id": "w\(i)", "watchId": ["a", "a", "b", "c", "d"][i % 5], "on": on, "off": on + 10 * 3_600_000]
        }
        var data: [String: Any] = ["version": 2, "createdAt": now - 300 * day, "lastBackupAt": now, "money": "GBP", "wear": wear, "selectedWatchId": "a", "watches": [
            watch("a", "Tudor", "Pelagos FXD", ["reference": "M2542G247NU", "caseSize": 42, "purchaseDate": "2024-01-05", "purchasePrice": 3500, "value": 3400, "readings": checks]),
            watch("b", "Omega", "Speedmaster", ["movement": "manual", "powerReserve": 50, "purchasePrice": 6400]),
            watch("c", "Casio", "G-Shock", ["movement": "quartz", "purchasePrice": 110]), watch("d", "Seiko", "SPB143", ["purchasePrice": 1100])]]
        data.merge(extra) { $1 }
        let app = XCUIApplication()
        app.launchEnvironment = ["TEST_DATA": String(data: try JSONSerialization.data(withJSONObject: data), encoding: .utf8)!, "TEST_SCREEN": screen]
        app.launch()
        return app
    }
    @MainActor func text(_ part: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS[c] %@", part)).firstMatch
    }
    @MainActor func see(_ e: XCUIElement, wait: Double = 12, line: UInt = #line) { XCTAssertTrue(e.waitForExistence(timeout: wait), "Missing \(e)", line: line) }
    @MainActor func picture(_ name: String) {
        let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot()); a.name = name; a.lifetime = .keepAlways; add(a)
    }
    @MainActor var iPhone: XCUIApplication { get { XCUIApplication(bundleIdentifier: "com.apple.springboard") } }
    @MainActor func allow() {
        let b = iPhone.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Allow'")).firstMatch
        if b.waitForExistence(timeout: 5) { b.tap() }
    }
}

nonisolated final class FeatureTests: AppTestCase {
    /// Every feature of the original app has to open and show its own content.
    @MainActor func testEveryFeatureOpens() throws {
        let app = try open()
        let screens = [("Set Accurate Time", "Next minute"), ("Timegrapher", "Measure the background"), ("Watch Box", "Add a watch"), ("Alarm & timers", "Alarm banks"),
                       ("Moon phase", "Moon"), ("World clock", "My places"), ("Weather", "Weather"), ("Currency", "GBP"), ("General", "Insurance & export")]
        see(text("Set Accurate Time", in: app)); sleep(1); picture("home")
        for (tile, inside) in screens {
            let link = app.links.matching(NSPredicate(format: "label CONTAINS %@", tile)).firstMatch
            see(link)
            for _ in 0..<5 where !link.isHittable { app.swipeUp(velocity: .slow) }
            link.tap()
            see(text(inside, in: app)); sleep(2); picture(tile)
            if tile == "Alarm & timers" {
                for (tab, has) in [("Timer", "Start"), ("Stopwatch", "Start"), ("Egg timer", "egg"), ("Medication", "dose")] {
                    app.descendants(matching: .any).matching(NSPredicate(format: "label ENDSWITH %@ AND elementType IN {9, 80, 82}", tab)).firstMatch.tap()
                    see(text(has, in: app)); sleep(1); picture("alarm-\(tab)")
                }
            }
            if tile == "Watch Box" {
                text("Pelagos", in: app).tap(); see(text("Accuracy", in: app)); sleep(1); picture("watch"); app.swipeUp(); sleep(1); picture("watch-lower")
                app.terminate(); app.launch(); continue
            }
            app.terminate(); app.launch() // back to Home
        }
    }
}

nonisolated final class AlarmTests: AppTestCase {
    /// The point of the iPhone version: it rings with the app closed.
    @MainActor func testAlarmRingsWithTheAppClosedAndSnoozes() throws {
        let c = Calendar.current.dateComponents([.hour, .minute], from: .now.addingTimeInterval(130))
        let alarm: [String: Any] = ["id": "al", "bank": 0, "label": "Wake up", "time": String(format: "%02d:%02d", c.hour!, c.minute!), "days": [Int](), "sound": "medium", "enabled": true, "mode": "time"]
        let app = try open("tools/alarm", extra: ["alarms": [alarm]])
        allow()
        // The iOS 27 simulator refuses alarms without asking, so switch them on the way a person would.
        let settings = app.buttons["Open Settings"]
        if settings.waitForExistence(timeout: 6) {
            picture("alarm-blocked"); settings.tap()
            let prefs = XCUIApplication(bundleIdentifier: "com.apple.Preferences")
            let toggle = prefs.switches.matching(NSPredicate(format: "label CONTAINS[c] 'alarm' OR identifier CONTAINS[c] 'alarm'")).firstMatch
            if !toggle.waitForExistence(timeout: 4) { // Settings sometimes opens at its front page instead of ours
                for name in ["Apps", "Watch Box"] {
                    let row = prefs.descendants(matching: .any).matching(NSPredicate(format: "label == %@", name)).firstMatch
                    for _ in 0..<8 where !(row.exists && row.isHittable) { prefs.swipeUp() }
                    row.tap(); sleep(1)
                }
            }
            picture("settings"); see(toggle)
            (toggle.switches.firstMatch.exists ? toggle.switches.firstMatch : toggle).tap(); sleep(1); picture("settings-on")
            app.activate()
        }
        see(text("ring even if the phone is locked", in: app)); picture("alarm-allowed")
        XCUIDevice.shared.press(.home)
        sleep(2); app.terminate()
        let snooze = iPhone.buttons.matching(NSPredicate(format: "label CONTAINS 'Snooze'")).firstMatch
        see(snooze, wait: 170); picture("alarm-ringing")
        snooze.tap()
        XCTAssertTrue(snooze.waitForNonExistence(timeout: 8)); sleep(2)
        app.launch()
        see(text("Snoozed until", in: app)); sleep(1); picture("alarm-snoozed")
    }
}
