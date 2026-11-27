import XCTest

/// Changing the target temperature (M3) with demo data, so nothing is sent to a real controller.
/// Run on the iPhone 18 Pro simulator.
final class TargetTemperatureUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = false
        app = XCUIApplication()
    }

    private func launch(_ scenario: String) {
        app.launchArguments = ["-demoScenario", scenario]
        app.launch()
    }

    private var valueText: XCUIElement { app.staticTexts["targetTemperature.value"] }

    private func element(_ id: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: id).firstMatch
    }

    private func waitUntil(_ timeout: TimeInterval, _ condition: () -> Bool) -> Bool {
        let end = Date().addingTimeInterval(timeout)
        while Date() < end {
            if condition() { return true }
            usleep(200_000)
        }
        return condition()
    }

    func testTappingTheTileOpensTheEditorAndPlusChangesTheTarget() {
        launch("summer")
        XCTAssertTrue(element("tile.temperature").waitForExistence(timeout: 5))
        element("tile.temperature").tap()
        XCTAssertTrue(valueText.waitForExistence(timeout: 3))
        XCTAssertEqual(valueText.label, "29,0 °C")

        app.buttons["Wärmer"].tap()
        app.buttons["Wärmer"].tap()
        XCTAssertEqual(valueText.label, "29,4 °C")

        // Sent after a short pause, then confirmed (demo mode applies it locally).
        XCTAssertTrue(element("targetTemperature.sending").waitForExistence(timeout: 3))
        XCTAssertTrue(element("targetTemperature.sending").waitForNonExistence(timeout: 5))

        app.buttons["Schließen"].firstMatch.tap()
        XCTAssertTrue(element("tile.temperature").waitForExistence(timeout: 3))
        XCTAssertTrue(element("tile.temperature").label.contains("Sollwert 29,4"), element("tile.temperature").label)
    }

    func testClosingRightAfterAChangeStillSendsIt() {
        launch("summer")
        XCTAssertTrue(element("tile.temperature").waitForExistence(timeout: 5))
        element("tile.temperature").tap()
        XCTAssertTrue(valueText.waitForExistence(timeout: 3))
        sleep(1)  // let the opening animation settle
        // Remember where the close button is: right after a change, XCUITest cannot re-resolve the element,
        // so it is tapped by position like a finger.
        let closeFrame = app.buttons["Schließen"].firstMatch.frame
        app.buttons["Kälter"].tap()
        app.coordinate(withNormalizedOffset: .zero)
            .withOffset(CGVector(dx: closeFrame.midX, dy: closeFrame.midY)).tap()

        XCTAssertTrue(waitUntil(5) {
            let tile = self.element("tile.temperature")
            return tile.exists && tile.label.contains("Sollwert 28,8")
        })
    }

    func testDraggingTheSliderChangesTheTarget() {
        launch("summer")
        XCTAssertTrue(element("tile.temperature").waitForExistence(timeout: 5))
        element("tile.temperature").tap()
        let slider = element("targetTemperature.slider")
        XCTAssertTrue(slider.waitForExistence(timeout: 3))
        let start = slider.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.7))
        let end = slider.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.4))
        start.press(forDuration: 0.1, thenDragTo: end)
        let value = Double(valueText.label.replacingOccurrences(of: " °C", with: "").replacingOccurrences(of: ",", with: ".")) ?? 0
        XCTAssertGreaterThan(value, 29.0, valueText.label)
    }

    func testTappingOutsideTheCardClosesIt() {
        launch("summer")
        XCTAssertTrue(element("tile.temperature").waitForExistence(timeout: 5))
        element("tile.temperature").tap()
        XCTAssertTrue(valueText.waitForExistence(timeout: 3))
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.92)).tap()
        XCTAssertTrue(valueText.waitForNonExistence(timeout: 3))
        XCTAssertTrue(element("tile.temperature").isHittable)
    }

    func testNothingBehindTheOpenCardCanBeTapped() {
        launch("summer")
        XCTAssertTrue(element("tile.temperature").waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Einstellungen"].firstMatch.isEnabled)
        element("tile.temperature").tap()
        XCTAssertTrue(valueText.waitForExistence(timeout: 3))
        XCTAssertFalse(app.buttons["Einstellungen"].firstMatch.isEnabled)

        app.buttons["Schließen"].firstMatch.tap()
        XCTAssertTrue(valueText.waitForNonExistence(timeout: 3))
        XCTAssertTrue(waitUntil(2) { self.app.buttons["Einstellungen"].firstMatch.isEnabled })
    }

    func testInWinterThePausedCardOpensTheEditor() {
        launch("winter")
        XCTAssertTrue(element("card.waterValuesPaused").waitForExistence(timeout: 5))
        element("card.waterValuesPaused").tap()
        XCTAssertTrue(valueText.waitForExistence(timeout: 3))
        XCTAssertEqual(valueText.label, "5,0 °C")
        XCTAssertTrue(app.staticTexts["Wasser: keine Messung"].exists)
    }
}
