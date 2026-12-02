import XCTest

/// The underwater light (M4) with demo data, so nothing is sent to a real controller.
/// The demo installation has DMX scenes like the real one. Run on the iPhone 18 Pro simulator.
final class LightUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = false
        app = XCUIApplication()
    }

    private func launch(_ scenario: String) {
        app.launchArguments = ["-demoScenario", scenario] + XCUIApplication.german
        app.launch()
    }

    private func element(_ id: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: id).firstMatch
    }

    private var tile: XCUIElement { element("tile.light") }

    /// The cards have no close button (user request); tapping beside them closes them.
    private func tapBesideTheCard() {
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.95)).tap()
    }

    private func waitUntil(_ timeout: TimeInterval, _ condition: () -> Bool) -> Bool {
        let end = Date().addingTimeInterval(timeout)
        while Date() < end {
            if condition() { return true }
            usleep(200_000)
        }
        return condition()
    }

    private func openCard() {
        XCTAssertTrue(tile.waitForExistence(timeout: 5))
        tile.press(forDuration: 1)
        XCTAssertTrue(element("light.state").waitForExistence(timeout: 3))
    }

    func testTappingTheTileSwitchesTheLight() {
        launch("summer")
        XCTAssertTrue(tile.waitForExistence(timeout: 5))
        XCTAssertTrue(tile.label.contains("An"), tile.label)

        tile.tap()
        // The tile follows at once, and stays off once the (demo) controller has confirmed.
        XCTAssertTrue(waitUntil(1) { self.tile.label.contains("Aus") }, tile.label)
        sleep(2)
        XCTAssertTrue(tile.label.contains("Aus"), tile.label)
        XCTAssertFalse(element("light.state").exists, "a short tap must not open the card")

        tile.tap()
        XCTAssertTrue(waitUntil(3) { self.tile.label.contains("An") }, tile.label)
    }

    func testLongPressOpensTheColorsAndSelectsAScene() {
        launch("summer")
        openCard()
        XCTAssertEqual(element("light.scene.0").label, "Szene 1, Weiß")
        XCTAssertTrue(element("light.scene.0").isSelected)

        element("light.scene.2").tap()
        // "Wird übernommen …" shows only until the demo confirms after 1.5 s, and XCUITest's tap itself can take
        // about a second (it waits for the app to idle), so the test checks the result instead of the message.
        XCTAssertTrue(waitUntil(1) { self.element("light.scene.2").isSelected })
        XCTAssertFalse(element("light.scene.0").isSelected)
        XCTAssertTrue(element("light.sending").waitForNonExistence(timeout: 5))
        XCTAssertTrue(element("light.scene.2").isSelected)

        tapBesideTheCard()
        XCTAssertTrue(element("light.state").waitForNonExistence(timeout: 3))
        XCTAssertTrue(waitUntil(2) { self.tile.label.contains("An · Gelb") }, tile.label)

        tile.press(forDuration: 1)
        XCTAssertTrue(element("light.scene.5").waitForExistence(timeout: 3))
        XCTAssertEqual(element("light.scene.5").label, "Szene 6, Farbwechsel")
        element("light.scene.5").tap()
        XCTAssertTrue(waitUntil(1) { self.element("light.scene.5").isSelected })
        XCTAssertTrue(element("light.sending").waitForNonExistence(timeout: 5))
        sleep(1)
        tapBesideTheCard()
        XCTAssertTrue(waitUntil(3) { self.tile.label.contains("An · Farbwechsel") }, tile.label)
    }

    func testTheBigSwitchInTheCardTurnsTheLightOff() {
        launch("summer")
        openCard()
        XCTAssertEqual(element("light.state").label, "An")
        element("light.switch").tap()
        XCTAssertTrue(waitUntil(1) { self.element("light.state").label == "Aus" })
        XCTAssertTrue(element("light.sending").waitForNonExistence(timeout: 5))
        XCTAssertEqual(element("light.state").label, "Aus")
    }

    func testPickingASceneKeepsTheLightOff() {
        launch("winter")
        openCard()
        XCTAssertEqual(element("light.state").label, "Aus")
        element("light.scene.4").tap()
        XCTAssertTrue(waitUntil(1) { self.element("light.scene.4").isSelected })
        XCTAssertTrue(element("light.sending").waitForNonExistence(timeout: 5))
        XCTAssertTrue(element("light.scene.4").isSelected)
        XCTAssertEqual(element("light.state").label, "Aus")
    }

    /// Against the simulated controller of the API repository (`sh tools/simulator.sh`) instead of demo data, so
    /// the real write path runs. Only with `TEST_RUNNER_SIMULATOR=1 xcodebuild test …` while it is running.
    func testAgainstTheSimulator() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["SIMULATOR"] == "1", "simulator not running")
        app.launchArguments = ["-controllerHost", "127.0.0.1"] + XCUIApplication.german
        app.launch()
        XCTAssertTrue(tile.waitForExistence(timeout: 10))
        XCTAssertTrue(waitUntil(5) { self.tile.label.contains("Aus") }, tile.label)  // the captured snapshot

        tile.tap()
        XCTAssertTrue(waitUntil(3) { self.tile.label.contains("An · Weiß") }, tile.label)

        tile.press(forDuration: 1)
        XCTAssertTrue(element("light.state").waitForExistence(timeout: 3))
        element("light.scene.4").tap()
        XCTAssertTrue(waitUntil(3) { self.element("light.scene.4").isSelected })
        XCTAssertTrue(element("light.sending").waitForNonExistence(timeout: 5))
        XCTAssertTrue(element("light.scene.4").isSelected)
        XCTAssertFalse(app.staticTexts["Die Steuerung hat die Änderung nicht bestätigt."].exists)
    }

    func testLongPressOnASceneEditsAndSavesIt() {
        launch("summer")
        openCard()
        element("light.scene.2").press(forDuration: 1)
        XCTAssertTrue(element("lightScene.save").waitForExistence(timeout: 3))
        XCTAssertTrue(element("lightScene.hue").exists)
        XCTAssertFalse(element("light.state").isHittable, "the light page is pushed aside")

        app.buttons["Farbwechsel"].tap()
        XCTAssertTrue(element("lightScene.speed").waitForExistence(timeout: 2))
        XCTAssertFalse(element("lightScene.hue").exists)

        element("lightScene.save").tap()
        XCTAssertTrue(element("lightScene.save").waitForNonExistence(timeout: 3))
        XCTAssertTrue(waitUntil(5) { self.element("light.scene.2").label == "Szene 3, Farbwechsel" },
                      element("light.scene.2").label)
    }

    func testSavingDoesNotSwitchTheLightOn() {
        launch("winter")
        openCard()
        XCTAssertEqual(element("light.state").label, "Aus")
        element("light.scene.4").press(forDuration: 1)
        XCTAssertTrue(element("lightScene.save").waitForExistence(timeout: 3))
        app.buttons["Farbwechsel"].tap()
        element("lightScene.save").tap()
        XCTAssertTrue(waitUntil(5) { self.element("light.scene.4").label == "Szene 5, Farbwechsel" },
                      element("light.scene.4").label)
        sleep(2)
        XCTAssertEqual(element("light.state").label, "Aus")
    }

    func testBackDiscardsTheEdit() {
        launch("summer")
        openCard()
        element("light.scene.4").press(forDuration: 1)
        XCTAssertTrue(element("lightScene.back").waitForExistence(timeout: 3))
        app.buttons["Farbwechsel"].tap()
        element("lightScene.back").tap()
        XCTAssertTrue(element("lightScene.back").waitForNonExistence(timeout: 3))
        sleep(2)
        XCTAssertEqual(element("light.scene.4").label, "Szene 5, Grün")
        XCTAssertTrue(element("light.state").isHittable)
    }

    func testNothingBehindTheOpenCardCanBeTapped() {
        launch("summer")
        openCard()
        XCTAssertFalse(app.buttons["Einstellungen"].firstMatch.isEnabled)
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.92)).tap()
        XCTAssertTrue(element("light.state").waitForNonExistence(timeout: 3))
        XCTAssertTrue(waitUntil(2) { self.app.buttons["Einstellungen"].firstMatch.isEnabled })
        XCTAssertTrue(tile.label.contains("An"), "tapping beside the card must not switch the light")
    }
}
