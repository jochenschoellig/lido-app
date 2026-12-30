import SwiftUI

@main
struct LidoApp: App {
    @State private var store = PoolStore(mode: AppSettings.initialMode)
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(store)
                #if os(macOS)
                .background(LaunchWindowSize())
                // Below about 295 pt, macOS moves the settings button into the toolbar's overflow menu (»).
                // The window can't get that narrow (user request); WindowGroup takes the minimum from here.
                .frame(minWidth: 320)
                #endif
                .onChange(of: scenePhase, initial: true) { _, phase in
                    // Only keep the connection open while the app is visible.
                    if phase == .active { store.start() } else if phase == .background { store.stop() }
                }
        }
        #if os(macOS)
        // Size chosen by the user on 2026-11-26 (window frame 449 × 780 pt). Window restoration stays on;
        // only the first window after a fresh app launch is reset to this size (see `LaunchWindowSize`).
        .defaultSize(width: LaunchWindowSize.size.width, height: LaunchWindowSize.size.height)
        .windowToolbarStyle(.unified)
        #endif
    }
}

/// Without a controller address the app shows the welcome screen, otherwise the dashboard.
private struct RootView: View {
    @Environment(PoolStore.self) private var store

    var body: some View {
        if store.needsSetup {
            WelcomeView()
        } else {
            DashboardView()
        }
    }
}

/// Persisted settings and launch arguments.
enum AppSettings {
    static let hostKey = "controllerHost"
    /// Travel time of the cover in seconds (Settings › Cover), see `PoolStore.coverTravel`.
    static let coverTravelKey = "coverTravel"
    static let defaultCoverTravel = 150
    static let coverTravelRange = 10...600

    /// The controller's address from the settings, empty until it was set up (welcome screen).
    static var storedHost: String {
        (UserDefaults.standard.string(forKey: hostKey) ?? "").trimmingCharacters(in: .whitespaces)
    }

    /// `-demoScenario summer|messages|winter|continuous|permanentlyOff` starts in demo mode, otherwise the app reads the controller.
    static var initialMode: PoolStore.Mode {
        if let raw = UserDefaults.standard.string(forKey: "demoScenario"),
           let scenario = PoolStore.DemoScenario(rawValue: raw) {
            return .demo(scenario)
        }
        return .live(host: storedHost)
    }
}

#if os(macOS)
import AppKit

/// After the app was quit completely, the first window opens in the user's chosen size, even if
/// macOS restores a different size. Windows reopened while the app keeps running are left alone.
struct LaunchWindowSize: NSViewRepresentable {
    static let size: CGSize = {
        #if DEBUG
        // `-windowSize 720x1100` for screenshots, e.g. so a popover fits inside the window.
        let arguments = ProcessInfo.processInfo.arguments
        if let index = arguments.firstIndex(of: "-windowSize"), index + 1 < arguments.count {
            let parts = arguments[index + 1].split(separator: "x").compactMap { Double($0) }
            if parts.count == 2 { return CGSize(width: parts[0], height: parts[1]) }
        }
        #endif
        return CGSize(width: 449, height: 780)
    }()
    @MainActor private static var applied = false

    func makeNSView(context: Context) -> NSView { WindowObserver() }
    func updateNSView(_ nsView: NSView, context: Context) {}

    private final class WindowObserver: NSView {
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            guard let window, !LaunchWindowSize.applied else { return }
            LaunchWindowSize.applied = true
            // Run after SwiftUI and state restoration have set their frame. Keep the top left corner.
            DispatchQueue.main.async {
                var frame = window.frame
                frame.origin.y += frame.height - LaunchWindowSize.size.height
                frame.size = LaunchWindowSize.size
                window.setFrame(frame, display: true)
            }
        }
    }
}
#endif
