import XCTest

final class OnboardingUITests: XCTestCase {
    private func makeOnboardingApp(id: String = UUID().uuidString) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["UI_TESTING"]
        app.launchEnvironment = [
            "SUPABASE_URL": "",
            "SUPABASE_ANON_KEY": "",
            "BETTERFIT_UI_TEST_ONBOARDING_ID": id
        ]
        return app
    }

    private func scrollToElement(_ element: XCUIElement, in app: XCUIApplication, maxSwipes: Int = 6) {
        var swipes = 0
        while (!element.exists || !element.isHittable) && swipes < maxSwipes {
            app.swipeUp()
            swipes += 1
        }
    }

    private func completeStrengthRoutine(in app: XCUIApplication) {
        let getStarted = app.buttons["onboarding-get-started"]
        XCTAssertTrue(getStarted.waitForExistence(timeout: 10))
        getStarted.tap()

        let strengthGoal = app.buttons["onboarding-goal-strength"]
        XCTAssertTrue(strengthGoal.waitForExistence(timeout: 5))
        strengthGoal.tap()
        XCTAssertEqual(strengthGoal.value as? String, "Selected")
        app.buttons["onboarding-next-button"].tap()

        let intermediate = app.buttons["onboarding-experience-intermediate"]
        XCTAssertTrue(intermediate.waitForExistence(timeout: 5))
        intermediate.tap()
        XCTAssertEqual(intermediate.value as? String, "Selected")

        let sixtyMin = app.buttons["onboarding-duration-60"]
        scrollToElement(sixtyMin, in: app)
        sixtyMin.tap()

        let incrementDays = app.buttons["onboarding-days-increment"]
        scrollToElement(incrementDays, in: app)
        incrementDays.tap()
        XCTAssertTrue(app.staticTexts["4 days per week"].waitForExistence(timeout: 3))

        let kgUnit = app.buttons["onboarding-unit-kg"]
        scrollToElement(kgUnit, in: app)
        kgUnit.tap()
        XCTAssertEqual(kgUnit.value as? String, "Selected")
        app.buttons["onboarding-next-button"].tap()
    }

    func testCustomChoicesDriveFirstWorkoutDurationAndPersistThroughRelaunch() throws {
        continueAfterFailure = false
        let app = makeOnboardingApp()
        app.launch()
        defer { app.terminate() }

        completeStrengthRoutine(in: app)

        let homeDumbbells = app.buttons["onboarding-preset-homeDumbbells"]
        XCTAssertTrue(homeDumbbells.waitForExistence(timeout: 5))
        homeDumbbells.tap()
        XCTAssertEqual(app.buttons["gym-equipment-dumbbell"].value as? String, "Available")
        XCTAssertEqual(app.buttons["gym-equipment-barbell"].value as? String, "Not available")
        app.buttons["onboarding-next-button"].tap()

        XCTAssertTrue(app.staticTexts["Your plan is ready"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Build strength"].exists)
        XCTAssertTrue(app.staticTexts["Intermediate"].exists)
        XCTAssertTrue(app.staticTexts["4 days/wk · Upper / lower"].exists)
        XCTAssertTrue(app.staticTexts["60 min · kg"].exists)
        app.buttons["onboarding-finish-button"].tap()

        let tabs = app.tabBars.firstMatch
        XCTAssertTrue(tabs.waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["Upper Day"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["60'"].firstMatch.waitForExistence(timeout: 5))

        let firstExercise = app.buttons["plan-exercise-0"]
        XCTAssertTrue(firstExercise.waitForExistence(timeout: 5))
        let firstValue = firstExercise.value as? String ?? ""
        XCTAssertTrue(firstValue.contains("4 sets × 3"), "Expected strength sets×reps, got: \(firstValue)")

        app.terminate()
        app.launch()
        XCTAssertTrue(tabs.waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["onboarding-get-started"].exists)
        XCTAssertTrue(app.staticTexts["Upper Day"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["60'"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(firstExercise.waitForExistence(timeout: 5))
    }

    func testBackNavigationPreservesSelectionsAndPreventsEmptyEquipment() throws {
        continueAfterFailure = false
        let app = makeOnboardingApp()
        app.launch()
        defer { app.terminate() }

        let getStarted = app.buttons["onboarding-get-started"]
        XCTAssertTrue(getStarted.waitForExistence(timeout: 10))
        getStarted.tap()

        let hypertrophy = app.buttons["onboarding-goal-hypertrophy"]
        XCTAssertTrue(hypertrophy.waitForExistence(timeout: 5))
        hypertrophy.tap()
        app.buttons["onboarding-next-button"].tap()

        let advanced = app.buttons["onboarding-experience-advanced"]
        XCTAssertTrue(advanced.waitForExistence(timeout: 5))
        advanced.tap()
        let thirtyMin = app.buttons["onboarding-duration-30"]
        scrollToElement(thirtyMin, in: app)
        thirtyMin.tap()
        app.buttons["onboarding-next-button"].tap()

        let bodyweightPreset = app.buttons["onboarding-preset-bodyweightOnly"]
        XCTAssertTrue(bodyweightPreset.waitForExistence(timeout: 5))
        bodyweightPreset.tap()

        let bodyweightRow = app.buttons["gym-equipment-bodyweight"]
        scrollToElement(bodyweightRow, in: app)
        XCTAssertEqual(bodyweightRow.value as? String, "Available")
        bodyweightRow.tap()

        XCTAssertEqual(bodyweightRow.value as? String, "Available")
        XCTAssertTrue(
            app.staticTexts["Keep at least one equipment option selected so BetterFit can build your first workout."]
                .waitForExistence(timeout: 3)
        )

        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(app.staticTexts["Make a training plan"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.buttons["onboarding-experience-advanced"].value as? String, "Selected")

        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(app.staticTexts["What are you training for?"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.buttons["onboarding-goal-hypertrophy"].value as? String, "Selected")
    }
}
