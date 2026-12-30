import XCTest

/// One journey across onboarding, workout preview, set logging, Log detail and relaunch,
/// with screenshots kept in the result bundle as evidence.
final class ReleaseJourneyUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        app = XCUIApplication()
        // UI test builds are Debug, so demo seeding has to be turned off explicitly.
        app.launchArguments = [
            "UI_TESTING",
            "-betterfit.workoutHome.demoMode", "NO",
        ]
        app.launchEnvironment = [
            "SUPABASE_URL": "",
            "SUPABASE_ANON_KEY": "",
            "BETTERFIT_UI_TEST_ONBOARDING_ID": UUID().uuidString,
        ]
    }

    override func tearDownWithError() throws {
        app.terminate()
    }

    func testFreshUserLogsAnEditedSetThatSurvivesRelaunch() {
        app.launch()
        completeOnboarding()

        // A fresh guest must not inherit history from a previous demo launch.
        openTab("Log")
        let earlierRows = workoutRowIDs()
        XCTAssertTrue(earlierRows.isEmpty)

        openTab("Workout")
        startFromPreview()
        logEditedFirstSet()
        let summary = finishWorkout()

        openTab("Log")
        let added = workoutRowIDs().subtracting(earlierRows)
        XCTAssertEqual(added.count, 1, "Finishing should save exactly one workout")
        guard let rowID = added.first else { return }
        verifyDetail(of: rowID, summary: summary, screenshot: "05-log-detail")

        app.terminate()
        app.launch()
        XCTAssertTrue(app.tabBars.firstMatch.waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["onboarding-get-started"].exists, "Onboarding should not repeat")
        openTab("Log")
        verifyDetail(of: rowID, summary: summary, screenshot: "06-log-detail-after-relaunch")
    }

    // MARK: - Steps

    private func completeOnboarding() {
        tap(app.buttons["onboarding-get-started"])
        tap(app.buttons["onboarding-goal-strength"])
        tap(app.buttons["onboarding-next-button"])

        tap(app.buttons["onboarding-experience-intermediate"])
        let duration = app.buttons["onboarding-duration-60"]
        scrollClearOfFooter(duration, in: app)
        duration.tap()
        XCTAssertTrue((duration.value as? String)?.hasPrefix("Selected") == true)
        let kilograms = app.buttons["onboarding-unit-kg"]
        scrollClearOfFooter(kilograms, in: app)
        kilograms.tap()
        XCTAssertEqual(kilograms.value as? String, "Selected")
        tap(app.buttons["onboarding-next-button"])

        tap(app.buttons["onboarding-preset-homeDumbbells"])
        tap(app.buttons["onboarding-next-button"])

        XCTAssertTrue(app.staticTexts["Your plan is ready"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["60 min · kg"].exists)
        attach("01-plan-review")
        tap(app.buttons["onboarding-finish-button"])
        XCTAssertTrue(app.tabBars.firstMatch.waitForExistence(timeout: 10))
    }

    private func startFromPreview() {
        let suggestion = app.staticTexts["home-suggested-row-0"]
        for _ in 0..<6 {
            if suggestion.exists && suggestion.isHittable { break }
            app.swipeUp()
        }
        tap(suggestion)
        let start = app.buttons["preview-start-workout"]
        XCTAssertTrue(start.waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["60'"].firstMatch.waitForExistence(timeout: 5))
        attach("02-workout-preview")
        start.tap()
    }

    private func logEditedFirstSet() {
        let load = app.textFields["session-set-load-0"]
        app.scrollInWorkout(to: load)
        XCTAssertTrue(app.staticTexts["kg"].firstMatch.waitForExistence(timeout: 5))
        replaceText(in: load, with: "22.5")
        tap(app.buttons["Done"].firstMatch)

        let reps = app.textFields["session-set-reps-0"]
        app.scrollInWorkout(to: reps)
        replaceText(in: reps, with: "13")
        tap(app.buttons["Done"].firstMatch)

        let complete = app.buttons["session-complete-set-0"]
        app.scrollInWorkout(to: complete, toward: .earlier)
        complete.tap()
        attach("03-logged-set")
    }

    private func finishWorkout() -> Metrics {
        let finish = app.buttons["Finish workout"]
        app.scrollInWorkout(to: finish)
        finish.tap()
        tap(app.buttons["Finish & save"])

        let done = app.buttons["Done"].firstMatch
        XCTAssertTrue(done.waitForExistence(timeout: 5), "Summary should appear after finishing")
        attach("04-summary")
        let summary = displayedMetrics(in: "summary")
        done.tap()
        return summary
    }

    private struct Metrics: Equatable {
        let duration: String
        let volume: String
    }

    private func displayedMetrics(in screen: String) -> Metrics {
        func value(_ name: String, label: String) -> String {
            let metric = app.descendants(matching: .any)["workout-\(screen)-\(name)"].firstMatch
            XCTAssertTrue(metric.waitForExistence(timeout: 5))
            XCTAssertEqual(metric.label.lowercased(), label)
            return metric.value as? String ?? ""
        }
        let metrics = Metrics(
            duration: value("duration", label: "duration"),
            volume: value("volume", label: "volume kg")
        )
        XCTAssertFalse(["", "—"].contains(metrics.duration))
        XCTAssertEqual(metrics.volume, "293")
        return metrics
    }

    private func verifyDetail(of rowID: String, summary: Metrics, screenshot: String) {
        tap(app.buttons[rowID])
        let set = app.descendants(matching: .any)["workout-detail-set-0-0"].firstMatch
        XCTAssertTrue(set.waitForExistence(timeout: 5))
        XCTAssertTrue(set.label.contains("22.5 kg × 13"), "Saved set was: \(set.label)")
        XCTAssertFalse(
            app.descendants(matching: .any)["workout-detail-set-0-1"].exists,
            "Unlogged planned sets must not be listed as lifted"
        )
        attach(screenshot)
        XCTAssertEqual(displayedMetrics(in: "detail"), summary)
    }

    // MARK: - Helpers

    private func tap(_ element: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(element.waitForExistence(timeout: 10), "\(element) missing", file: file, line: line)
        for _ in 0..<6 where !element.isHittable {
            app.swipeUp()
        }
        element.tap()
    }

    private func openTab(_ name: String) {
        tap(app.tabBars.firstMatch.buttons[name])
    }

    private func workoutRowIDs() -> Set<String> {
        // Rows load after the screen appears; an empty log simply times out here.
        let rows = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'log-workout-row-'"))
        _ = rows.firstMatch.waitForExistence(timeout: 3)
        return Set(rows.allElementsBoundByIndex.map(\.identifier))
    }

    private func replaceText(in field: XCUIElement, with text: String) {
        let previous = field.value as? String ?? ""
        field.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)).tap()
        field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: previous.count) + text)
    }

    private func attach(_ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
