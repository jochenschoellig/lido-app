import SwiftUI
import OspaKit

/// Controls the underwater light (M4, variant A chosen by the user on 2026-11-27): like a light in Apple Home,
/// a large vertical control and below it the light scenes as color circles.
///
/// On the dashboard, a short tap on the light tile switches it, a long press opens this card. With DMX control
/// (this installation) the web app offers no dimmer, so the large control is an on/off switch filled with the
/// scene's color; dimmable lights without DMX get a dimmer slider instead.
struct LightView: View {
    @Environment(PoolStore.self) private var store

    @State private var dimmerDraft: Double
    @State private var isDragging = false
    /// The scene whose editor is pushed into the card, like a sub page in the settings of Things.
    @State private var editingScene: Int?

    private let close: () -> Void

    private var state: PoolState { store.state }
    private var isOn: Bool { store.displayedLightOn }
    private var selectedScene: LightScene? {
        state.lightScenes.first { $0.number == store.displayedLightScene }
    }

    init(initialDimmer: Int, close: @escaping () -> Void) {
        _dimmerDraft = State(initialValue: Double(initialDimmer))
        self.close = close
    }

    var body: some View {
        ZStack {
            content
                .padding(20)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .cardCloseButton(close)
                // Moves a little to the left and fades while the editor slides in over it.
                .offset(x: editingScene == nil ? 0 : -90)
                .opacity(editingScene == nil ? 1 : 0)
                .allowsHitTesting(editingScene == nil)
                .accessibilityHidden(editingScene != nil)
                .accessibilityElement(children: .contain)
                .accessibilityLabel("Licht")

            if let number = editingScene, let scene = state.lightScenes.first(where: { $0.number == number }) {
                LightSceneEditor(scene: scene, reported: state.reportedLightSceneSettings) {
                    withAnimation(Self.pushAnimation) { editingScene = nil }
                }
                .transition(.move(edge: .trailing))
            }
        }
        .frame(height: OspaStyle.cardHeight)
        #if os(macOS)
        .frame(width: 300)
        #endif
        .clipped()
        #if DEBUG
        .task {
            // `-editLightScene 2` opens the editor for screenshots (where XCUITest cannot long press).
            let arguments = ProcessInfo.processInfo.arguments
            if let index = arguments.firstIndex(of: "-editLightScene"), index + 1 < arguments.count,
               let scene = Int(arguments[index + 1]) {
                try? await Task.sleep(for: .milliseconds(600))
                edit(scene)
            }
        }
        #endif
    }

    /// Like a push in a navigation stack (measured from the user's recording of Things: about 0.35 s).
    private static let pushAnimation = Animation.smooth(duration: 0.35)

    private func edit(_ scene: Int) {
        guard store.canWrite else { return }
        store.clearLightErrors()
        withAnimation(Self.pushAnimation) { editingScene = scene }
    }

    private var content: some View {
        VStack(spacing: 16) {
            VStack(spacing: 0) {
                HStack(spacing: 5) {
                    Text(stateTitle)
                    if let scene = selectedScene, scene.colorChange, !state.lightDimmerAvailable {
                        Image(systemName: scene.speedSymbol).accessibilityHidden(true)
                    }
                }
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.secondary)
                Text(isOn ? "An" : "Aus")
                    .font(.system(size: 44, weight: .semibold, design: .rounded))
                    .contentTransition(.interpolate)
                    .animation(.snappy, value: isOn)
                    .accessibilityIdentifier("light.state")
            }

            Group {
                if state.lightDimmerAvailable {
                    FillSlider(value: dimmerDraft, range: 0...100, step: 10, isEnabled: store.canWrite && isOn,
                               fill: [.yellow.opacity(0.7), .yellow], label: "Helligkeit",
                               valueText: "\(Int(dimmerDraft)) Prozent", identifier: "light.dimmer") { newValue in
                        dimmerDraft = min(max(newValue.rounded(), 0), 100)
                    } onDragging: { dragging in
                        isDragging = dragging
                        if !dragging { store.setLightDimmer(Int(dimmerDraft)) }
                    }
                } else {
                    LightSwitch(isOn: isOn, color: selectedScene?.color ?? .yellow,
                                colorChange: selectedScene?.colorChange ?? false) {
                        store.clearLightErrors()
                        store.setLight(!isOn)
                    }
                }
            }
            .frame(width: 104)
            .frame(minHeight: 130, maxHeight: .infinity)

            if !state.lightScenes.isEmpty {
                sceneGrid
            }

            // Always room for one message line, as in the temperature card, so a message never moves the content.
            // (A fixed frame on the empty status alone would reserve nothing.)
            Color.clear
                .frame(height: OspaStyle.cardStatusHeight)
                .overlay {
                    statusLine
                        .font(.subheadline)
                        .multilineTextAlignment(.center)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
        }
        .disabled(!store.canWrite)
        .onAppear { store.clearLightErrors() }
        .onChange(of: state.lightDimmer) { _, reported in
            if !isDragging { dimmerDraft = Double(reported) }
        }
        #if os(iOS)
        .sensoryFeedback(.selection, trigger: store.displayedLightScene)
        .sensoryFeedback(.impact(weight: .light), trigger: isOn)
        #endif
    }

    /// "Gelb", "70 %" or "Licht" above the big state.
    private var stateTitle: String {
        if state.lightDimmerAvailable { return isOn ? "Helligkeit \(Int(dimmerDraft)) %" : "Licht" }
        guard let scene = selectedScene else { return "Licht" }
        return scene.colorChange ? "Farbwechsel · \(scene.speedName)" : scene.colorName
    }

