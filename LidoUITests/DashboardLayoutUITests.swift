import XCTest

/// Tile grid in portrait and landscape (user request, 2026-12-03): in landscape the four water values fill one row,
/// and the control tiles (filter pump, cover, light) always start a new row.
/// `TEST_RUNNER_SCREENSHOT_DIR=<dir>` saves a screenshot per device and orientation for review.
final class DashboardLayoutUITests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    override func tearDown() { XCUIDevice.shared.orientation = .portrait }

    func testControlTilesStartANewRowAndLandscapeHasFourColumns() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-demoScenario", "summer", "-hideFooter", "YES", "-demoLightScene", "5"] + XCUIApplication.german
        XCUIDevice.shared.orientation = .portrait
        app.launch()

        for orientation in [UIDeviceOrientation.portrait, .landscapeLeft] {
            XCUIDevice.shared.orientation = orientation
            sleep(2)
            let temperature = tile("Temperatur", in: app), redox = tile("Redox", in: app)
            let filter = tile("Filterpumpe", in: app), light = tile("Licht", in: app)
            let name = orientation == .portrait ? "portrait" : "landscape"
            if let directory = ProcessInfo.processInfo.environment["SCREENSHOT_DIR"] {
                let file = "\(UIDevice.current.name)-\(name).png".replacingOccurrences(of: " ", with: "_")
                try XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: directory).appendingPathComponent(file))
            }
            // The control tiles start in a row below the last water value, never next to it. Compares the tops only:
            // after rotating, XCUITest sometimes still reported a tile's old size.
            XCTAssertGreaterThan(filter.frame.minY, redox.frame.minY + 1, "\(name): filter pump next to the water values")
            XCTAssertEqual(filter.frame.minX, temperature.frame.minX, accuracy: 1, "\(name): control row does not start left")
            // Some screens do not rotate (the iPhone Duo's outer display): check landscape only where it happened.
            let window = app.windows.firstMatch.frame
            if orientation == .landscapeLeft, window.width > window.height {
                // Four water values in one row; the three controls in the next.
                XCTAssertEqual(redox.frame.minY, temperature.frame.minY, accuracy: 1, "landscape: water values not in one row")
                XCTAssertEqual(light.frame.minY, filter.frame.minY, accuracy: 1, "landscape: controls not in one row")
            }
        }
    }

    /// A running filter backwash (recognized, see `BackwashTracker`): a chip on top, and the card instead of the
    /// water tiles says why nothing is measured although the pump runs.
    func testBackwashShowsAChipAndExplainsThePausedValues() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-demoScenario", "summer", "-demoBackwash", "YES"] + XCUIApplication.german
        app.launch()
        XCTAssertTrue(app.staticTexts["Rückspülung"].waitForExistence(timeout: 5), "backwash chip missing")
        let explanation = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS %@", "Während der Rückspülung")).firstMatch
        XCTAssertTrue(explanation.exists, "backwash explanation missing")
        XCTAssertFalse(app.staticTexts["Werte stabilisieren sich …"].exists)
    }

    /// Only with `TEST_RUNNER_SCREENSHOT_DIR`: the temperature card in portrait and landscape, to review its size.
    func testCardScreenshots() throws {
        guard let directory = ProcessInfo.processInfo.environment["SCREENSHOT_DIR"] else { throw XCTSkip("no SCREENSHOT_DIR") }
        let app = XCUIApplication()
        app.launchArguments = ["-demoScenario", "summer", "-hideFooter", "YES", "-openTargetTemperature", "YES"]
            + XCUIApplication.german
        XCUIDevice.shared.orientation = .portrait
        app.launch()
        for orientation in [UIDeviceOrientation.portrait, .landscapeLeft] {
            XCUIDevice.shared.orientation = orientation
            sleep(3)
            let name = orientation == .portrait ? "card-portrait" : "card-landscape"
            let file = "\(UIDevice.current.name)-\(name).png".replacingOccurrences(of: " ", with: "_")
            try XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: directory).appendingPathComponent(file))
        }
    }

    private func tile(_ title: String, in app: XCUIApplication) -> XCUIElement {
        let element = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", title)).firstMatch
        XCTAssertTrue(element.waitForExistence(timeout: 5), "\(title) missing")
        return element
    }
}
