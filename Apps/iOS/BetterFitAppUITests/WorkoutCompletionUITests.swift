import XCTest

final class WorkoutCompletionUITests: XCTestCase {
    func testInsightsAndElapsedTimeSurviveMinimisingWorkout() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["UI_TESTING", "DEMO_MODE"]
        app.launch()
        defer { app.terminate() }

        let start = app.buttons["Start workout"]
        XCTAssertTrue(start.waitForExistence(timeout: 10))
        start.tap()

        let timer = app.staticTexts["session-elapsed-time"]
        XCTAssertTrue(timer.waitForExistence(timeout: 5))
        let firstTime = timer.label
        let log = app.buttons["session-primary-action"]
        XCTAssertTrue(log.exists)
        log.tap()
        XCTAssertTrue(app.staticTexts["1 of 4 logged"].waitForExistence(timeout: 5))

        let nextReps = app.textFields["session-set-reps-1"]
        for _ in 0..<3 where !nextReps.isHittable { app.swipeUp() }
        XCTAssertTrue(nextReps.isHittable)
        let initialReps = nextReps.value as? String
        nextReps.tap()
        nextReps.typeText("1")
        let editedReps = try XCTUnwrap(nextReps.value as? String)
        XCTAssertNotEqual(editedReps, initialReps)

        let insights = app.buttons["Insights"]
        insights.tap()
        XCTAssertTrue(app.staticTexts["Sets logged"].waitForExistence(timeout: 5))
        let progress = app.staticTexts.matching(NSPredicate(format: "label == %@", "1/13")).firstMatch
        XCTAssertTrue(progress.exists)
        XCTAssertTrue(app.staticTexts["Day streak"].exists)
        XCTAssertTrue(app.staticTexts["Recent workouts"].exists)

        app.buttons["Back to plan"].tap()
        let resume = app.buttons["Resume workout"]
        XCTAssertTrue(resume.waitForExistence(timeout: 5))
        resume.tap()
        XCTAssertTrue(timer.waitForExistence(timeout: 5))
        XCTAssertNotEqual(timer.label, firstTime)
        XCTAssertTrue(app.staticTexts["1 of 4 logged"].exists)
        XCTAssertEqual(nextReps.value as? String, editedReps)
    }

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