    /// The scenes as color circles, the selected one with a ring. Two rows of three would also fit, but one row
    /// like the color favorites in Apple Home fits even on the iPhone Duo's outer display.
    private var sceneGrid: some View {
        let scenes = state.lightScenes
        return HStack(spacing: 10) {
            ForEach(scenes) { scene in
                let selected = scene.number == store.displayedLightScene
                // A short tap selects the scene, a long press edits it (like the web app and the light tile).
                SceneCircle(color: scene.color, colorChange: scene.colorChange, selected: selected)
                    .onTapGesture { select(scene.number) }
                    .onLongPressGesture(minimumDuration: 0.4) { edit(scene.number) }
                    .accessibilityElement()
                    .accessibilityAddTraits(.isButton)
                    .accessibilityLabel("Szene \(scene.number + 1), \(scene.colorName)")
                    .accessibilityHint("Lange drücken, um die Farbe zu bearbeiten")
                    .accessibilityAddTraits(selected ? .isSelected : [])
                    .accessibilityAction { select(scene.number) }
                    .accessibilityAction(named: "Farbe bearbeiten") { edit(scene.number) }
                    .accessibilityIdentifier("light.scene.\(scene.number)")
            }
        }
        .frame(maxWidth: 320)
    }

    private func select(_ scene: Int) {
        guard store.canWrite else { return }
        store.clearLightErrors()
        store.selectLightScene(scene)
    }

    @ViewBuilder private var statusLine: some View {
        if !store.canWrite {
            Label("Keine Verbindung zur Steuerung", systemImage: "wifi.exclamationmark")
                .foregroundStyle(.secondary)
        } else if let error = store.lightWriteError {
            Label(error, systemImage: "exclamationmark.triangle.fill")
                .foregroundStyle(.yellow)
        } else if store.isSendingLight {
            HStack(spacing: 6) {
                ProgressView().controlSize(.small)
                Text("Wird übernommen …")
            }
            .foregroundStyle(.secondary)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Wird übernommen …")
            .accessibilityIdentifier("light.sending")
        }
    }

}

extension LightScene {
    /// The scene's display color (the color change scene: its first color, see `fill`).
    var color: Color {
        Color(red: Double(red) / 255, green: Double(green) / 255, blue: Double(blue) / 255)
    }

    /// Fill for circles and the switch: the color, or a rainbow for the color change scene.
    var fill: AnyShapeStyle {
        colorChange ? AnyShapeStyle(SceneCircle.rainbow) : AnyShapeStyle(color)
    }

    /// Light colors (the white scenes, yellow) need a dark symbol on top.
    var isLight: Bool {
        !colorChange && (0.299 * Double(red) + 0.587 * Double(green) + 0.114 * Double(blue)) / 255 > 0.6
    }
}

/// The big on/off control for lights without a dimmer, like a non-dimmable light in Apple Home: a capsule that
/// glows in the scene's color when on.
private struct LightSwitch: View {
    let isOn: Bool
    let color: Color
    let colorChange: Bool
    let toggle: () -> Void

    var body: some View {
        Button(action: toggle) {
            ZStack(alignment: .bottom) {
                Capsule().fill(.white.opacity(0.15))
                if isOn {
                    Capsule()
                        // Color change: a rainbow from top to bottom (user request), the circles keep the round one.
                        .fill(colorChange ? AnyShapeStyle(LinearGradient(colors: SceneCircle.rainbowColors,
                                                                         startPoint: .top, endPoint: .bottom))
                              : AnyShapeStyle(LinearGradient(colors: [color.opacity(0.75), color],
                                                             startPoint: .bottom, endPoint: .top)))
                        .transition(.opacity)
                }
                Image(systemName: isOn ? "lightbulb.max.fill" : "lightbulb.slash.fill")
                    .font(.system(size: 30, weight: .semibold))
                    .foregroundStyle(isOn ? .black.opacity(0.65) : .white.opacity(0.8))
                    .padding(.bottom, 26)
            }
            .clipShape(.capsule)
            .glassEffect(.regular, in: .capsule)
            .contentShape(.capsule)
            .animation(.snappy, value: isOn)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Licht")
        .accessibilityValue(isOn ? "An" : "Aus")
        .accessibilityIdentifier("light.switch")
    }
}

/// A scene's color as a circle; the color change scene as a rainbow.
struct SceneCircle: View {
    let color: Color
    let colorChange: Bool
    let selected: Bool

    static let rainbowColors: [Color] = [.red, .yellow, .green, .cyan, .blue, .purple, .red]
    static let rainbow = AngularGradient(colors: rainbowColors, center: .center)

    var body: some View {
        Circle()
            .fill(colorChange ? AnyShapeStyle(Self.rainbow) : AnyShapeStyle(color))
            .padding(selected ? 4 : 0)
            .overlay {
                Circle().strokeBorder(.white, lineWidth: selected ? 2.5 : 0)
            }
            .frame(maxWidth: 44, maxHeight: 44)
            .aspectRatio(1, contentMode: .fit)
            .contentShape(.circle)
            .animation(.snappy, value: selected)
    }
}

extension View {
    #if os(macOS)
    /// On the Mac, `LightView` opens as a popover at the tile.
    func lightPopover(isPresented: Binding<Bool>, initialDimmer: Int) -> some View {
        popover(isPresented: isPresented, arrowEdge: .bottom) {
            LightView(initialDimmer: initialDimmer) { isPresented.wrappedValue = false }
        }
    }
    #endif
}
