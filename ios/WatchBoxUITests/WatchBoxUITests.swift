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
        }
        app.buttons["Remove the sample watches"].tap()
        see(app.buttons["Add your first watch"])
    }

    @MainActor func testCheckingTheTimeAndDeletingAWatch() {
        let app = open("sample", tab: "time")
        see(app.buttons["Tap when its second hand is at 12"])
        app.buttons["Tap when its second hand is at 12"].tap()
        see(app.buttons["Save this check"]); app.buttons["Save this check"].tap()
        app.buttons["Watches"].tap()
        let tile = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Purple Dress'")).firstMatch
        for _ in 0..<4 where !tile.isHittable { app.swipeUp() }
        tile.tap()
        see(app.buttons["Put it on"])
        app.buttons["More"].tap(); app.buttons["Delete"].tap()
        see(app.buttons["Delete watch"]); app.buttons["Delete watch"].tap()
        XCTAssertTrue(tile.waitForNonExistence(timeout: 8))
        app.buttons["Calendar"].tap()
        see(app.staticTexts["Worn most"])
    }
}
