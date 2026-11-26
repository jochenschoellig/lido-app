import XCTest

/// Moving tiles like the pinned tabs in the Crest browser (M3): touch and hold, drag, drop. No edit mode.
/// Runs with demo data, so no controller is needed.
/// Run on the iPhone 18 Pro simulator: XCUITest cannot drive the folded outer display of the iPhone Duo
/// simulator (swipes there do not scroll even without any app gesture).
final class TileMovingUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["-demoScenario", "summer"]
        app.launchEnvironment["OSPA_RESET_TILE_ORDER"] = "1"
        app.launch()
    }

    override func tearDown() {
        XCUIDevice.shared.orientation = .portrait
    }

    private func tile(_ name: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: "tile.\(name)").firstMatch
    }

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

    /// Landscape makes the dashboard taller than the screen, like the iPhone Duo outer display.
    private func useLandscape() {
        XCUIDevice.shared.orientation = .landscapeLeft
        sleep(1)
    }

    func testHoldingWithoutDraggingChangesNothing() {
        XCTAssertTrue(tile("pH").waitForExistence(timeout: 5))
        let before = visualOrder()
        tile("pH").press(forDuration: 1.2)
        sleep(1)
        XCTAssertEqual(visualOrder(), before)
        XCTAssertTrue(app.buttons["Einstellungen"].exists, "There is no edit mode and no checkmark")
    }

    func testHoldAndDragMovesTilesOneAfterAnother() {
        XCTAssertTrue(tile("filterPump").waitForExistence(timeout: 5))
        tile("filterPump").press(forDuration: 0.8, thenDragTo: tile("temperature"))
        XCTAssertEqual(visualOrder().first, "filterPump", "order: \(visualOrder())")

        tile("cover").press(forDuration: 0.8, thenDragTo: tile("pH"))
        XCTAssertEqual(Array(visualOrder().prefix(3)), ["filterPump", "temperature", "cover"], "order: \(visualOrder())")
        XCTAssertTrue(app.buttons["Einstellungen"].exists)
    }

    func testEveryPositionIsReachableIncludingTheEnd() {
        XCTAssertTrue(tile("temperature").waitForExistence(timeout: 5))
        tile("temperature").press(forDuration: 0.8, thenDragTo: tile("light"))
        XCTAssertEqual(visualOrder().last, "temperature", "order: \(visualOrder())")
    }

    func testOrderIsKeptAfterRelaunch() {
        XCTAssertTrue(tile("light").waitForExistence(timeout: 5))
        tile("light").press(forDuration: 0.8, thenDragTo: tile("temperature"))
        XCTAssertEqual(visualOrder().first, "light")

        app.terminate()
        app.launchEnvironment["OSPA_RESET_TILE_ORDER"] = "0"
        app.launch()
        XCTAssertTrue(tile("light").waitForExistence(timeout: 5))
        XCTAssertEqual(visualOrder().first, "light")
    }

    func testSwipingScrolls() {
        useLandscape()
        XCTAssertTrue(tile("temperature").waitForExistence(timeout: 5))
        let before = tile("temperature").frame.minY
        app.scrollViews.firstMatch.swipeUp()
        XCTAssertLessThan(tile("temperature").frame.minY, before, "The dashboard should scroll")
    }

    func testDraggingToTheTopEdgeScrollsAutomatically() {
        useLandscape()
        XCTAssertTrue(tile("light").waitForExistence(timeout: 5))
        app.scrollViews.firstMatch.swipeUp()
        app.scrollViews.firstMatch.swipeUp()
        // Hold, drag to the top edge and keep holding there while the system scrolls up.
        let topEdge = app.windows.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.22))
        tile("light").coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            .press(forDuration: 0.8, thenDragTo: topEdge, withVelocity: .default, thenHoldForDuration: 4)
        XCTAssertEqual(visualOrder().first, "light", "order: \(visualOrder())")
    }
}
