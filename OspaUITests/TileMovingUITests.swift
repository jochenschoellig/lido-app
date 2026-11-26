import XCTest

/// Moving tiles like on the Home Screen (M3). Runs with demo data, so no controller is needed.
/// Run on the iPhone 18 Pro simulator: XCUITest cannot drive the folded outer display of the iPhone Duo
/// simulator (swipes there do not scroll even without any app gesture).
final class TileMovingUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["-demoScenario", "summer"]
        app.launchEnvironment["OSPA_RESET_TILE_ORDER"] = "1"
        app.launchEnvironment["OSPA_UITEST_NO_JIGGLE"] = "1"
        app.launch()
    }

    private func tile(_ name: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: "tile.\(name)").firstMatch
    }

    private var doneButton: XCUIElement { app.buttons["doneRearranging"] }
    private var settingsButton: XCUIElement { app.buttons["Einstellungen"] }

    /// Tiles in reading order (top to bottom, left to right).
    private func visualOrder() -> [String] {
        let names = ["temperature", "pH", "chlorine", "redox", "filterPump", "cover", "light"]
        let frames: [(name: String, frame: CGRect)] = names.map { ($0, tile($0).frame) }
        let sorted = frames.sorted { a, b in
            let sameRow = abs(a.frame.minY - b.frame.minY) <= 10
            return sameRow ? a.frame.minX < b.frame.minX : a.frame.minY < b.frame.minY
        }
        return sorted.map { $0.name }
    }

    func testTouchAndHoldStartsModeWithoutDragging() {
        XCTAssertTrue(tile("pH").waitForExistence(timeout: 5))
        XCTAssertTrue(settingsButton.exists)

        tile("pH").press(forDuration: 1.0)

        XCTAssertTrue(doneButton.waitForExistence(timeout: 2), "Touch and hold should start moving mode")
        XCTAssertFalse(settingsButton.exists, "The checkmark replaces the settings button")
        XCTAssertEqual(visualOrder().first, "temperature", "Holding alone must not move anything")

        doneButton.tap()
        XCTAssertTrue(settingsButton.waitForExistence(timeout: 2))
        XCTAssertFalse(doneButton.exists)
    }

    func testHoldAndDragMovesTileAndModeStaysUntilCheckmark() {
        XCTAssertTrue(tile("filterPump").waitForExistence(timeout: 5))

        // Hold, then drag the filter pump onto the first position.
        tile("filterPump").press(forDuration: 0.8, thenDragTo: tile("temperature"))

        XCTAssertTrue(doneButton.waitForExistence(timeout: 2))
        XCTAssertEqual(visualOrder().first, "filterPump")

        // Still in moving mode: another tile can be grabbed and dragged right away, without holding.
        tile("cover").press(forDuration: 0.1, thenDragTo: tile("pH"))
        XCTAssertTrue(doneButton.exists, "Moving mode ends only with the checkmark")
        XCTAssertEqual(Array(visualOrder().prefix(3)), ["filterPump", "temperature", "cover"], "full order: \(visualOrder())")

        doneButton.tap()
        XCTAssertTrue(settingsButton.waitForExistence(timeout: 2))
    }

    func testEveryPositionIsReachableIncludingTheEnd() {
        XCTAssertTrue(tile("temperature").waitForExistence(timeout: 5))
        // Drag the first tile onto the last one: it must end up at the very end.
        tile("temperature").press(forDuration: 0.8, thenDragTo: tile("light"))
        XCTAssertEqual(visualOrder().last, "temperature")
        doneButton.tap()
    }

    func testOrderIsKeptAfterRelaunch() {
        XCTAssertTrue(tile("light").waitForExistence(timeout: 5))
        tile("light").press(forDuration: 0.8, thenDragTo: tile("temperature"))
        doneButton.tap()
        XCTAssertEqual(visualOrder().first, "light")

        app.terminate()
        app.launchEnvironment["OSPA_RESET_TILE_ORDER"] = "0"
        app.launch()
        XCTAssertTrue(tile("light").waitForExistence(timeout: 5))
        XCTAssertEqual(visualOrder().first, "light")
    }

    /// Landscape makes the dashboard taller than the screen, like the iPhone Duo outer display.
    private func useLandscape() {
        XCUIDevice.shared.orientation = .landscapeLeft
        sleep(1)
    }

    override func tearDown() {
        XCUIDevice.shared.orientation = .portrait
    }

    func testSwipingScrollsOutsideMovingMode() {
        useLandscape()
        XCTAssertTrue(tile("temperature").waitForExistence(timeout: 5))
        let before = tile("temperature").frame.minY
        app.scrollViews.firstMatch.swipeUp()
        XCTAssertFalse(doneButton.exists, "A swipe must not start moving mode")
        XCTAssertLessThan(tile("temperature").frame.minY, before, "The dashboard should scroll")
    }

    func testDraggingToTheTopEdgeScrollsAutomatically() {
        useLandscape()
        XCTAssertTrue(tile("light").waitForExistence(timeout: 5))
        // Start at the bottom, so the top of the dashboard is scrolled out of view on small screens.
        app.scrollViews.firstMatch.swipeUp()
        app.scrollViews.firstMatch.swipeUp()
        let light = tile("light")
        XCTAssertTrue(light.isHittable)
        // Hold, drag to just below the navigation bar and keep holding there while it scrolls up.
        let topEdge = app.windows.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.22))
        light.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            .press(forDuration: 0.8, thenDragTo: topEdge, withVelocity: .default, thenHoldForDuration: 4)
        XCTAssertEqual(visualOrder().first, "light", "order: \(visualOrder())")
        doneButton.tap()
    }
}
