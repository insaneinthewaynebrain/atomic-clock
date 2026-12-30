import XCTest

/// Runs the real app on a simulator with throwaway data.
nonisolated final class WatchBoxUITests: XCTestCase {
    @MainActor private func open(_ data: String, tab: String = "today") -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-testData", data, "-startTab", tab]
        app.launch()
        return app
    }
    @MainActor private func see(_ e: XCUIElement, file: StaticString = #filePath, line: UInt = #line) { XCTAssertTrue(e.waitForExistence(timeout: 8), "Missing \(e)", file: file, line: line) }

    @MainActor private func picture(_ name: String) {
        let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot()); a.name = name; a.lifetime = .keepAlways; add(a)
    }

    @MainActor func testAddingAFirstWatchAndWearingIt() {
        let app = open("empty")
        app.buttons["Add your first watch"].tap()
        XCTAssertFalse(app.buttons["Save"].isEnabled)
        app.textFields["Name"].tap(); app.textFields["Name"].typeText("Test Watch")
        app.buttons["Save"].tap()
        see(app.staticTexts["Nothing on your wrist"])
        app.buttons["Choose a watch"].tap()
        app.buttons.containing(.staticText, identifier: "Test Watch").firstMatch.tap()
        see(app.buttons["Take it off"])
        app.buttons["Take it off"].tap()
        see(app.staticTexts["Nothing on your wrist"])
    }

    @MainActor func testSwitchingLook() {
        let app = open("sample")
        app.buttons["Settings"].tap()
        for name in ["Black steel", "Ember"] {
            see(app.buttons[name]); app.buttons[name].tap()
            XCTAssertTrue(app.buttons[name].isSelected)
            sleep(1); picture("settings-\(name)")
        }
        app.buttons["Remove the sample watches"].tap()
        see(app.buttons["Add your first watch"])
    }

    @MainActor func testCheckingTheTimeAndDeletingAWatch() {
        let app = open("sample", tab: "time")
        see(app.buttons["Tap when its second hand is at 12"])
        app.buttons["Tap when its second hand is at 12"].tap()
        see(app.buttons["Save this check"]); picture("check"); app.buttons["Save this check"].tap()
        app.buttons["Watches"].tap()
        let tile = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Purple Dress'")).firstMatch
        for _ in 0..<4 where !tile.isHittable { app.swipeUp() }
        tile.tap()
        see(app.buttons["Put it on"])
        sleep(1); picture("watch-page"); app.swipeUp(); sleep(1); picture("watch-page-lower"); app.swipeDown()
        app.buttons["More"].tap(); app.buttons["Delete"].tap()
        see(app.buttons["Delete watch"]); app.buttons["Delete watch"].tap()
        XCTAssertTrue(tile.waitForNonExistence(timeout: 8))
        app.buttons["Calendar"].tap()
        see(app.staticTexts["Worn most"])
        // Every day of the month must be there, first week included.
        let first = Calendar.current.dateInterval(of: .month, for: .now)!.start
        see(app.descendants(matching: .any)[first.formatted(.dateTime.day().month(.wide))])
    }
}
