import XCTest

/// UI tests for core workout planning journeys:
/// today's plan on the Workout tab, the exercise set editor (adjust sets),
/// and the plan insights that moved to the Body and Targets tabs.
final class AdjustSetsUITests: XCTestCase {
    var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        app = XCUIApplication()

        // Enable demo mode for consistent test data
        app.launchArguments = ["UI_TESTING", "DEMO_MODE"]
        app.launch()
    }

    override func tearDownWithError() throws {
        app?.terminate()
        app = nil
    }

    // MARK: - Plan Navigation

    func testLaunchAndNavigateToPlan() throws {
        // Verify app launches with tab bar
        XCTAssertTrue(app.tabBars.firstMatch.waitForExistence(timeout: 5))

        // The plan lives on the Workout tab
        app.tabBars.buttons["Workout"].tap()

        // Verify today's plan loaded
        XCTAssertTrue(
            app.staticTexts.matching(
                NSPredicate(format: "label CONTAINS[c] 'The work'")
            ).firstMatch.waitForExistence(timeout: 3),
            "Workout tab should show today's plan")

        let addExercise = app.buttons["Add exercise"]
        for _ in 0..<4 where !addExercise.isHittable { app.swipeUp() }
        XCTAssertTrue(addExercise.isHittable, "Work list should offer adding exercises")
    }

    func testPlanShowsPlannedExercises() throws {
        navigateToPlan()

        let first = app.buttons["plan-exercise-0"]
        XCTAssertTrue(first.waitForExistence(timeout: 5))
        XCTAssertTrue((first.value as? String)?.contains("sets") == true)
    }

    func testPlanAddsCatalogueExerciseFoundByAlias() {
        navigateToPlan()

        let addExercise = app.buttons["Add exercise"]
        for _ in 0..<4 where !addExercise.isHittable { app.swipeUp() }
        XCTAssertTrue(addExercise.isHittable)
        addExercise.tap()

        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap()
        search.typeText("cable row")

        let match = app.buttons["exercise-picker-Seated Cable Row"]
        XCTAssertTrue(match.waitForExistence(timeout: 5))
        match.tap()
        XCTAssertTrue(app.staticTexts["Back • Lats • Biceps"].waitForExistence(timeout: 5))
        app.buttons["exercise-picker-confirm"].tap()

        let added = app.buttons.matching(NSPredicate(format: "label == 'Seated Cable Row'")).firstMatch
        for _ in 0..<4 where !added.isHittable { app.swipeUp() }
        XCTAssertTrue(added.isHittable)
        XCTAssertTrue((added.value as? String)?.contains("4 sets") == true)
    }

    // MARK: - Exercise Detail (adjust sets)

    func testSelectExerciseOpensDetails() throws {
        navigateToPlan()

        // The first planned exercise is marked as the focus row; tapping it
        // opens the exercise detail (set editor) sheet.
        openExerciseDetailSheet()
    }

    func testExerciseDetailShowsSetControls() throws {
        navigateToPlan()
        let initialCount = try firstPlannedSetCount()

        openExerciseDetailSheet()

        // Set editor: sets section with editable kg/reps columns and save controls
        XCTAssertTrue(
            app.staticTexts["Sets"].waitForExistence(timeout: 5),
            "Detail sheet should list the sets section")
        XCTAssertTrue(app.staticTexts["Tap a value to edit"].exists, "Set editor should be editable")
        XCTAssertTrue(app.staticTexts["KG"].exists || app.staticTexts["LBS"].exists)
        XCTAssertTrue(app.staticTexts["REPS"].exists, "Set editor should show the reps column")
        XCTAssertTrue(app.buttons["Save"].exists, "Detail sheet should offer Save")
        XCTAssertTrue(app.buttons["Cancel"].exists, "Detail sheet should offer Cancel")
        XCTAssertGreaterThan(app.buttons["Save"].frame.midY, app.frame.midY)
        XCTAssertGreaterThan(app.buttons["Cancel"].frame.midY, app.frame.midY)
        XCTAssertFalse(app.buttons["Add set"].exists)
        XCTAssertFalse(app.buttons["Swap exercise"].exists)

        openExerciseOptions()
        let addSet = app.buttons["Add set"]
        XCTAssertTrue(addSet.waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Remove set"].exists)
        XCTAssertTrue(app.buttons["Swap exercise"].exists)
        XCTAssertTrue(app.buttons["Superset"].exists)
        XCTAssertTrue(app.buttons["Remove exercise"].exists)
        addSet.tap()
        app.buttons["Save"].tap()

        XCTAssertEqual(try firstPlannedSetCount(), initialCount + 1)
    }

    func testPlanSetSwipeRemovesOnlyTheSelectedSet() throws {
        navigateToPlan()
        let initialCount = try firstPlannedSetCount()
        openExerciseDetailSheet()

        let row = app.descendants(matching: .any)["planned-set-0"].firstMatch
        for _ in 0..<4 where !row.isHittable { app.swipeUp() }
        XCTAssertTrue(row.isHittable)
        row.swipeLeft()
        let remove = app.buttons["planned-remove-set-0"]
        XCTAssertTrue(remove.waitForExistence(timeout: 4))
        remove.tap()
        app.buttons["Save"].tap()

        XCTAssertEqual(try firstPlannedSetCount(), initialCount - 1)
    }

    func testCancellingExerciseEditorDiscardsAddedSet() throws {
        navigateToPlan()
        let initialCount = try firstPlannedSetCount()
        openExerciseDetailSheet()

        openExerciseOptions()
        let addSet = app.buttons["Add set"]
        XCTAssertTrue(addSet.waitForExistence(timeout: 5))
        addSet.tap()
        let addedReps = app.textFields["planned-set-reps-\(initialCount)"]
        for _ in 0..<4 where !addedReps.isHittable { app.swipeUp() }
        XCTAssertTrue(addedReps.isHittable, "The added draft set should be present before cancelling")
        app.buttons["Cancel"].tap()

        XCTAssertEqual(try firstPlannedSetCount(), initialCount)
    }

    func testEditedSetsCarryIntoSessionWithoutChangingLaterSets() throws {
        navigateToPlan()
        openExerciseDetailSheet()

        let plannedReps = app.textFields["planned-set-reps-1"]
        for _ in 0..<4 where !plannedReps.isHittable { app.swipeUp() }
        XCTAssertTrue(plannedReps.isHittable)
        let originalReps = plannedReps.value as? String ?? ""
        plannedReps.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)).tap()
        plannedReps.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: originalReps.count) + "13")
        XCTAssertEqual(plannedReps.value as? String, "13")
        app.buttons["Save"].tap()

        let start = app.buttons["Start workout"]
        XCTAssertTrue(start.waitForExistence(timeout: 5))
        start.tap()

        let liveReps = app.textFields["session-set-reps-1"]
        XCTAssertTrue(liveReps.waitForExistence(timeout: 5))
        XCTAssertEqual(liveReps.value as? String, "13")
        app.buttons["Complete set 1"].tap()
        XCTAssertEqual(liveReps.value as? String, "13")
    }

    func testPlanCanReorderExercisesFromContextMenu() throws {
        navigateToPlan()
        let first = app.buttons["plan-exercise-0"]
        let second = app.buttons["plan-exercise-1"]
        let firstName = first.label
        let secondName = second.label

        first.press(forDuration: 0.8)
        app.buttons["Move down"].tap()
        XCTAssertEqual(first.label, secondName)
        XCTAssertEqual(second.label, firstName)
    }

    func testPlanExerciseSwipesEditAndRemove() throws {
        navigateToPlan()
        let first = app.buttons["plan-exercise-0"]
        let secondName = app.buttons["plan-exercise-1"].label

        let leadingEdge = first.coordinate(withNormalizedOffset: CGVector(dx: 0.05, dy: 0.5))
        let trailingEdge = first.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.5))
        leadingEdge.press(forDuration: 0.05, thenDragTo: trailingEdge, withVelocity: .fast, thenHoldForDuration: 0)
        XCTAssertTrue(exerciseDetailTitle.waitForExistence(timeout: 5))
        app.buttons["Cancel"].tap()

        first.swipeLeft()
        let remove = app.buttons["Remove exercise"]
        XCTAssertTrue(remove.waitForExistence(timeout: 5))
        remove.tap()
        XCTAssertEqual(first.label, secondName)
    }

    func testLiveSwapKeepsPreviouslyLoggedSets() throws {
        navigateToPlan()
        app.buttons["Start workout"].tap()
        let logButton = app.buttons["session-primary-action"]
        XCTAssertTrue(logButton.waitForExistence(timeout: 5))
        logButton.tap()
        let logFirstSet = app.buttons["Complete set 1"]
        XCTAssertFalse(logFirstSet.exists)

        app.buttons["Exercises"].tap()
        let secondExercise = app.buttons["session-exercise-1"]
        for _ in 0..<4 where !secondExercise.isHittable { app.swipeUp() }
        XCTAssertTrue(secondExercise.isHittable)
        secondExercise.swipeLeft()
        app.buttons["Swap exercise"].tap()

        let replacement = app.buttons["exercise-picker-Incline Dumbbell Press"]
        XCTAssertTrue(replacement.waitForExistence(timeout: 5))
        replacement.tap()
        app.buttons["exercise-picker-confirm"].tap()
        XCTAssertTrue(secondExercise.waitForExistence(timeout: 5))
        XCTAssertEqual(secondExercise.label, "Incline Dumbbell Press")

        let firstExercise = app.buttons["session-exercise-0"]
        for _ in 0..<4 where !firstExercise.isHittable { app.swipeDown() }
        XCTAssertTrue(firstExercise.isHittable)
        firstExercise.swipeLeft()
        XCTAssertFalse(app.buttons["Remove exercise"].exists)
        XCTAssertTrue((firstExercise.value as? String)?.hasPrefix("1 of") == true)
    }

    func testRemovingEarlierSetKeepsLaterSetLogged() throws {
        navigateToPlan()
        let initialCount = try firstPlannedSetCount()
        app.buttons["Start workout"].tap()
        let second = app.buttons["Complete set 2"]
        scrollAboveLogButton(second)
        second.tap()
        XCTAssertTrue(app.staticTexts["1 of \(initialCount) logged"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.textFields["session-set-reps-1"].isEnabled)

        let first = app.descendants(matching: .any)["session-set-0"].firstMatch
        scrollAboveLogButton(first)
        first.swipeLeft()
        let remove = app.buttons["session-remove-set-0"]
        XCTAssertTrue(remove.waitForExistence(timeout: 5))
        remove.tap()
        XCTAssertTrue(app.staticTexts["1 of \(initialCount - 1) logged"].waitForExistence(timeout: 5))
        let reps = app.textFields["session-set-reps-0"]
        XCTAssertTrue(reps.waitForExistence(timeout: 5))
        XCTAssertFalse(reps.isEnabled)
    }

    // MARK: - Recovery Insights

    func testRecoveryInsightsVisible() throws {
        // Recovery insights moved off the plan screen onto the Body tab.
        app.tabBars.buttons["Body"].tap()

        XCTAssertTrue(
            app.staticTexts.matching(
                NSPredicate(format: "label CONTAINS[c] 'By muscle group'")
            ).firstMatch.waitForExistence(timeout: 3),
            "Per-muscle recovery insights should be visible on the Body tab")

        // Every tracked region gets a recovery row
        XCTAssertTrue(
            app.staticTexts["Chest"].exists,
            "Recovery rows should list muscle groups")
    }

    // MARK: - Weekly Stats

    func testWeeklyStatsVisible() throws {
        // Weekly progress moved off the plan screen onto the Targets tab.
        app.tabBars.buttons["Targets"].tap()

        XCTAssertTrue(
            app.staticTexts.matching(
                NSPredicate(format: "label CONTAINS[c] 'This week'")
            ).firstMatch.waitForExistence(timeout: 3),
            "This week's progress should be visible on the Targets tab")

        XCTAssertTrue(
            app.staticTexts.matching(
                NSPredicate(format: "label ENDSWITH '% of the week'")
            ).firstMatch.exists,
            "Weekly target rows should show their weekly progress")
    }
}

