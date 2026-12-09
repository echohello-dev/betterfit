import XCTest

final class ExerciseDemoUITests: XCTestCase {
    func testRigStyleCarriesFromPlanIntoLiveWorkout() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["UI_TESTING", "DEMO_MODE"]
        app.launch()
        defer { app.terminate() }

        let first = app.buttons["plan-exercise-0"]
        XCTAssertTrue(first.waitForExistence(timeout: 10))
        first.tap()
        XCTAssertTrue(app.buttons["exercise-rig-player"].waitForExistence(timeout: 5))
        selectRigStyle("Ink illustration", in: app)
        XCTAssertTrue(app.staticTexts["INK"].exists)
        selectRigStyle("Cel shaded", in: app)
        XCTAssertTrue(app.staticTexts["CEL SHADED"].exists)
        app.buttons["Cancel"].tap()

        let start = app.buttons["Start workout"]
        XCTAssertTrue(start.waitForExistence(timeout: 5))
        start.tap()
        openExerciseForm(in: app)
        XCTAssertTrue(app.staticTexts["CEL SHADED"].exists)

        let player = app.buttons["exercise-rig-player"]
        for _ in 0..<4 where !player.isHittable { app.swipeUp() }
        XCTAssertTrue(player.isHittable)
        let wasPlaying = player.value as? String == "Playing"
        player.tap()
        XCTAssertEqual(player.value as? String, wasPlaying ? "Paused" : "Playing")
        selectRigStyle("Ink illustration", in: app)
    }

    private func openExerciseForm(in app: XCUIApplication) {
        let disclosure = app.buttons["Exercise form"]
        XCTAssertTrue(disclosure.waitForExistence(timeout: 5))
        disclosure.tap()
        XCTAssertTrue(app.buttons["exercise-rig-player"].waitForExistence(timeout: 5))
    }

    private func selectRigStyle(_ title: String, in app: XCUIApplication) {
        let picker = app.buttons["exercise-demo-source-toggle"]
        for _ in 0..<4 where !picker.isHittable { app.swipeUp() }
        XCTAssertTrue(picker.isHittable)
        picker.tap()
        app.buttons[title].tap()
    }
}
