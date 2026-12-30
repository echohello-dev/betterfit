import XCTest

final class WorkoutCompletionUITests: XCTestCase {
    func testOversizedKilogramInputPreservesLastValidWeight() throws {
        try assertOversizedWeightIsRejected(unit: "kg")
    }

    func testOversizedPoundInputPreservesLastValidWeight() throws {
        try assertOversizedWeightIsRejected(unit: "lbs")
    }

    private func assertOversizedWeightIsRejected(unit: String) throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["UI_TESTING", "DEMO_MODE", "-betterfit.settings.weightUnit", unit]
        app.launch()
        defer { app.terminate() }

        startLegsWorkout(in: app)
        let load = app.textFields["session-set-load-0"]
        app.scrollInWorkout(to: load)
        XCTAssertTrue(app.staticTexts[unit].firstMatch.exists)
        let original = try XCTUnwrap(load.value as? String)

        // The first value exceeds Int.max directly. The second fits in kg
        // but exceeds the display range after conversion to pounds.
        let boundary = unit == "kg" ? "5000000000000000000" : "9223372036854775808"
        for input in ["9999999999999999999", boundary] {
            load.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)).tap()
            load.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: original.count) + input)
            app.buttons["Insights"].tap()
            app.buttons["Back to plan"].tap()
            let resume = app.buttons["Resume workout"]
            XCTAssertTrue(resume.waitForExistence(timeout: 5))
            resume.tap()
            app.scrollInWorkout(to: load)
            XCTAssertEqual(load.value as? String, original)
        }
    }

    func testInvalidSetInputPreservesValuesAcrossMinimisingWorkout() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["UI_TESTING", "DEMO_MODE"]
        app.launch()
        defer { app.terminate() }

        startLegsWorkout(in: app)
        let load = app.textFields["session-set-load-0"]
        let reps = app.textFields["session-set-reps-0"]
        app.scrollInWorkout(to: load)
        let originalLoad = try XCTUnwrap(load.value as? String)
        let originalReps = try XCTUnwrap(reps.value as? String)

        func replace(_ field: XCUIElement, with text: String) throws {
            let previous = try XCTUnwrap(field.value as? String)
            field.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)).tap()
            field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: previous.count) + text)
        }

        func minimiseAndResume() {
            app.buttons["Insights"].tap()
            app.buttons["Back to plan"].tap()
            let resume = app.buttons["Resume workout"]
            XCTAssertTrue(resume.waitForExistence(timeout: 5))
            resume.tap()
            app.scrollInWorkout(to: load)
        }

        try replace(load, with: "-20")
        try replace(reps, with: "2.5")
        minimiseAndResume()
        XCTAssertEqual(load.value as? String, originalLoad)
        XCTAssertEqual(reps.value as? String, originalReps)

        try replace(load, with: "22.5")
        try replace(reps, with: "13")
        minimiseAndResume()
        XCTAssertEqual(load.value as? String, "22.5")
        XCTAssertEqual(reps.value as? String, "13")
    }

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
        app.scrollInWorkout(to: nextReps)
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
        app.scrollInWorkout(to: nextReps)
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
        let log = app.buttons["session-primary-action"]
        XCTAssertTrue(log.waitForExistence(timeout: 5))
        app.buttons["Workout editing options"].tap()
        app.buttons["Superset next"].tap()

        // Legs A has four squat sets followed by three deadlift sets.
        // Log the unmatched fourth squat set before any of the paired rounds.
        let fourthSet = app.buttons["session-complete-set-3"]
        app.scrollInWorkout(to: fourthSet)
        fourthSet.tap()
        let squat = app.buttons["session-exercise-0"]
        app.scrollInWorkout(to: squat)
        XCTAssertEqual(squat.value as? String, "1 of 4 sets logged")

        log.tap()
        XCTAssertEqual(squat.value as? String, "2 of 4 sets logged")
        log.tap()
        let deadlift = app.buttons["session-exercise-1"]
        app.scrollInWorkout(to: deadlift)
        XCTAssertEqual(deadlift.value as? String, "1 of 3 sets logged")
    }

    private func startLegsWorkout(in app: XCUIApplication) {
        let start = app.buttons.matching(NSPredicate(format: "label == %@", "Start Legs A")).firstMatch
        XCTAssertTrue(app.staticTexts["Plan"].waitForExistence(timeout: 10))
        for _ in 0..<4 where !start.isHittable { app.swipeUp() }
        XCTAssertTrue(start.isHittable)
        start.tap()
    }
}