// MARK: - Plan navigation helpers

private extension AdjustSetsUITests {
    var exerciseDetailTitle: XCUIElement {
        app.descendants(matching: .any)["planned-exercise-title"].firstMatch
    }

    func navigateToPlan() {
        XCTAssertTrue(app.tabBars.firstMatch.waitForExistence(timeout: 5))

        // The plan lives on the Workout tab
        app.tabBars.buttons["Workout"].tap()

        XCTAssertTrue(
            app.staticTexts.matching(
                NSPredicate(format: "label CONTAINS[c] 'The work'")
            ).firstMatch.waitForExistence(timeout: 3),
            "Workout tab should load today's plan")
    }

    func firstPlannedSetCount() throws -> Int {
        let first = app.buttons["plan-exercise-0"]
        XCTAssertTrue(first.waitForExistence(timeout: 5))
        let summary = try XCTUnwrap(first.value as? String)
        return try XCTUnwrap(summary.split(separator: " ").first.flatMap { Int($0) })
    }

    func openExerciseDetailSheet() {
        let focusRow = app.buttons["plan-exercise-0"]
        XCTAssertTrue(
            focusRow.waitForExistence(timeout: 5),
            "First planned exercise should be marked as the focus exercise")
        focusRow.tap()

        XCTAssertTrue(
            exerciseDetailTitle.waitForExistence(timeout: 5),
            "Tapping an exercise row should open its detail sheet")
    }

    func openExerciseOptions() {
        let options = app.buttons["planned-exercise-options"]
        XCTAssertTrue(options.waitForExistence(timeout: 5))
        // The fixed footer menu is already visible outside the list's scroll area.
        options.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
    }

    func scrollAboveLogButton(_ element: XCUIElement) {
        let logButton = app.buttons["session-primary-action"]
        XCTAssertTrue(logButton.waitForExistence(timeout: 5))
        for _ in 0..<4 {
            if element.isHittable && element.frame.midY < logButton.frame.minY { return }
            app.swipeUp()
        }
        XCTAssertTrue(element.isHittable)
        XCTAssertLessThan(element.frame.midY, logButton.frame.minY)
    }
}
