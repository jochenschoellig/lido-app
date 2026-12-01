import XCTest

/// First launch without a controller address: welcome screen, setup page, demo.
final class WelcomeUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    private func launchWithoutController() -> XCUIApplication {
        let app = XCUIApplication()
        // An empty address in the argument domain hides a stored one: the app starts like on first launch.
        app.launchArguments = ["-controllerHost", ""] + XCUIApplication.german
        app.launch()
        return app
    }

    func testDemoLeavesTheWelcomeScreen() {
        let app = launchWithoutController()
        XCTAssertTrue(app.staticTexts["Willkommen bei Lido"].waitForExistence(timeout: 5))
        app.buttons["Demo ansehen"].tap()
        XCTAssertTrue(app.staticTexts["Temperatur"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["Willkommen bei Lido"].exists)
    }

    func testLeavingTheDemoWithoutAnAddressShowsTheWelcomeScreen() {
        let app = launchWithoutController()
        app.buttons["Demo ansehen"].tap()
        XCTAssertTrue(app.staticTexts["Temperatur"].waitForExistence(timeout: 5))
        app.buttons["Einstellungen"].tap()
        let demoSwitch = app.switches["Demodaten anzeigen"]
        XCTAssertTrue(demoSwitch.waitForExistence(timeout: 5))
        // The switch itself, not its label, toggles it.
        demoSwitch.switches.firstMatch.exists ? demoSwitch.switches.firstMatch.tap() : demoSwitch.tap()
        // The settings stay open and nothing changes until they are closed.
        sleep(1)
        XCTAssertTrue(app.switches["Demodaten anzeigen"].exists)
        XCTAssertFalse(app.staticTexts["Willkommen bei Lido"].exists)
        app.buttons["Fertig"].tap()
        XCTAssertTrue(app.staticTexts["Willkommen bei Lido"].waitForExistence(timeout: 10))
    }

    func testSetupSearchesAndChecksAManualAddress() {
        let app = launchWithoutController()
        app.buttons["Steuerung einrichten"].tap()
        let field = app.textFields["manualHost"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        // Nothing listens on this port of the simulator: the check must fail and say so.
        field.typeText("127.0.0.1\n")
        let error = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS %@", "antwortet keine Ospa-Steuerung")).firstMatch
        XCTAssertTrue(error.waitForExistence(timeout: 10), app.debugDescription)
        // The address was not taken: still on the setup page, not on the dashboard.
        XCTAssertTrue(field.exists)
    }
}
