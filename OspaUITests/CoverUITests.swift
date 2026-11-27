import XCTest

/// The pool cover (M5) with demo data only: nothing is ever sent to a real controller.
/// The summer demo starts with the cover open, the winter demo with it closed. Run on the iPhone 18 Pro simulator.
final class CoverUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = false
        app = XCUIApplication()
    }

    private func launch(_ scenario: String) {
        app.launchArguments = ["-demoScenario", scenario, "-coverTravel", "4"]
        app.launch()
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

    private func openCard() {
        let tile = element("tile.cover")
        XCTAssertTrue(tile.waitForExistence(timeout: 5))
        tile.tap()
        XCTAssertTrue(element("cover.state").waitForExistence(timeout: 3))
    }

    private var state: String { element("cover.state").label }

    func testClosingNeedsHolding() {
        launch("summer")
        openCard()
        XCTAssertEqual(state, "Offen")
        XCTAssertFalse(element("cover.open").isEnabled, "already open")

        element("cover.close").tap()
        let hold = element("cover.hold")
        XCTAssertTrue(hold.waitForExistence(timeout: 2))

        // A short press does nothing.
        hold.press(forDuration: 0.8)
        XCTAssertTrue(hold.exists, "still on the warning page")
        element("cover.back").tap()
        XCTAssertTrue(waitUntil(2) { self.state == "Offen" })
        element("cover.close").tap()
        XCTAssertTrue(hold.waitForExistence(timeout: 2))

        // Holding long enough closes.
        hold.press(forDuration: 2.6)
        XCTAssertTrue(waitUntil(3) { self.state == "Schließt …" }, state)
        XCTAssertTrue(waitUntil(10) { self.state == "Zu" }, state)
    }

    func testStopWorksWithOneTap() {
        launch("winter")
        openCard()
        XCTAssertEqual(state, "Zu")
        element("cover.open").tap()
        XCTAssertTrue(element("cover.hold").waitForExistence(timeout: 2))
        element("cover.hold").press(forDuration: 2.6)
        XCTAssertTrue(waitUntil(3) { self.state == "Öffnet …" }, state)

        let stop = element("cover.stop")
        XCTAssertTrue(stop.waitForExistence(timeout: 2))
        stop.tap()
        XCTAssertTrue(waitUntil(3) { self.state == "Gestoppt" }, state)
        // Both directions are possible again.
        XCTAssertTrue(element("cover.open").isEnabled)
        XCTAssertTrue(element("cover.close").isEnabled)
    }
}
