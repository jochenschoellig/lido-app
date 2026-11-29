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
        app.launchArguments = ["-demoScenario", scenario]
        app.launch()
        let tile = element("tile.filter")
        XCTAssertTrue(tile.waitForExistence(timeout: 5))
        tile.tap()
        XCTAssertTrue(element("filter.state").waitForExistence(timeout: 3))
    }

    /// Summer: the program runs all day; off until the next program start, then back to the program.
    func testSwitchingOffAndBackToTheProgram() {
        openCard("summer")
        XCTAssertEqual(state, "Läuft")
        XCTAssertTrue(element("filter.program").isSelected)

        element("filter.off").tap()
        XCTAssertTrue(waitUntil(4) { self.state == "Aus" }, state)
        XCTAssertTrue(element("filter.detail").label.hasPrefix("Vorübergehend aus"), element("filter.detail").label)

        element("filter.program").tap()
        XCTAssertTrue(waitUntil(4) { self.state == "Läuft" }, state)
    }

    /// Winter: the pump is off; switching it on makes the water values valid.
    func testSwitchingOnInWinter() {
        openCard("winter")
        element("filter.on").tap()
        XCTAssertTrue(waitUntil(4) { self.state == "Läuft" }, state)
        XCTAssertEqual(element("filter.detail").label, "Vorübergehend an")
    }
}
