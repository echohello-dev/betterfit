import XCTest

final class WorkoutCompletionUITests: XCTestCase {
    func testLoggingSetsUpdatesProgressAndUnlocksNextExercise() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["UI_TESTING", "DEMO_MODE"]
        app.launch()
        defer { app.terminate() }

        let start = app.buttons["Start workout"]
        XCTAssertTrue(start.waitForExistence(timeout: 10))
        start.tap()

        let log = app.buttons["session-primary-action"]
        XCTAssertTrue(log.waitForExistence(timeout: 5))
        log.tap()
        XCTAssertTrue(app.staticTexts["1 of 4 logged"].waitForExistence(timeout: 5))
        for _ in 0..<3 { log.tap() }

        XCTAssertTrue(app.staticTexts["4 of 4 logged"].waitForExistence(timeout: 5))
        XCTAssertTrue(log.label.contains("Next exercise"))
    }
}
