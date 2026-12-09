import XCTest

final class ExerciseDemoUITests: XCTestCase {
    func testBenchPressDemoOpensAtTopOfLiveWorkoutUsingPlanStyle() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["UI_TESTING", "DEMO_MODE"]
        app.launch()
        defer { app.terminate() }

        let frequent = app.buttons["Frequent"]
        XCTAssertTrue(app.staticTexts["Plan"].waitForExistence(timeout: 10))
        scrollTo(frequent, in: app)
        frequent.tap()

        let push = app.staticTexts["Push A"].firstMatch
        scrollTo(push, in: app)
        push.tap()
        let adopt = app.buttons["Use plan"]
        XCTAssertTrue(adopt.waitForExistence(timeout: 5))
        adopt.tap()
        XCTAssertTrue(adopt.waitForNonExistence(timeout: 5))

        let first = app.buttons["plan-exercise-0"]
        let start = app.buttons["Start workout"]
        XCTAssertTrue(start.waitForExistence(timeout: 5))
        let planTitle = app.staticTexts["Plan"].firstMatch
        app.scrollForTap(first, below: planTitle.frame.maxY + 12, above: start.frame.minY, toward: .earlier)
        first.tap()
        XCTAssertTrue(app.buttons["exercise-rig-player"].waitForExistence(timeout: 5))
        selectRigStyle("Ink illustration", in: app)
        XCTAssertTrue(app.staticTexts["INK"].exists)
        selectRigStyle("Cel shaded", in: app)
        XCTAssertTrue(app.staticTexts["CEL SHADED"].exists)
        app.buttons["Cancel"].tap()

        XCTAssertTrue(start.waitForExistence(timeout: 5))
        start.tap()
        let player = app.buttons["exercise-rig-player"]
        XCTAssertTrue(player.waitForExistence(timeout: 5))
        XCTAssertTrue(player.isHittable)
        XCTAssertTrue(player.label.localizedCaseInsensitiveContains("Bench press"))
        let title = app.staticTexts["Bench press"].firstMatch
        XCTAssertTrue(title.exists)
        XCTAssertLessThanOrEqual(player.frame.maxY, title.frame.minY)
        XCTAssertTrue(app.staticTexts["CEL SHADED"].exists)

        let wasPlaying = player.value as? String == "Playing"
        player.tap()
        XCTAssertEqual(player.value as? String, wasPlaying ? "Paused" : "Playing")
        selectRigStyle("Ink illustration", in: app)
    }

    private func scrollTo(_ element: XCUIElement, in app: XCUIApplication) {
        for _ in 0..<4 where !element.isHittable { app.swipeUp() }
        XCTAssertTrue(element.isHittable)
    }

    private func selectRigStyle(_ title: String, in app: XCUIApplication) {
        let picker = app.buttons["exercise-demo-source-toggle"]
        for _ in 0..<4 where !picker.isHittable { app.swipeUp() }
        XCTAssertTrue(picker.isHittable)
        picker.tap()
        app.buttons[title].tap()
    }
}
