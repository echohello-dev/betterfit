import XCTest

final class GuestStartupUITests: XCTestCase {
    func testOnboardingWithoutBackendCreatesPlanAndSkipsSetupOnRelaunch() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["UI_TESTING"]
        app.launchEnvironment = [
            "SUPABASE_URL": "",
            "SUPABASE_ANON_KEY": "",
            "BETTERFIT_UI_TEST_ONBOARDING_ID": UUID().uuidString
        ]
        app.launch()
        defer { app.terminate() }

        let start = app.buttons["Get started"]
        XCTAssertTrue(start.waitForExistence(timeout: 10))
        start.tap()

        XCTAssertTrue(app.staticTexts["What are you training for?"].waitForExistence(timeout: 5))
        app.buttons["onboarding-next-button"].tap()

        XCTAssertTrue(app.staticTexts["Make a training plan"].waitForExistence(timeout: 5))
        app.buttons["Set up my gym"].tap()

        XCTAssertTrue(app.staticTexts["Set up your gym"].waitForExistence(timeout: 5))
        app.buttons["Bodyweight only"].tap()
        XCTAssertEqual(app.buttons["gym-equipment-barbell"].value as? String, "Not available")
        app.buttons["Preview my plan"].tap()

        XCTAssertTrue(app.staticTexts["Your plan is ready"].waitForExistence(timeout: 5))
        app.buttons["View my plan"].tap()

        let tabs = app.tabBars.firstMatch
        XCTAssertTrue(tabs.waitForExistence(timeout: 10))
        XCTAssertEqual(tabs.buttons.count, 4)
        XCTAssertTrue(tabs.buttons["Workout"].exists)
        XCTAssertTrue(tabs.buttons["Body"].exists)
        XCTAssertTrue(tabs.buttons["Targets"].exists)
        XCTAssertTrue(tabs.buttons["Log"].exists)
        XCTAssertTrue(app.staticTexts["Full Body Day"].firstMatch.waitForExistence(timeout: 5))
        let firstExercise = app.buttons["plan-exercise-0"]
        XCTAssertTrue(firstExercise.waitForExistence(timeout: 5))
        XCTAssertEqual(firstExercise.label, "Bodyweight squat")

        app.terminate()
        app.launch()
        XCTAssertTrue(tabs.waitForExistence(timeout: 10))
        XCTAssertFalse(start.exists)
        XCTAssertTrue(firstExercise.waitForExistence(timeout: 5))
        XCTAssertEqual(firstExercise.label, "Bodyweight squat")

        let gym = app.buttons["plan-gym"]
        gym.tap()
        let barbell = app.buttons["gym-equipment-barbell"]
        XCTAssertTrue(barbell.waitForExistence(timeout: 5))
        XCTAssertEqual(barbell.value as? String, "Not available")
        app.buttons["Select all"].tap()
        app.buttons["gym-settings-done"].tap()
        XCTAssertEqual(firstExercise.label, "Goblet squat")
    }
}
