import XCTest

final class WorkoutCompletionUITests: XCTestCase {
    func testLoggingSetsShowsSetAndExerciseMilestones() {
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
        let setFeedback = app.descendants(matching: .any).matching(
            NSPredicate(format: "identifier == %@ AND label CONTAINS %@", "workout-completion-feedback", "Set logged")
        ).firstMatch
        XCTAssertTrue(setFeedback.waitForExistence(timeout: 2))
        for _ in 0..<3 { log.tap() }

        let finalFeedback = app.descendants(matching: .any).matching(
            NSPredicate(format: "identifier == %@ AND label CONTAINS %@", "workout-completion-feedback", "Exercise complete")
        ).firstMatch
        XCTAssertTrue(finalFeedback.waitForExistence(timeout: 2))
        XCTAssertTrue(log.label.contains("Next exercise"))
    }
}
