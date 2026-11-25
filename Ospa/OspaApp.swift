import SwiftUI

@main
struct OspaApp: App {
    /// The demo scenario can be preselected with the launch argument `-demoScenario summer|messages|winter`.
    @State private var store = PoolStore(
        demoScenario: PoolStore.DemoScenario(rawValue: UserDefaults.standard.string(forKey: "demoScenario") ?? "") ?? .winter
    )

    var body: some Scene {
        WindowGroup {
            DashboardView()
                .environment(store)
        }
        #if os(macOS)
        .defaultSize(width: 900, height: 720)
        .windowToolbarStyle(.unified)
        #endif
    }
}
