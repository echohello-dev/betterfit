import XCTest

/// UI tests for the Log tab: streak readout, consistency heatmap, tappable
/// saved workout history, detail inspection, unit-aware totals, and relaunch persistence.
final class LogViewUITests: XCTestCase {
    var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        app = XCUIApplication()
    }

    override func tearDownWithError() throws {
        app?.terminate()
        app = nil
    }

    // MARK: - Streak and Ledger

    func testLogShowsStreakConsistencyAndStats() throws {
        launchApp()
        navigateToLog()

        let streakLabel = app.staticTexts.matching(
            NSPredicate(format: "label CONTAINS[c] 'Current streak'")
        ).firstMatch
        XCTAssertTrue(streakLabel.waitForExistence(timeout: 3), "Streak readout should be visible")
        XCTAssertTrue(app.staticTexts["days"].exists, "Streak readout should show the days unit")

        let streakNote = app.staticTexts.matching(
            NSPredicate(format: "label CONTAINS 'Consistency compounds'")
        ).firstMatch
        let emptyNote = app.staticTexts.matching(
            NSPredicate(format: "label CONTAINS 'Start a session today'")
        ).firstMatch
        XCTAssertTrue(streakNote.exists || emptyNote.exists, "Streak note should be visible")

        XCTAssertTrue(app.staticTexts["26 weeks"].exists, "Consistency section should cover 26 weeks")

        let heatmap = app.descendants(matching: .any).matching(
            NSPredicate(format: "label CONTAINS[c] 'Training consistency heatmap'")
        ).firstMatch
        XCTAssertTrue(heatmap.exists, "Training consistency heatmap should be visible")

        let sessionsRow = app.staticTexts["Sessions"]
        scrollUntilHittable(sessionsRow)
        XCTAssertTrue(sessionsRow.exists, "All-time sessions row should be visible")
        XCTAssertTrue(app.staticTexts["Volume lifted"].exists, "All-time volume row should be visible")
        XCTAssertTrue(app.staticTexts["Time training"].exists, "All-time time row should be visible")
    }

    // MARK: - Log a Past Workout

    func testLogPastWorkoutRowOpensSheet() throws {
        launchApp()
        navigateToLog()

        let addRow = app.buttons["Log a past workout"]
        XCTAssertTrue(addRow.waitForExistence(timeout: 3), "Log a past workout row should be visible")
        scrollUntilHittable(addRow)
        XCTAssertTrue(addRow.isHittable, "Log a past workout row should be tappable")
        addRow.tap()

        // The sheet's content is a bare Text and iOS 26 does not expose it as a
        // Sheet element (app.sheets stays empty), so assert the label appears a
        // second time: once for the add-row button, once for the sheet content.
        let sheetContent = app.staticTexts.matching(
            NSPredicate(format: "label == %@", "Log a past workout")
        )
        let sheetPresented = expectation(
            for: NSPredicate(format: "count == 2"),
            evaluatedWith: sheetContent
        )
        wait(for: [sheetPresented], timeout: 3)

        app.swipeDown(velocity: .fast)
        sleep(1)
    }

    // MARK: - Partial Workout Inspection, Relaunch Persistence, and Units

    func testPartialWorkoutDetailsAndUnitAwareTotalsSurviveRelaunch() throws {
        // Launch in kg with demo auto-seeding disabled so we verify real logged data.
        launchApp(weightUnit: "kg", demoSeed: false)

        // Capture Targets count before finishing a partial workout so we assert the exact delta.
        navigateToTargets()
        let targetsBefore = targetsWorkoutsDoneCount()
        navigateToWorkout()

        // Start Legs A (4 planned exercises; first exercise is Squat with 4 sets).
        startLegsWorkout()

        // Log ONLY 1 set so this is a partial workout (remaining sets and 3 exercises stay unlogged).
        let logButton = app.buttons["session-primary-action"]
        XCTAssertTrue(logButton.waitForExistence(timeout: 5), "Active session primary action should appear")
        logButton.tap()
        XCTAssertTrue(
            app.staticTexts["1 of 4 logged"].waitForExistence(timeout: 5),
            "First set should be logged"
        )

        finishActiveSessionAndDismissSummary()

        // Inspect saved partial workout in LogView before relaunch.
        navigateToLog()
        let firstWorkoutRow = workoutRows().firstMatch
        XCTAssertTrue(firstWorkoutRow.waitForExistence(timeout: 5), "Saved partial workout row should appear")
        XCTAssertTrue(
            firstWorkoutRow.label.contains("1 exercise · 1 set"),
            "Row metadata should count only the 1 logged exercise and 1 logged set, got: \(firstWorkoutRow.label)"
        )
        XCTAssertTrue(
            firstWorkoutRow.label.contains("kg"),
            "Row volume should respect the selected kg unit, got: \(firstWorkoutRow.label)"
        )

        attachScreenshot("log-history-kg")
        // Tap row to open WorkoutLogDetailView.
        scrollUntilHittable(firstWorkoutRow)
        firstWorkoutRow.tap()

        XCTAssertTrue(
            app.staticTexts["workout-detail-title"].waitForExistence(timeout: 5),
            "Workout detail screen should push when tapping a saved session"
        )
        let partialNote = app.staticTexts.matching(
            NSPredicate(format: "label CONTAINS[c] 'Partial session'")
        ).firstMatch
        XCTAssertTrue(partialNote.exists, "Detail header should note that this was a partial session")

        let firstLoggedSet = app.staticTexts["workout-detail-set-0-0"]
        XCTAssertTrue(firstLoggedSet.waitForExistence(timeout: 3), "Logged Set 1 should be visible")
        XCTAssertTrue(
            firstLoggedSet.label.contains("kg"),
            "Logged set should display weight in kg, got: \(firstLoggedSet.label)"
        )
        XCTAssertFalse(
            app.staticTexts["workout-detail-set-0-1"].exists,
            "Unlogged planned Set 2 must not appear as a logged set"
        )

        attachScreenshot("log-detail-partial-kg")
        // Verify skipped exercises appear under Not logged rather than What you lifted.
        let notLoggedHeader = app.staticTexts.matching(
            NSPredicate(format: "label CONTAINS[c] 'Not logged'")
        ).firstMatch
        scrollUntilExists(notLoggedHeader)
        XCTAssertTrue(notLoggedHeader.exists, "Skipped exercises should appear under Not logged")

        attachScreenshot("log-detail-not-logged")
        // Cold relaunch in kg and verify saved session, detail, and streak survive intact.
        app.terminate()
        launchApp(weightUnit: "kg", demoSeed: false)
        navigateToLog()

        let reloadedRow = workoutRows().firstMatch
        XCTAssertTrue(
            reloadedRow.waitForExistence(timeout: 5),
            "Saved partial workout must survive cold relaunch"
        )
        attachScreenshot("log-history-after-relaunch")
        XCTAssertTrue(
            reloadedRow.label.contains("1 exercise · 1 set"),
            "Relaunched row should preserve exact completed-set metadata, got: \(reloadedRow.label)"
        )
        let zeroStreakNote = app.staticTexts.matching(
            NSPredicate(format: "label CONTAINS 'Start a session today'")
        ).firstMatch
        XCTAssertFalse(zeroStreakNote.exists, "Active streak should survive relaunch")

        // Verify Targets weekly count incremented by 1 and today's plan day stays completed after relaunch.
        navigateToTargets()
        XCTAssertEqual(
            targetsWorkoutsDoneCount(),
            targetsBefore + 1,
            "Partial session with a logged set should increment weekly targets and survive relaunch"
        )
        let todayCompleted = app.staticTexts["Today · Completed"]
        scrollUntilExists(todayCompleted)
        XCTAssertTrue(todayCompleted.exists, "Today's plan day should show completed after a logged session")

        // Relaunch with lbs unit preference and verify LogView + detail convert cleanly.
        app.terminate()
        launchApp(weightUnit: "lbs", demoSeed: false)
        navigateToLog()

        let poundsRow = workoutRows().firstMatch
        XCTAssertTrue(poundsRow.waitForExistence(timeout: 5))
        XCTAssertTrue(
            poundsRow.label.contains("lbs"),
            "Saved row volume should convert to lbs when lbs is selected, got: \(poundsRow.label)"
        )
        scrollUntilHittable(poundsRow)
        poundsRow.tap()

        let poundsSet = app.staticTexts["workout-detail-set-0-0"]
        XCTAssertTrue(poundsSet.waitForExistence(timeout: 5))
        XCTAssertTrue(
            poundsSet.label.contains("lbs"),
            "Detail view set load should display in lbs, got: \(poundsSet.label)"
        )
        attachScreenshot("log-detail-partial-lbs")
    }

    // MARK: - Zero-Set Saved Workout Empty Detail

    func testZeroSetWorkoutShowsAccessibleEmptyDetail() throws {
        launchApp(weightUnit: "lbs", demoSeed: false)

        navigateToTargets()
        let targetsBefore = targetsWorkoutsDoneCount()
        let hadTodayCompletedBefore = app.staticTexts["Today · Completed"].exists
        navigateToWorkout()

        startLegsWorkout()
        finishActiveSessionAndDismissSummary()

        // Zero-set strength session must not increment weekly targets or mark today complete.
        navigateToTargets()
        XCTAssertEqual(
            targetsWorkoutsDoneCount(),
            targetsBefore,
            "Zero-set strength session must not increment weekly Targets workout count"
        )
        if !hadTodayCompletedBefore {
            let todayCompleted = app.staticTexts["Today · Completed"]
            XCTAssertFalse(
                todayCompleted.exists,
                "Zero-set strength session must not mark today's plan day completed"
            )
        }

        navigateToLog()
        let firstWorkoutRow = workoutRows().firstMatch
        XCTAssertTrue(firstWorkoutRow.waitForExistence(timeout: 5))
        XCTAssertTrue(
            firstWorkoutRow.label.contains("No sets logged"),
            "Zero-set workout row should state 'No sets logged', got: \(firstWorkoutRow.label)"
        )

        scrollUntilHittable(firstWorkoutRow)
        firstWorkoutRow.tap()

        let emptySets = app.staticTexts["No completed sets recorded"]
        XCTAssertTrue(
            emptySets.waitForExistence(timeout: 5),
            "Zero-set workout detail should show an accessible empty state"
        )
        attachScreenshot("log-detail-zero-sets")
        XCTAssertFalse(
            app.staticTexts["workout-detail-set-0-0"].exists,
            "Zero-set workout detail must not fabricate logged sets"
        )
    }

    // MARK: - Helper Methods

    private func launchApp(weightUnit: String = "lbs", demoSeed: Bool = true) {
        app = XCUIApplication()
        var args = [
            "UI_TESTING",
            "DEMO_MODE",
            "-betterfit.settings.weightUnit",
            weightUnit
        ]
        if !demoSeed {
            args.append(contentsOf: ["-betterfit.workoutHome.demoMode", "NO"])
        }
        app.launchArguments = args
        app.launch()
    }

    /// Kept in the result bundle so CI runs carry visual proof of each state.
    private func attachScreenshot(_ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func workoutRows() -> XCUIElementQuery {
        app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'log-workout-row-'"))
    }

    private func navigateToLog() {
        let tabBar = app.tabBars.firstMatch
        XCTAssertTrue(tabBar.waitForExistence(timeout: 5))

        let tabs = tabBar.buttons.allElementsBoundByIndex
        XCTAssertGreaterThan(tabs.count, 3, "Expected at least 4 tabs")
        tabs[3].tap()

        XCTAssertTrue(app.staticTexts["Log"].waitForExistence(timeout: 5))
    }

    private func navigateToTargets() {
        let tabBar = app.tabBars.firstMatch
        XCTAssertTrue(tabBar.waitForExistence(timeout: 5))

        let tabs = tabBar.buttons.allElementsBoundByIndex
        XCTAssertGreaterThan(tabs.count, 2, "Expected at least 3 tabs")
        tabs[2].tap()

        XCTAssertTrue(app.staticTexts["Targets"].waitForExistence(timeout: 5))
    }

    private func navigateToWorkout() {
        let tabBar = app.tabBars.firstMatch
        XCTAssertTrue(tabBar.waitForExistence(timeout: 5))

        let tabs = tabBar.buttons.allElementsBoundByIndex
        XCTAssertGreaterThan(tabs.count, 0, "Expected Workout tab")
        tabs[0].tap()

        XCTAssertTrue(app.staticTexts["Plan"].waitForExistence(timeout: 5))
    }

    private func targetsWorkoutsDoneCount() -> Int {
        let readout = app.staticTexts["targets-workouts-done"]
        XCTAssertTrue(readout.waitForExistence(timeout: 5), "Targets workouts-done readout should exist")
        return Int(readout.label) ?? -1
    }

    private func startLegsWorkout() {
        let start = app.buttons.matching(NSPredicate(format: "label == %@", "Start Legs A")).firstMatch
        XCTAssertTrue(app.staticTexts["Plan"].waitForExistence(timeout: 10))
        for _ in 0..<4 where !start.isHittable { app.swipeUp() }
        XCTAssertTrue(start.isHittable, "Start Legs A button should be reachable")
        start.tap()
    }

    private func finishActiveSessionAndDismissSummary() {
        let finishButton = app.buttons["Finish workout"]
        app.scrollInWorkout(to: finishButton)
        finishButton.tap()

        let saveButton = app.buttons["Finish & save"]
        XCTAssertTrue(saveButton.waitForExistence(timeout: 3), "Finish confirmation should appear")
        saveButton.tap()

        let doneButton = app.buttons["Done"]
        XCTAssertTrue(doneButton.waitForExistence(timeout: 5), "Summary should appear after finishing")
        doneButton.tap()
    }

    private func scrollUntilHittable(_ element: XCUIElement, maxSwipes: Int = 8) {
        for _ in 0..<maxSwipes {
            if element.isHittable { return }
            app.swipeUp()
            sleep(1)
        }
    }

    private func scrollUntilExists(_ element: XCUIElement, maxSwipes: Int = 8) {
        for _ in 0..<maxSwipes {
            if element.exists { return }
            app.swipeUp()
            sleep(1)
        }
    }
}
