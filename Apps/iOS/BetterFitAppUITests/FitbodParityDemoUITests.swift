import XCTest

/// End-to-end verification and visual capture of Fitbod-parity flows:
/// Workout Customizer, Active Session Pro Tools (Plate Calculator, Set Types, Exertion),
/// Interactive Body Recovery Map + Manual Override, Strength Score & Trends, and Log Past Workout.
final class FitbodParityDemoUITests: XCTestCase {
    var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["UI_TESTING", "DEMO_MODE"]
        app.launch()
    }

    override func tearDownWithError() throws {
        app?.terminate()
        app = nil
    }

    // MARK: - Full Fitbod Parity Journey

    func testFitbodParityEndToEndAndCaptureDemo() throws {
        let tabBar = app.tabBars.firstMatch
        XCTAssertTrue(tabBar.waitForExistence(timeout: 10), "Tab bar should load")

        // 1. Plan tab + Workout Customizer
        attachScreenshot("01-plan-home")
        let customize = app.buttons["plan-customize"]
        XCTAssertTrue(customize.waitForExistence(timeout: 5), "Customize quick action should exist")
        customize.tap()
        XCTAssertTrue(app.staticTexts["Customize workout"].waitForExistence(timeout: 5))
        attachScreenshot("02-workout-customizer")
        app.buttons["Cancel"].tap()

        // 2. Active Workout Pro Tools (3D Animated Exercise Model + Plate Calculator)
        let startButton = app.buttons["Start workout"]
        XCTAssertTrue(startButton.waitForExistence(timeout: 5))
        startButton.tap()
        XCTAssertTrue(app.buttons["session-primary-action"].waitForExistence(timeout: 8))
        attachScreenshot("03-active-workout-pro-tools")

        // Switch exercise demo to real-time interactive 3D Model and verify/capture it
        let styleToggle = app.buttons["exercise-demo-source-toggle"]
        if styleToggle.waitForExistence(timeout: 4) {
            styleToggle.tap()
            let model3DOption = app.buttons["3D Model"]
            if model3DOption.waitForExistence(timeout: 3) {
                model3DOption.tap()
                XCTAssertTrue(
                    app.descendants(matching: .any)["exercise-3d-player"].waitForExistence(timeout: 5),
                    "Interactive 3D exercise model should render"
                )
                attachScreenshot("03b-active-workout-3d-model")
            }
        }

        let plateButton = app.buttons["session-plate-calculator"]
        XCTAssertTrue(plateButton.waitForExistence(timeout: 5), "Plate calculator action should exist")
        plateButton.tap()
        XCTAssertTrue(app.descendants(matching: .any)["plate-calculator-sheet"].waitForExistence(timeout: 5))
        attachScreenshot("04-plate-calculator")
        app.buttons["Close"].tap()

        // Close active session back to plan
        let backToPlan = app.buttons["Back to plan"]
        if backToPlan.waitForExistence(timeout: 3) {
            backToPlan.tap()
        }

        // 3. Body Recovery Map (Realistic 2D + Interactive 3D + Manual Override)
        tabBar.buttons["Body"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["recovery-body-map"].waitForExistence(timeout: 5))
        attachScreenshot("05-recovery-body-map")

        let modeControl = app.segmentedControls["recovery-map-mode"]
        if modeControl.waitForExistence(timeout: 4), modeControl.buttons["3D"].exists {
            modeControl.buttons["3D"].tap()
            XCTAssertTrue(
                app.descendants(matching: .any)["recovery-body-map"].waitForExistence(timeout: 5),
                "Interactive 3D body map should render"
            )
            attachScreenshot("05b-recovery-body-map-3d")
            modeControl.buttons["2D"].tap()
        }

        app.swipeUp()
        let chestRow = app.buttons["recovery-row-chest"]
        for _ in 0..<4 where !chestRow.isHittable {
            app.swipeUp()
        }
        XCTAssertTrue(chestRow.waitForExistence(timeout: 5))
        chestRow.tap()
        XCTAssertTrue(app.sliders["recovery-override-slider"].waitForExistence(timeout: 5))
        attachScreenshot("06-recovery-manual-override")
        app.buttons["Cancel"].tap()

        // 4. Log tab + Log Past Workout -> populates real Strength Score & Trends
        tabBar.buttons["Log"].tap()
        let addPast = app.buttons["Log a past workout"]
        for _ in 0..<4 where !addPast.isHittable {
            app.swipeUp()
        }
        XCTAssertTrue(addPast.waitForExistence(timeout: 5))
        addPast.tap()
        XCTAssertTrue(app.staticTexts["Log Past Workout"].waitForExistence(timeout: 5))
        attachScreenshot("07-log-past-workout")
        app.buttons["log-past-save"].tap()
        XCTAssertFalse(app.staticTexts["Log Past Workout"].waitForExistence(timeout: 3))

        // 5. Targets tab -> Strength Score & Real Trends Charts
        tabBar.buttons["Targets"].tap()
        let openTrends = app.descendants(matching: .any)["targets-open-trends"]
        for _ in 0..<5 where !openTrends.isHittable {
            app.swipeUp()
        }
        XCTAssertTrue(openTrends.waitForExistence(timeout: 5))
        openTrends.tap()
        XCTAssertTrue(app.descendants(matching: .any)["trends-view"].waitForExistence(timeout: 5))
        attachScreenshot("08-strength-score-trends")
    }

    func testGymPresetsAndAppleSignInCaptureDemo() throws {
        app.terminate()
        app.launchArguments = ["UI_TESTING", "DEMO_MODE", "UI_TESTING_SIGNIN"]
        app.launch()

        // 6. Multi-Gym Presets & Available Weights
        let gymButton = app.buttons["plan-gym"]
        XCTAssertTrue(gymButton.waitForExistence(timeout: 10), "Gym button should appear on Plan")
        gymButton.tap()
        XCTAssertTrue(
            app.descendants(matching: .any)["gym-weights-section"].waitForExistence(timeout: 5)
                || app.buttons["gym-preset-homeGym"].waitForExistence(timeout: 5),
            "Gym settings with presets should open"
        )
        attachScreenshot("09-gym-presets-weights")
        if app.buttons["Done"].exists {
            app.buttons["Done"].tap()
        }

        // 7. Profile -> Sign in with Apple / Google / Email / Guest sheet
        let profile = app.buttons["Profile"]
        XCTAssertTrue(profile.waitForExistence(timeout: 5))
        profile.tap()
        let signInPrompt = app.buttons["Sign in to sync"]
        for _ in 0..<5 where !(signInPrompt.exists && signInPrompt.isHittable) {
            app.swipeUp()
        }
        XCTAssertTrue(signInPrompt.waitForExistence(timeout: 5))
        signInPrompt.tap()
        XCTAssertTrue(
            app.descendants(matching: .any)["signin-apple-button"].waitForExistence(timeout: 5),
            "Sign in with Apple button should be visible"
        )
        attachScreenshot("10-apple-sign-in")
    }

    // MARK: - Helpers

    private func attachScreenshot(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
