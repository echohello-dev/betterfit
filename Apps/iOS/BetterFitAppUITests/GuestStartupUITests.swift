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
        XCTAssertTrue(app.staticTexts["Make a training plan"].waitForExistence(timeout: 5))
        app.buttons["Set up my gym"].tap()
        XCTAssertTrue(app.staticTexts["Set up your gym"].waitForExistence(timeout: 5))

        app.buttons["Bodyweight only"].tap()
        XCTAssertEqual(app.buttons["gym-equipment-barbell"].value as? String, "Not available")
        app.buttons["Skip gym setup"].tap()

        let tabs = app.tabBars.firstMatch
        XCTAssertTrue(tabs.waitForExistence(timeout: 10))
        XCTAssertEqual(tabs.buttons.count, 4)
        XCTAssertTrue(tabs.buttons["Workout"].exists)
        XCTAssertTrue(tabs.buttons["Body"].exists)
        XCTAssertTrue(tabs.buttons["Targets"].exists)
        XCTAssertTrue(tabs.buttons["Log"].exists)
        XCTAssertTrue(app.staticTexts["Full Body Day"].firstMatch.waitForExistence(timeout: 5))

        app.terminate()
        app.launch()
        XCTAssertTrue(tabs.waitForExistence(timeout: 10))
        XCTAssertFalse(start.exists)
    }
}
