import XCTest

/// The settings link to the support page, the privacy policy and the source code (Apple wants the privacy policy
/// reachable inside the app).
final class SettingsUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    func testSettingsLinkToSupportPrivacyAndSourceCode() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-demoScenario", "summer"] + XCUIApplication.german
        app.launch()
        app.buttons["Einstellungen"].tap()
        XCTAssertTrue(app.staticTexts["Version"].waitForExistence(timeout: 5) || app.navigationBars.firstMatch.exists)
        // The links are at the end of the settings.
        app.swipeUp()
        sleep(1)
        // `TEST_RUNNER_SCREENSHOT_DIR=<dir>` saves a screenshot of the settings for review.
        if let directory = ProcessInfo.processInfo.environment["SCREENSHOT_DIR"] {
            try XCUIScreen.main.screenshot().pngRepresentation
                .write(to: URL(fileURLWithPath: directory).appendingPathComponent("settings-links.png"))
        }
        for title in ["Support", "Datenschutzerklärung", "Quellcode auf GitHub"] {
            let link = app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", title)).firstMatch
            XCTAssertTrue(link.waitForExistence(timeout: 5), "\(title) missing: \(app.debugDescription)")
        }
    }

    func testCoverTravelTimeCanBeSetInSeconds() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-demoScenario", "summer"] + XCUIApplication.german
        app.launch()
        app.buttons["Einstellungen"].tap()
        let field = app.textFields["coverTravel"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        if let directory = ProcessInfo.processInfo.environment["SCREENSHOT_DIR"] {
            try XCUIScreen.main.screenshot().pngRepresentation
                .write(to: URL(fileURLWithPath: directory).appendingPathComponent("settings-cover-travel.png"))
        }
        // A previous run may have left another value; start from the default.
        set(field, to: "150", in: app)
        XCTAssertEqual(field.value as? String, "150")

        set(field, to: "90", in: app)
        XCTAssertEqual(field.value as? String, "90")
        // Too short is raised to the minimum of 10 s.
        set(field, to: "3", in: app)
        XCTAssertEqual(field.value as? String, "10")

        // Back to the default, so later runs start from 150 s again.
        set(field, to: "150", in: app)
        XCTAssertEqual(field.value as? String, "150")
    }

    private func set(_ field: XCUIElement, to value: String, in app: XCUIApplication) {
        // Select the whole number with a double tap and type over it.
        field.tap()
        field.doubleTap()
        field.typeText(value)
        // End typing with "Fertig" above the number pad.
        app.buttons["keyboardDone"].tap()
        sleep(1)
    }
}
