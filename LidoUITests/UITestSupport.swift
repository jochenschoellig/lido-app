import XCTest

extension XCUIApplication {
    /// The tests check German texts and numbers ("29,0 °C"), so they run in German whatever the simulator's
    /// language is.
    static let german = ["-AppleLanguages", "(de)", "-AppleLocale", "de_DE"]
}
