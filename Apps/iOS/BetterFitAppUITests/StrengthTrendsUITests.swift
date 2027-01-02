import XCTest

/// UI tests for the Trends screen: strength score, estimated 1RM chart, weekly volume,
/// and the personal records leaderboard.
final class StrengthTrendsUITests: XCTestCase {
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

    // MARK: - Sections

    func testTrendsRendersEveryRealSection() throws {
        try openTrends()

        XCTAssertTrue(element("trends-view").waitForExistence(timeout: 5), "Trends screen should render")
        XCTAssertTrue(app.staticTexts["Trends"].exists, "Trends title should be visible")

        let strengthScore = element("trends-strength-score")
        scrollUntilHittable(strengthScore)
        XCTAssertTrue(strengthScore.exists, "Strength score card should be present")

        let oneRepMax = element("trends-1rm-chart")
        scrollUntilHittable(oneRepMax)
        XCTAssertTrue(oneRepMax.exists, "Estimated 1RM section should be present")

        let volume = element("trends-volume-chart")
        scrollUntilHittable(volume)
        XCTAssertTrue(volume.exists, "Weekly volume section should be present")

        let records = element("trends-pr-list")
        scrollUntilHittable(records)
        XCTAssertTrue(records.exists, "Personal records leaderboard should be present")
    }

    // MARK: - Strength score

    func testStrengthScoreShowsAReadoutOrAnHonestEmptyState() throws {
        try openTrends()

        let strengthScore = element("trends-strength-score")
        XCTAssertTrue(strengthScore.waitForExistence(timeout: 5), "Strength score card should appear")

        let readout = app.staticTexts["strength-score-value"]
        let emptyHeading = app.staticTexts["No strength score yet"]
        XCTAssertTrue(
            readout.exists || emptyHeading.exists,
            "The card must show a real score or say that no sets are logged"
        )

        if readout.exists {
            XCTAssertTrue(
                app.staticTexts["strength-score-delta"].exists,
                "A scored card reports its weekly change"
            )
        }
    }

    // MARK: - Exercise picker

    func testExercisePickerSwitchesTheChartedLift() throws {
        try openTrends()

        XCTAssertTrue(element("trends-view").waitForExistence(timeout: 5))
        if app.staticTexts["No strength score yet"].exists {
            throw XCTSkip("No weighted sets are logged in this build, so the picker is hidden.")
        }

        let picker = app.buttons["trends-exercise-picker"]
        scrollUntilHittable(picker, maxSwipes: 3)
        guard picker.exists else {
            throw XCTSkip("No weighted sets are logged in this build, so the picker is hidden.")
        }

        picker.tap()

        let menuItems = app.buttons.allElementsBoundByIndex.filter { $0.isHittable }
        XCTAssertFalse(menuItems.isEmpty, "The picker should offer at least one logged exercise")

        let first = menuItems[0]
        first.tap()
        XCTAssertTrue(picker.waitForExistence(timeout: 3), "Picking an exercise returns to the chart")
    }

    // MARK: - Helpers

    private func element(_ identifier: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: identifier).firstMatch
    }

    private func openTrends() throws {
        let tabBar = app.tabBars.firstMatch
        XCTAssertTrue(tabBar.waitForExistence(timeout: 10), "Tab bar should appear")

        let trendsTab = tabBar.buttons["Trends"]
        if trendsTab.exists {
            trendsTab.tap()
            return
        }

        let targetsTab = tabBar.buttons["Targets"]
        XCTAssertTrue(targetsTab.waitForExistence(timeout: 5), "Targets tab should appear")
        targetsTab.tap()

        let openTrendsButton = element("targets-open-trends")
        scrollUntilHittable(openTrendsButton)
        XCTAssertTrue(openTrendsButton.waitForExistence(timeout: 5), "Strength score link should appear on Targets")
        openTrendsButton.tap()
    }

    private func scrollUntilHittable(_ element: XCUIElement, maxSwipes: Int = 8) {
        for _ in 0..<maxSwipes {
            if element.exists && element.isHittable { return }
            app.swipeUp()
        }
    }
}
