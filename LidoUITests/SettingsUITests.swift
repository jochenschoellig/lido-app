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
}
