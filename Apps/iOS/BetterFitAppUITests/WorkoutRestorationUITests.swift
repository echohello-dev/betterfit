import XCTest

final class WorkoutRestorationUITests: XCTestCase {
    func testLoggedProgressSurvivesTerminationAndFinishesOnlyOnce() throws {
        continueAfterFailure = false
        let app = makeApp()
        app.launch()
        defer { app.terminate() }

        XCTAssertTrue(app.tabBars.firstMatch.waitForExistence(timeout: 10))
        app.tabBars.buttons["Log"].tap()
        let initialCount = app.staticTexts.matching(NSPredicate(format: "label == %@", "Legs A")).count
        app.tabBars.buttons["Workout"].tap()
        startWorkout(in: app)
        app.buttons["session-primary-action"].tap()
        XCTAssertTrue(app.staticTexts["1 of 4 logged"].waitForExistence(timeout: 5))

        let nextReps = app.textFields["session-set-reps-1"]
        app.scrollInWorkout(to: nextReps)
        let oldValue = try XCTUnwrap(nextReps.value as? String)
        nextReps.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)).tap()
        nextReps.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: oldValue.count) + "13")
        app.toolbars.buttons["Done"].tap()
        app.terminate()
        app.launch()

        let resume = app.buttons["Resume workout"]
        XCTAssertTrue(resume.waitForExistence(timeout: 10))
        resume.tap()
        XCTAssertTrue(app.staticTexts["1 of 4 logged"].waitForExistence(timeout: 5))
        app.scrollInWorkout(to: nextReps)
        XCTAssertEqual(nextReps.value as? String, "13")
        XCTAssertFalse(app.textFields["session-set-reps-0"].isEnabled)
        let proof = XCTAttachment(screenshot: app.screenshot())
        proof.name = "Logged set and confirmed edit restored after process termination"
        proof.lifetime = .keepAlways
        add(proof)

        let finish = app.buttons["Finish workout"]
        app.scrollInWorkout(to: finish)
        finish.tap()
        app.buttons["Finish & save"].tap()
        let done = app.buttons["Done"]
        XCTAssertTrue(done.waitForExistence(timeout: 10))
        done.tap()
        app.terminate()
        app.launch()

        XCTAssertTrue(app.tabBars.firstMatch.waitForExistence(timeout: 10))
        app.tabBars.buttons["Log"].tap()
        XCTAssertEqual(app.staticTexts.matching(NSPredicate(format: "label == %@", "Legs A")).count, initialCount + 1)
        app.tabBars.buttons["Workout"].tap()
        XCTAssertFalse(resume.exists)
    }

    func testDiscardedWorkoutDoesNotReappearAfterTermination() {
        continueAfterFailure = false
        let app = makeApp()
        app.launch()
        defer { app.terminate() }
        startWorkout(in: app)
        app.buttons["session-primary-action"].tap()
        app.buttons["Back to plan"].tap()
        app.buttons["Stop workout"].tap()
        app.buttons["Discard workout"].tap()
        app.terminate()
        app.launch()
        XCTAssertTrue(app.tabBars.firstMatch.waitForExistence(timeout: 10))
        app.tabBars.buttons["Log"].tap()
        app.tabBars.buttons["Workout"].tap()
        XCTAssertFalse(app.buttons["Resume workout"].exists)
    }

    private func makeApp() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["UI_TESTING", "DEMO_MODE"]
        app.launchEnvironment["BETTERFIT_UI_TEST_DRAFT_ID"] = UUID().uuidString
        return app
    }

    private func startWorkout(in app: XCUIApplication) {
        let start = app.buttons.matching(NSPredicate(format: "label == %@", "Start Legs A")).firstMatch
        XCTAssertTrue(app.staticTexts["Plan"].waitForExistence(timeout: 10))
        for _ in 0..<4 where !start.isHittable { app.swipeUp() }
        XCTAssertTrue(start.isHittable)
        start.tap()
        XCTAssertTrue(app.buttons["session-primary-action"].waitForExistence(timeout: 5))
    }
}
