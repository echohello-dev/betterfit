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
        scrollClearOfFooter(sixtyMin, in: app)
        sixtyMin.tap()
        XCTAssertTrue((sixtyMin.value as? String)?.hasPrefix("Selected") == true)

        let incrementDays = app.buttons["onboarding-days-increment"]
        scrollClearOfFooter(incrementDays, in: app)
        incrementDays.tap()
        XCTAssertTrue(app.staticTexts["4 days per week"].waitForExistence(timeout: 3))

        let kgUnit = app.buttons["onboarding-unit-kg"]
        scrollClearOfFooter(kgUnit, in: app)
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
        XCTAssertTrue(app.staticTexts["My gym · 2 pieces of equipment"].exists)
        app.buttons["onboarding-finish-button"].tap()

        let tabs = app.tabBars.firstMatch
        XCTAssertTrue(tabs.waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["Upper Day"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["60'"].firstMatch.waitForExistence(timeout: 5))

        let firstExercise = app.buttons["plan-exercise-0"]
        XCTAssertTrue(firstExercise.waitForExistence(timeout: 5))
        let firstValue = firstExercise.value as? String ?? ""
        XCTAssertTrue(firstValue.contains("4 sets × 3"), "Expected strength sets×reps, got: \(firstValue)")

        // Removing and adding exercises keeps the chosen duration.
        firstExercise.swipeLeft()
        let remove = app.buttons["Remove exercise"]
        XCTAssertTrue(remove.waitForExistence(timeout: 5))
        remove.tap()
        XCTAssertTrue(app.staticTexts["60'"].firstMatch.waitForExistence(timeout: 5))

        let addExercise = app.buttons["Add exercise"]
        scrollClearOfFooter(addExercise, in: app)
        addExercise.tap()
        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap()
        search.typeText("cable row")
        let match = app.buttons["exercise-picker-Seated Cable Row"]
        XCTAssertTrue(match.waitForExistence(timeout: 5))
        match.tap()
        let confirm = app.buttons["exercise-picker-confirm"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        confirm.tap()
        let sheetDismissed = expectation(
            for: NSPredicate(format: "exists == false"),
            evaluatedWith: confirm
        )
        wait(for: [sheetDismissed], timeout: 5)
        for _ in 0..<6 where !app.staticTexts["60'"].firstMatch.exists {
            app.swipeDown()
        }
        XCTAssertTrue(app.staticTexts["60'"].firstMatch.waitForExistence(timeout: 5))

        app.terminate()
        app.launch()
        XCTAssertTrue(tabs.waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["onboarding-get-started"].exists)
        XCTAssertTrue(app.staticTexts["Upper Day"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["60'"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(firstExercise.waitForExistence(timeout: 5))

        app.buttons["Start workout"].tap()
        let title = app.staticTexts["session-workout-title"]
        XCTAssertTrue(title.waitForExistence(timeout: 10))
        XCTAssertEqual(title.value as? String, "Planned for 60 minutes")
        let elapsed = app.staticTexts["session-elapsed-time"]
        XCTAssertTrue(elapsed.waitForExistence(timeout: 5))
        XCTAssertTrue(elapsed.label.hasPrefix("00:00:"), "Elapsed time started at \(elapsed.label)")
        let evidence = XCTAttachment(screenshot: app.screenshot())
        evidence.name = "active-session-after-60-minute-setup"
        evidence.lifetime = .keepAlways
        add(evidence)
    }

    func testSkippingGymStillRequiresPlanReview() {
        continueAfterFailure = false
        let app = makeOnboardingApp()
        app.launch()
        defer { app.terminate() }
        for id in ["onboarding-get-started", "onboarding-next-button", "onboarding-next-button",
                   "onboarding-preset-bodyweightOnly", "onboarding-skip-gym"] {
            let button = app.buttons[id]
            XCTAssertTrue(button.waitForExistence(timeout: 10))
            button.tap()
        }
        let finish = app.buttons["onboarding-finish-button"]
        XCTAssertTrue(finish.waitForExistence(timeout: 5))
        XCTAssertFalse(app.tabBars.firstMatch.exists)
        finish.tap()
        XCTAssertTrue(app.tabBars.firstMatch.waitForExistence(timeout: 10))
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
        scrollClearOfFooter(thirtyMin, in: app)
        thirtyMin.tap()
        XCTAssertTrue((thirtyMin.value as? String)?.hasPrefix("Selected") == true)
        app.buttons["onboarding-next-button"].tap()

        let bodyweightPreset = app.buttons["onboarding-preset-bodyweightOnly"]
        XCTAssertTrue(bodyweightPreset.waitForExistence(timeout: 5))
        bodyweightPreset.tap()

        let bodyweightRow = app.buttons["gym-equipment-bodyweight"]
        scrollClearOfFooter(bodyweightRow, in: app)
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

extension XCTestCase {
    /// XCUITest reports a control behind a pinned footer or dock as hittable, but a tap there
    /// lands on the dock, so scroll until the control sits cleanly above any bottom chrome.
    func scrollClearOfFooter(_ element: XCUIElement, in app: XCUIApplication, maxDrags: Int = 12) {
        let bottomObstructions: [XCUIElement] = [
            app.buttons["onboarding-next-button"],
            app.buttons["onboarding-finish-button"],
            app.buttons["Start workout"],
            app.tabBars.firstMatch
        ]
        func bottomCutoffY() -> CGFloat? {
            bottomObstructions
                .filter { $0.exists && $0.frame.minY > 0 }
                .map { $0.frame.minY }
                .min()
        }
        func isClear() -> Bool {
            guard element.exists && element.isHittable else { return false }
            if let cutoff = bottomCutoffY() {
                return element.frame.maxY < cutoff - 24
            }
            return true
        }
        let window = app.windows.firstMatch
        let lower = window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.6))
        let upper = window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.35))
        for _ in 0..<maxDrags where !isClear() {
            lower.press(forDuration: 0.05, thenDragTo: upper)
        }
    }
}
