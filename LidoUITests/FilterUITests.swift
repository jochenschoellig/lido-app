import XCTest

/// The filter pump card with demo data only: nothing is ever sent to a real controller.
/// Run on the iPhone 18 Pro simulator.
final class FilterUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = false
        app = XCUIApplication()
    }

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

    private var state: String { element("filter.state").label }

    private func openCard(_ scenario: String) {
        app.launchArguments = ["-demoScenario", scenario] + XCUIApplication.german
        app.launch()
        let tile = element("tile.filter")
        XCTAssertTrue(tile.waitForExistence(timeout: 5))
        tile.tap()
        XCTAssertTrue(element("filter.state").waitForExistence(timeout: 3))
    }

    /// Summer: the program runs all day. Holding switches the pump off until the next program start, a tap does
    /// nothing.
    func testHoldingSwitchesOff() {
        openCard("summer")
        XCTAssertEqual(state, "Läuft")
        let button = element("filter.switch")
        XCTAssertEqual(button.label, "Ausschalten")

        button.tap()
        usleep(2_000_000)
        XCTAssertEqual(state, "Läuft", "a tap does nothing")

        button.press(forDuration: 2.6)
        XCTAssertTrue(waitUntil(4) { self.state == "Aus" }, state)
        XCTAssertTrue(element("filter.detail").label.hasPrefix("Start "), element("filter.detail").label)
        XCTAssertEqual(element("filter.switch").label, "Einschalten")
    }

    /// Winter: the pump is off; switching it on makes it run temporarily.
    func testHoldingSwitchesOnInWinter() {
        openCard("winter")
        element("filter.switch").press(forDuration: 2.6)
        XCTAssertTrue(waitUntil(4) { self.state == "Läuft" }, state)
        XCTAssertEqual(element("filter.detail").label, "Vorübergehend an")
    }

    /// "Ein" set on the controller's display: the tile says so instead of the timer program, and the card names it
    /// as the reason why the pump cannot be switched.
    func testContinuousModeFromTheDisplay() {
        app.launchArguments = ["-demoScenario", "continuous"] + XCUIApplication.german
        app.launch()
        let tile = element("tile.filter")
        XCTAssertTrue(tile.waitForExistence(timeout: 5))
        XCTAssertEqual(tile.label, "Filterpumpe, Läuft · Dauerbetrieb")
        tile.tap()
        XCTAssertTrue(element("filter.state").waitForExistence(timeout: 3))
        XCTAssertEqual(state, "Läuft")
        XCTAssertEqual(element("filter.lock").label, "Am Display auf Dauerbetrieb gestellt")
        XCTAssertFalse(element("filter.switch").isEnabled)
    }

    /// "Aus" set on the controller's display: no "Start 12:00", because the program will not start the pump.
    func testOffModeFromTheDisplay() {
        app.launchArguments = ["-demoScenario", "offAtDisplay"] + XCUIApplication.german
        app.launch()
        let tile = element("tile.filter")
        XCTAssertTrue(tile.waitForExistence(timeout: 5))
        XCTAssertEqual(tile.label, "Filterpumpe, Am Display ausgeschaltet")
        tile.tap()
        XCTAssertTrue(element("filter.state").waitForExistence(timeout: 3))
        XCTAssertEqual(state, "Aus")
        XCTAssertEqual(element("filter.lock").label, "Am Display ausgeschaltet")
        XCTAssertFalse(element("filter.switch").isEnabled)
    }
}
