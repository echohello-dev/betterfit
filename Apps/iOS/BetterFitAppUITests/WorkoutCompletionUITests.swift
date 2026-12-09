import XCTest

final class WorkoutCompletionUITests: XCTestCase {
    func testInsightsAndElapsedTimeSurviveMinimisingWorkout() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["UI_TESTING", "DEMO_MODE"]
        app.launch()
        defer { app.terminate() }

        startLegsWorkout(in: app)

        let timer = app.staticTexts["session-elapsed-time"]
        XCTAssertTrue(timer.waitForExistence(timeout: 5))
        let firstTime = timer.label
        XCTAssertNotNil(firstTime.range(of: #"^00:00:\d{2}$"#, options: .regularExpression))
        let log = app.buttons["session-primary-action"]
        XCTAssertTrue(log.exists)
        log.tap()
        XCTAssertTrue(app.staticTexts["1 of 4 logged"].waitForExistence(timeout: 5))

        let nextReps = app.textFields["session-set-reps-1"]
        scrollAboveFooter(nextReps, footer: log, in: app)
        let initialReps = nextReps.value as? String
        nextReps.tap()
        nextReps.typeText("1")
        let editedReps = try XCTUnwrap(nextReps.value as? String)
        XCTAssertNotEqual(editedReps, initialReps)

        let insights = app.buttons["Insights"]
        insights.tap()
        XCTAssertTrue(app.staticTexts["Sets logged"].waitForExistence(timeout: 5))
        let progress = app.staticTexts.matching(NSPredicate(format: "label == %@", "1/17")).firstMatch
        XCTAssertTrue(progress.exists)
        XCTAssertTrue(app.staticTexts["Day streak"].exists)
        XCTAssertTrue(app.staticTexts["Recent workouts"].exists)
        XCTAssertNotEqual(timer.label, firstTime)

        app.buttons["Back to plan"].tap()
        let resume = app.buttons["Resume workout"]
        XCTAssertTrue(resume.waitForExistence(timeout: 5))
        resume.tap()
        XCTAssertTrue(timer.waitForExistence(timeout: 5))
        XCTAssertNotEqual(timer.label, firstTime)
        XCTAssertTrue(app.staticTexts["1 of 4 logged"].exists)
        scrollAboveFooter(nextReps, footer: log, in: app)
        XCTAssertEqual(nextReps.value as? String, editedReps)
    }

    func testLoggingSetsUpdatesProgressAndUnlocksNextExercise() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["UI_TESTING", "DEMO_MODE"]
        app.launch()
        defer { app.terminate() }

        startLegsWorkout(in: app)

        let log = app.buttons["session-primary-action"]
        XCTAssertTrue(log.waitForExistence(timeout: 5))
        log.tap()
        XCTAssertTrue(app.staticTexts["1 of 4 logged"].waitForExistence(timeout: 5))
        for _ in 0..<3 { log.tap() }

        XCTAssertTrue(app.staticTexts["4 of 4 logged"].waitForExistence(timeout: 5))
        XCTAssertTrue(log.label.contains("Next exercise"))
    }

    func testLoggingBeyondShorterSupersetKeepsLoggingAvailable() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["UI_TESTING", "DEMO_MODE"]
        app.launch()
        defer { app.terminate() }

        startLegsWorkout(in: app)
        let exercise = app.staticTexts["session-exercise-name"]
        XCTAssertTrue(exercise.waitForExistence(timeout: 5))
        let firstExerciseName = exercise.label
        let log = app.buttons["session-primary-action"]
        app.buttons["Workout editing options"].tap()
        app.buttons["Superset next"].tap()

        // Legs A has four squat sets followed by three deadlift sets.
        // Log the unmatched fourth squat set before any of the paired rounds.
        let fourthSet = app.buttons["Complete set 4"]
        scrollAboveFooter(fourthSet, footer: log, in: app)
        fourthSet.tap()
        XCTAssertTrue(app.staticTexts["1 of 4 logged"].waitForExistence(timeout: 5))

        log.tap()
        XCTAssertTrue(app.staticTexts["0 of 3 logged"].waitForExistence(timeout: 5))
        XCTAssertNotEqual(exercise.label, firstExerciseName)
        log.tap()
        XCTAssertTrue(app.staticTexts["1 of 3 logged"].waitForExistence(timeout: 5))
    }

    private func startLegsWorkout(in app: XCUIApplication) {
        let start = app.buttons.matching(NSPredicate(format: "label == %@", "Start Legs A")).firstMatch
        XCTAssertTrue(app.staticTexts["Plan"].waitForExistence(timeout: 10))
        for _ in 0..<4 where !start.isHittable { app.swipeUp() }
        XCTAssertTrue(start.isHittable)
        start.tap()
    }

    private func scrollAboveFooter(_ field: XCUIElement, footer: XCUIElement, in app: XCUIApplication) {
        for _ in 0..<3 {
            if field.isHittable && field.frame.maxY < footer.frame.minY { return }
            app.swipeUp()
        }
        XCTAssertTrue(field.isHittable)
        XCTAssertLessThan(field.frame.maxY, footer.frame.minY)
    }
}
