import XCTest

/// Regression tests verifying that normal (non-demo) fresh installs and existing users
/// see honest Workout Home suggestions/history and honest Profile stats without fabricated data.
final class HonestHomeAndProfileUITests: XCTestCase {
    func testFreshGuestHomeAndProfileShowHonestDataAndUpdateAfterWorkout() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["UI_TESTING", "DEMO_MODE"]
        app.launch()
        defer { app.terminate() }
        XCTAssertTrue(app.buttons["Start workout"].waitForExistence(timeout: 10))
        app.terminate()

        app.launchArguments = ["UI_TESTING"]
        app.launchEnvironment = [
            "SUPABASE_URL": "",
            "SUPABASE_ANON_KEY": "",
            "BETTERFIT_UI_TEST_ONBOARDING_ID": UUID().uuidString
        ]
        app.launch()

        // Guided onboarding lets the user pick a session length; the earlier flow estimates one.
        let isGuidedFlow = completeBodyweightOnboarding(in: app)
        verifyFreshHomeSuggestionsAndFrequentEmpty(in: app, isGuidedFlow: isGuidedFlow)
        verifyFreshProfileZeroStats(in: app)
        completeOneSetAndFinishWorkout(in: app)
        verifyExistingUserHomeAndProfile(in: app)

        // Reuse the guest suite to verify persistence across a cold launch.
        app.terminate()
        app.launch()
        XCTAssertTrue(app.tabBars.firstMatch.waitForExistence(timeout: 10))
        verifyExistingUserHomeAndProfile(in: app)
    }

    // MARK: - Journey Steps

    private func completeBodyweightOnboarding(in app: XCUIApplication) -> Bool {
        // "Get started" is the button label in both onboarding flows.
        tapRequired(app.buttons["Get started"], timeout: 10)

        // Guided onboarding (#160) opens on a goal step; the earlier flow goes straight to the plan.
        let goalHeading = app.staticTexts["What are you training for?"]
        let planHeading = app.staticTexts["Make a training plan"]
        let eitherScreen = XCTNSPredicateExpectation(
            predicate: NSPredicate { _, _ in goalHeading.exists || planHeading.exists },
            object: nil
        )
        XCTAssertEqual(XCTWaiter.wait(for: [eitherScreen], timeout: 10), .completed, "No onboarding step appeared")
        let isGuidedFlow = goalHeading.exists

        if isGuidedFlow {
            tapRequired(app.buttons["onboarding-next-button"])
        }
        XCTAssertTrue(planHeading.waitForExistence(timeout: 5))
        if isGuidedFlow {
            let sixtyMinutes = app.buttons["onboarding-duration-60"]
            let next = app.buttons["onboarding-next-button"]
            XCTAssertTrue(next.waitForExistence(timeout: 5))
            app.scrollForTap(sixtyMinutes, below: app.frame.minY + 100, above: next.frame.minY - 24)
            sixtyMinutes.tap()
            XCTAssertTrue((sixtyMinutes.value as? String)?.hasPrefix("Selected") == true)
        }
        tapRequired(app.buttons["Set up my gym"])
        XCTAssertTrue(app.staticTexts["Set up your gym"].waitForExistence(timeout: 5))
        tapRequired(app.buttons["Bodyweight only"])

        if isGuidedFlow {
            XCTAssertEqual(app.buttons["gym-equipment-barbell"].value as? String, "Not available")
            tapRequired(app.buttons["Preview my plan"])
            XCTAssertTrue(app.staticTexts["Your plan is ready"].waitForExistence(timeout: 5))
            XCTAssertTrue(app.staticTexts.matching(
                NSPredicate(format: "label BEGINSWITH '60 min ·'")
            ).firstMatch.waitForExistence(timeout: 5))
            XCTAssertTrue(app.staticTexts["My gym · Bodyweight only"].waitForExistence(timeout: 5))
            attachScreenshot("fresh-bodyweight-review", of: app)
            tapRequired(app.buttons["onboarding-finish-button"])
        } else {
            tapRequired(app.buttons["View my plan"])
        }

        XCTAssertTrue(app.tabBars.firstMatch.waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["Full Body Day"].firstMatch.waitForExistence(timeout: 5))
        return isGuidedFlow
    }

    private func verifyFreshHomeSuggestionsAndFrequentEmpty(
        in app: XCUIApplication,
        isGuidedFlow: Bool
    ) {
        let otherSection = app.staticTexts.matching(
            NSPredicate(format: "label CONTAINS[c] 'Start something else'")
        ).firstMatch
        scrollUntilVisible(otherSection, in: app)
        XCTAssertTrue(otherSection.exists, "Start something else section should be visible")
        XCTAssertFalse(app.staticTexts["Legs A"].exists, "Demo 'Legs A' must not appear in normal mode")
        XCTAssertFalse(app.staticTexts["Push B"].exists, "Demo 'Push B' must not appear in normal mode")

        let firstSuggested = app.staticTexts["home-suggested-row-0"]
        scrollUntilHittable(firstSuggested, in: app)
        XCTAssertTrue(firstSuggested.exists, "Equipment-compatible suggested session should appear")
        attachScreenshot("fresh-home-suggested", of: app)
        firstSuggested.tap()

        XCTAssertTrue(
            app.staticTexts.matching(NSPredicate(format: "label CONTAINS[c] 'Suggested workout'"))
                .firstMatch.waitForExistence(timeout: 5),
            "Tapping a suggested row should open WorkoutPreviewScreen"
        )
        XCTAssertFalse(app.staticTexts["Back squat"].exists, "Barbell Back squat must not appear for Bodyweight")
        XCTAssertFalse(app.staticTexts["Leg press"].exists, "Machine Leg press must not appear for Bodyweight")
        XCTAssertTrue(app.buttons["preview-start-workout"].exists, "Preview must show Start workout button")
        let duration = app.staticTexts.matching(NSPredicate(format: "label MATCHES %@", "[1-9][0-9]*'")).firstMatch
        XCTAssertTrue(duration.waitForExistence(timeout: 5))
        let plannedLength = duration.label
        if isGuidedFlow {
            XCTAssertEqual(plannedLength, "60'", "Preview must use the chosen length")
        }
        attachScreenshot("fresh-suggested-preview", of: app)

        // Adopting the suggestion must keep that length on today's session.
        tapRequired(app.buttons["Use plan"])
        XCTAssertTrue(app.buttons["Use plan"].waitForNonExistence(timeout: 5))
        for _ in 0..<8 where !app.staticTexts[plannedLength].firstMatch.isHittable {
            app.swipeDown()
        }
        XCTAssertTrue(app.staticTexts[plannedLength].firstMatch.waitForExistence(timeout: 5))
        attachScreenshot("fresh-home-adopted", of: app)
        verifyEmptyFrequent(in: app)
    }

    private func verifyEmptyFrequent(in app: XCUIApplication) {
        let frequentTab = app.buttons["Frequent"]
        scrollUntilHittable(frequentTab, in: app)
        frequentTab.tap()
        XCTAssertTrue(
            app.staticTexts["No frequent workouts yet"].waitForExistence(timeout: 5),
            "Fresh user should see an honest empty state under Frequent"
        )
        app.scrollForTap(
            app.staticTexts["No frequent workouts yet"], below: app.buttons["Profile"].frame.maxY,
            above: app.buttons["Start workout"].frame.minY
        )
        attachScreenshot("fresh-home-frequent-empty", of: app)
        XCTAssertFalse(app.staticTexts["home-frequent-row-0"].exists)
        XCTAssertFalse(app.staticTexts["Pull B"].exists, "Hardcoded 'Pull B' must not appear in normal mode")
        XCTAssertFalse(
            app.staticTexts.matching(NSPredicate(format: "label CONTAINS[c] 'Done 14 times'")).firstMatch.exists,
            "Hardcoded 'Done 14 times' must not appear in normal mode"
        )
    }

    private func verifyFreshProfileZeroStats(in app: XCUIApplication) {
        openProfile(in: app)
        XCTAssertTrue(app.staticTexts["Guest"].firstMatch.waitForExistence(timeout: 3))
        attachScreenshot("fresh-profile-top", of: app)
        XCTAssertFalse(app.staticTexts["41k"].exists, "Fabricated '41k' volume must not appear on fresh profile")
        XCTAssertFalse(app.staticTexts["186"].exists, "Fabricated '186' minutes must not appear on fresh profile")

        let recordsEmpty = app.staticTexts["No personal records yet"]
        scrollUntilVisible(recordsEmpty, in: app)
        XCTAssertTrue(recordsEmpty.exists, "Fresh profile should show honest empty state for personal records")
        XCTAssertFalse(app.staticTexts["Trap bar deadlift"].exists, "Fabricated PR must not appear")
        XCTAssertFalse(app.staticTexts["345 lb"].exists, "Fabricated PR weight must not appear")

        let achievementsCount = app.staticTexts["profile-achievements-count"]
        scrollUntilVisible(achievementsCount, in: app)
        XCTAssertEqual(achievementsCount.label, "0/4", "Fresh profile should show 0/4 achievements")
        XCTAssertFalse(app.staticTexts["2/4"].exists, "Fabricated '2/4' achievements must not appear")

        let yearEmpty = app.staticTexts["No activity yet"]
        scrollUntilHittable(yearEmpty, in: app)
        XCTAssertTrue(yearEmpty.exists, "Fresh profile should show honest empty state instead of fake heatmap")
        XCTAssertTrue(
            app.staticTexts.matching(NSPredicate(format: "label CONTAINS[c] '0 workouts logged'")).firstMatch.exists,
            "Fresh profile should show '0 workouts logged'"
        )
        XCTAssertFalse(
            app.staticTexts.matching(NSPredicate(format: "label CONTAINS[c] '112 workouts logged'")).firstMatch.exists,
            "Fabricated '112 workouts logged' must not appear"
        )
        XCTAssertFalse(
            app.descendants(matching: .any)["profile-year-heatmap"].exists,
            "Fresh profile must not render a fake heatmap"
        )
        attachScreenshot("fresh-profile-empty-year", of: app)
        app.buttons["Close"].tap()
    }

    private func completeOneSetAndFinishWorkout(in app: XCUIApplication) {
        let startWorkout = app.buttons["Start workout"]
        XCTAssertTrue(startWorkout.waitForExistence(timeout: 5))
        startWorkout.tap()

        let logSet = app.buttons["session-primary-action"]
        XCTAssertTrue(logSet.waitForExistence(timeout: 5))
        logSet.tap()

        let finishButton = app.buttons["Finish workout"]
        app.scrollInWorkout(to: finishButton)
        XCTAssertTrue(finishButton.waitForExistence(timeout: 5))
        finishButton.tap()

        let confirmFinish = app.buttons["Finish & save"]
        XCTAssertTrue(confirmFinish.waitForExistence(timeout: 5))
        confirmFinish.tap()

        let summaryDone = app.buttons["Done"]
        XCTAssertTrue(summaryDone.waitForExistence(timeout: 5))
        summaryDone.tap()
    }

    private func verifyExistingUserHomeAndProfile(in app: XCUIApplication) {
        let frequentTab = app.buttons["Frequent"]
        scrollUntilHittable(frequentTab, in: app)
        frequentTab.tap()
        let firstFrequent = app.staticTexts["home-frequent-row-0"]
        app.scrollForTap(
            firstFrequent, below: app.buttons["Profile"].frame.maxY,
            above: app.buttons["Start workout"].frame.minY
        )
        XCTAssertTrue(firstFrequent.waitForExistence(timeout: 5), "Completed workout should appear in Frequent")
        let count = app.staticTexts.matching(NSPredicate(format: "label CONTAINS[c] 'Done once'")).firstMatch
        XCTAssertTrue(count.exists, "Completed workout should display honest count 'Done once'")
        app.scrollForTap(
            count, below: app.buttons["Profile"].frame.maxY,
            above: app.buttons["Start workout"].frame.minY
        )
        XCTAssertLessThanOrEqual(count.frame.maxY, app.buttons["Start workout"].frame.minY)
        attachScreenshot("existing-home-frequent", of: app)
        firstFrequent.tap()
        XCTAssertTrue(
            app.staticTexts.matching(NSPredicate(format: "label CONTAINS[c] 'Previous workout'"))
                .firstMatch.waitForExistence(timeout: 5),
            "Tapping a frequent workout should open its preview"
        )
        XCTAssertTrue(app.buttons["preview-start-workout"].exists)
        app.buttons["Close"].tap()

        openProfile(in: app)
        let loggedCaption = app.staticTexts.matching(
            NSPredicate(format: "label CONTAINS[c] '1 workout logged'")
        ).firstMatch
        scrollUntilHittable(loggedCaption, in: app)
        XCTAssertTrue(loggedCaption.exists, "Profile should show '1 workout logged' after real completion")
        XCTAssertFalse(app.staticTexts["No activity yet"].exists)
        attachScreenshot("existing-profile-year", of: app)
    }

    // MARK: - Helpers

    private func attachScreenshot(_ name: String, of app: XCUIApplication) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func tapRequired(_ element: XCUIElement, timeout: TimeInterval = 5) {
        XCTAssertTrue(element.waitForExistence(timeout: timeout), "Missing required element: \(element)")
        element.tap()
    }

    private func openProfile(in app: XCUIApplication) {
        let profileButton = app.buttons["Profile"]
        XCTAssertTrue(profileButton.waitForExistence(timeout: 5))
        profileButton.tap()
        XCTAssertTrue(app.buttons["Close"].waitForExistence(timeout: 5))
    }

    private func scrollUntilVisible(_ element: XCUIElement, in app: XCUIApplication, maxSwipes: Int = 8) {
        for _ in 0..<maxSwipes {
            if element.exists { return }
            app.swipeUp()
        }
    }

    private func scrollUntilHittable(_ element: XCUIElement, in app: XCUIApplication, maxSwipes: Int = 8) {
        for _ in 0..<maxSwipes {
            if element.exists && element.isHittable { return }
            app.swipeUp()
        }
    }
}
