import XCTest

final class SignInAndAccountUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchEnvironment = ["SUPABASE_URL": "", "SUPABASE_ANON_KEY": ""]
    }

    // MARK: - Settings

    func testGuestSettingsShowSignInMethodAndNoAccountActions() {
        launch()
        openSettings()

        XCTAssertTrue(element("settings-apple-health").waitForExistence(timeout: 5))
        let method = element("settings-account-method")
        scroll(to: method)
        XCTAssertTrue(method.label.contains("Guest"), method.label)
        XCTAssertFalse(app.buttons["settings-delete-account"].exists)
        XCTAssertFalse(app.buttons["settings-sign-out"].exists)
    }

    func testDeletingAccountNeedsTwoConfirmations() {
        launch("UI_TESTING_ACCOUNT")
        openSettings()

        let delete = app.buttons["settings-delete-account"]
        scroll(to: delete)
        XCTAssertTrue(element("settings-account-method").label.contains("ui-test@example.com"))
        XCTAssertTrue(app.buttons["settings-sign-out"].exists)

        delete.tap()
        let first = app.alerts["Delete your account?"]
        XCTAssertTrue(first.waitForExistence(timeout: 5))
        first.buttons["Continue"].tap()

        let second = app.alerts["This can't be undone"]
        XCTAssertTrue(second.waitForExistence(timeout: 5))
        second.buttons["Cancel"].tap()
        XCTAssertTrue(delete.waitForExistence(timeout: 5), "Cancelling stays in Settings")

        delete.tap()
        app.alerts["Delete your account?"].buttons["Continue"].tap()
        app.alerts["This can't be undone"].buttons["Delete Permanently"].tap()
        XCTAssertTrue(app.buttons["settings-done"].waitForNonExistence(timeout: 5))
    }

    // MARK: - Sign In

    func testSignInViewWithoutBackendExplainsAndValidates() {
        launch("UI_TESTING_SIGNIN")
        openProfile()
        let prompt = app.buttons["Sign in to sync"]
        scroll(to: prompt)
        prompt.tap()

        XCTAssertTrue(element("signin-config-banner").waitForExistence(timeout: 5))
        XCTAssertFalse(element("signin-apple-button").isEnabled)
        XCTAssertFalse(app.buttons["signin-google-button"].isEnabled)
        XCTAssertTrue(app.buttons["signin-guest-button"].isEnabled)
        app.buttons["signin-email-button"].tap()

        let email = app.textFields["signin-email-field"]
        XCTAssertTrue(email.waitForExistence(timeout: 5))
        email.tap()
        email.typeText("not-an-email")
        app.buttons["signin-forgot-password"].tap()
        let error = element("signin-error-message")
        XCTAssertTrue(error.waitForExistence(timeout: 5))
        XCTAssertEqual(error.label, "Please enter a valid email")

        app.buttons["signin-toggle-mode"].tap()
        XCTAssertFalse(app.buttons["signin-forgot-password"].exists)
        email.tap()
        email.typeText("@example.com")
        let password = app.secureTextFields["signin-password-field"]
        password.tap()
        password.typeText("123456")
        app.buttons["signin-submit-button"].tap()
        XCTAssertTrue(error.waitForExistence(timeout: 5))
        XCTAssertTrue(error.label.contains("cloud configuration"), error.label)
    }

    // MARK: - Helpers

    private func launch(_ extra: String...) {
        app.launchArguments = ["UI_TESTING", "DEMO_MODE"] + extra
        app.launch()
    }

    private func element(_ identifier: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: identifier).firstMatch
    }

    private func openProfile() {
        let profile = app.buttons["Profile"]
        XCTAssertTrue(profile.waitForExistence(timeout: 10))
        profile.tap()
        XCTAssertTrue(app.buttons["Close"].waitForExistence(timeout: 5))
    }

    private func openSettings() {
        openProfile()
        app.buttons["Settings"].tap()
        XCTAssertTrue(app.buttons["settings-done"].waitForExistence(timeout: 5))
    }

    private func scroll(to target: XCUIElement) {
        for _ in 0..<5 where !(target.exists && target.isHittable) {
            app.swipeUp()
        }
        XCTAssertTrue(target.waitForExistence(timeout: 3))
    }
}
