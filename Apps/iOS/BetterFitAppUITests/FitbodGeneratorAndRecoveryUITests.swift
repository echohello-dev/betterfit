import XCTest

/// UI tests for the Recovery body map and manual muscle override.
final class FitbodGeneratorAndRecoveryUITests: XCTestCase {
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

    // MARK: - Recovery Map

    func testRecoveryShowsBodyMapAndMuscleRows() throws {
        navigateToBody()

        let bodyMap = app.descendants(matching: .any)["recovery-body-map"]
        XCTAssertTrue(bodyMap.waitForExistence(timeout: 5), "Front/back body map should be visible")

        XCTAssertTrue(app.buttons["recovery-row-chest"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.buttons["recovery-row-legs"].exists)
    }

    func testManualMuscleOverrideSheetSavesNewReadiness() throws {
        navigateToBody()

        let chestRow = app.buttons["recovery-row-chest"]
        XCTAssertTrue(chestRow.waitForExistence(timeout: 5))
        chestRow.tap()

        let slider = app.sliders["recovery-override-slider"]
        XCTAssertTrue(slider.waitForExistence(timeout: 3), "Recovery override slider should appear")
        slider.adjust(toNormalizedSliderPosition: 0.2)

        let save = app.buttons["recovery-override-save"]
        XCTAssertTrue(save.exists)
        save.tap()

        // Sheet dismisses and the chest row is back with the map still visible.
        XCTAssertFalse(slider.waitForExistence(timeout: 2))
        XCTAssertTrue(app.descendants(matching: .any)["recovery-body-map"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.buttons["recovery-row-chest"].exists)
    }

    // MARK: - Helpers

    private func navigateToBody() {
        let tabBar = app.tabBars.firstMatch
        XCTAssertTrue(tabBar.waitForExistence(timeout: 5))
        let tabs = tabBar.buttons.allElementsBoundByIndex
        XCTAssertGreaterThan(tabs.count, 1, "Expected at least 2 tabs")
        tabs[1].tap()
        XCTAssertTrue(app.staticTexts["Body"].waitForExistence(timeout: 3))
    }
}
