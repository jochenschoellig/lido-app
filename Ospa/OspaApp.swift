import SwiftUI

@main
struct OspaApp: App {
    @State private var store = PoolStore(mode: AppSettings.initialMode)
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            DashboardView()
                .environment(store)
                .onChange(of: scenePhase, initial: true) { _, phase in
                    // Only keep the connection open while the app is visible.
                    if phase == .active { store.start() } else if phase == .background { store.stop() }
                }
        }
        #if os(macOS)
        // Size chosen by the user on 2026-11-26 (window frame 449 × 780 pt). Window restoration is
        // disabled so the app always opens in exactly this size instead of the last used one.
        .defaultSize(width: 449, height: 780)
        .restorationBehavior(.disabled)
        .windowToolbarStyle(.unified)
        #endif
    }
}

/// Persisted settings and launch arguments.
enum AppSettings {
    static let hostKey = "controllerHost"
    static let defaultHost = "192.168.1.76"

    /// `-demoScenario summer|messages|winter` starts in demo mode, otherwise the app reads the controller.
    static var initialMode: PoolStore.Mode {
        if let raw = UserDefaults.standard.string(forKey: "demoScenario"),
           let scenario = PoolStore.DemoScenario(rawValue: raw) {
            return .demo(scenario)
        }
        return .live(host: UserDefaults.standard.string(forKey: hostKey) ?? defaultHost)
    }
}
