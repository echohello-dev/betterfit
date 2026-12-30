import XCTest

/// UI tests for the workout preview screen opened from Workout Home
final class WorkoutPreviewUITests: XCTestCase {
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

    // MARK: - Preview Journey

    func testLegsAPreviewRendersWorkAndCloses() throws {
        let tabBar = app.tabBars.firstMatch
        XCTAssertTrue(tabBar.waitForExistence(timeout: 5))
        XCTAssertTrue(
            app.staticTexts.matching(
                NSPredicate(format: "label CONTAINS[c] 'The work'")
            ).firstMatch.waitForExistence(timeout: 3),
            "Workout home should be loaded")

        let legsRow = app.staticTexts["Legs A"]
        scrollUntilHittable(legsRow)
        XCTAssertTrue(legsRow.isHittable, "Legs A should be listed under Start something else")
        assertModelPreviewBeside(legsRow)
        legsRow.firstMatch.tap()

        let previewHeader = app.staticTexts.matching(
            NSPredicate(format: "label CONTAINS[c] 'Suggested workout'")
        ).firstMatch
        XCTAssertTrue(previewHeader.waitForExistence(timeout: 3), "Preview should show its suggested workout header")

        XCTAssertTrue(
            app.staticTexts.matching(
                NSPredicate(format: "label CONTAINS[c] 'The work'")
            ).firstMatch.exists,
            "Preview should list the work section")
        XCTAssertTrue(app.staticTexts["5 exercises"].exists, "Preview should show the exercise count")
        let backSquat = app.staticTexts["Back squat"]
        XCTAssertTrue(backSquat.exists, "Preview should list Legs A exercises")
        assertModelPreviewBeside(backSquat)

        let closeButton = app.buttons["Close"]
        XCTAssertTrue(closeButton.waitForExistence(timeout: 3), "Preview should offer a Close action")
        closeButton.tap()

        // The sheet dismisses with an animation, so wait for the header to leave the
        // hierarchy rather than reading its existence in the same tick as the tap.
        let dismissed = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "exists == false"),
            object: previewHeader
        )
        XCTAssertEqual(
            XCTWaiter.wait(for: [dismissed], timeout: 5),
            .completed,
            "Preview should dismiss")
        XCTAssertTrue(
            app.staticTexts["Legs A"].waitForExistence(timeout: 3),
            "Workout home should show the suggested row again")
    }

    func testStartingFromPreviewOpensThatWorkoutAndCanResume() throws {
        let legsRow = app.staticTexts["Legs A"]
        scrollUntilHittable(legsRow)
        XCTAssertTrue(legsRow.isHittable)
        legsRow.tap()

        let start = app.buttons["preview-start-workout"]
        XCTAssertTrue(start.waitForExistence(timeout: 5))
        start.tap()

        let back = app.buttons["Back to plan"]
        XCTAssertTrue(back.waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Back squat"].firstMatch.exists)
        back.tap()

        let resume = app.buttons["Resume workout"]
        XCTAssertTrue(resume.waitForExistence(timeout: 5))
        resume.tap()
        XCTAssertTrue(back.waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Back squat"].firstMatch.exists)
    }

    // MARK: - Helper Methods

    private func assertModelPreviewBeside(_ title: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        let titleFrame = title.frame
        let thumbnails = app.images.matching(identifier: "exercise-model-preview").allElementsBoundByIndex
        let isBesideTitle = thumbnails.contains { thumbnail in
            thumbnail.frame.maxX <= titleFrame.minX
                && (thumbnail.frame.minY...thumbnail.frame.maxY).contains(titleFrame.midY)
        }
        if !isBesideTitle {
            let attachment = XCTAttachment(screenshot: app.screenshot())
            attachment.name = "Model preview beside \(title.label)"
            attachment.lifetime = .deleteOnSuccess
            add(attachment)
        }
        XCTAssertTrue(
            isBesideTitle,
            "The exercise model preview should sit beside \(title.label)",
            file: file,
            line: line
        )
    }

    private func scrollUntilHittable(_ element: XCUIElement, maxSwipes: Int = 8) {
        for _ in 0..<maxSwipes {
            if element.isHittable { return }
            app.swipeUp()
            sleep(1)
        }
    }
}
