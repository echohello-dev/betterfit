import XCTest

final class GymSettingsUITests: XCTestCase {
    func testActiveGymAndEquipmentPersistAfterRelaunch() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["UI_TESTING", "DEMO_MODE"]
        app.launch()

        let gymButton = app.buttons["plan-gym"]
        XCTAssertTrue(gymButton.waitForExistence(timeout: 10))
        let previousGym = gymButton.label
        gymButton.tap()

        let name = "Test gym \(UUID().uuidString.prefix(6))"
        let addLocation = app.buttons["gym-add-location"]
        XCTAssertTrue(addLocation.waitForExistence(timeout: 5))
        addLocation.tap()
        let nameField = app.alerts.textFields["Location name"]
        XCTAssertTrue(nameField.waitForExistence(timeout: 5))
        nameField.tap()
        nameField.typeText(name)
        app.alerts.buttons["Save"].tap()

        let bodyweightOnly = app.buttons["Bodyweight only"]
        XCTAssertTrue(bodyweightOnly.waitForExistence(timeout: 5))
        bodyweightOnly.tap()
        XCTAssertEqual(app.buttons["gym-equipment-barbell"].value as? String, "Not available")
        app.buttons["gym-settings-done"].tap()
        XCTAssertEqual(gymButton.label, name)

        app.terminate()
        app.launch()
        XCTAssertTrue(gymButton.waitForExistence(timeout: 10))
        XCTAssertEqual(gymButton.label, name)
        gymButton.tap()
        let barbell = app.buttons["gym-equipment-barbell"]
        XCTAssertTrue(barbell.waitForExistence(timeout: 5))
        XCTAssertEqual(barbell.value as? String, "Not available")

        let location = app.buttons.matching(identifier: "gym-location-row")
            .matching(NSPredicate(format: "label == %@", name)).firstMatch
        for _ in 0..<4 where !location.isHittable { app.swipeDown() }
        XCTAssertTrue(location.isHittable)
        location.swipeLeft()
        let remove = app.buttons["Remove"]
        XCTAssertTrue(remove.waitForExistence(timeout: 5))
        remove.tap()
        let previousLocation = app.buttons.matching(identifier: "gym-location-row")
            .matching(NSPredicate(format: "label == %@", previousGym)).firstMatch
        XCTAssertTrue(previousLocation.waitForExistence(timeout: 5))
        previousLocation.tap()
        app.buttons["gym-settings-done"].tap()
        XCTAssertEqual(gymButton.label, previousGym)
    }
}
