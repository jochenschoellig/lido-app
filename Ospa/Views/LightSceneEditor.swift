import SwiftUI
import OspaKit

/// Edits a light scene's color (design agreed with the user on 2026-11-27, see the Claude Design artifact
/// "Ospa – Lichtfarben bearbeiten"): pushed into the light card by a long press on a scene circle.
///
/// Mode "Farbe": a hue slider and a white slider; mode "Farbwechsel": only the speed. Laid out like the other cards
/// (`CardHeader`: color name and white, or speed and its name). Like the web app, changes show on the light at once (preview, operation 2),
/// the check mark saves them (3), the back arrow, the X of the card and tapping beside it discard them (4).
struct LightSceneEditor: View {
    @Environment(PoolStore.self) private var store

    let scene: Int
    let done: () -> Void

    @State private var draft: LightSceneSettings
    @State private var hue: Double
    /// The original RGB (e.g. the bluish white of this installation) is kept until the hue slider moves, because
    /// the slider only knows fully saturated colors.
    @State private var hueChanged = false
    /// The user changed something; later reports of the controller no longer replace the draft.
    @State private var touched = false
    /// Saved or discarded explicitly; otherwise closing the card discards.
    @State private var finished = false
    @State private var previewTask: Task<Void, Never>?

    init(scene: LightScene, reported: LightSceneSettings?, done: @escaping () -> Void) {
        let start = reported?.scene == scene.number ? reported! : LightSceneSettings(scene)
        self.scene = scene.number
        self.done = done
        _draft = State(initialValue: start)
        _hue = State(initialValue: Self.hue(of: start))
    }

    var body: some View {
        VStack(spacing: OspaStyle.cardSpacing) {
            // Like the other cards: what is edited on top, the values in the big line and the detail line.
            CardHeader {
                Text("Szene \(scene + 1) · \(draft.colorChange ? "Tempo" : "Farbe")")
            } value: {
                Text(draft.colorChange ? percent(draft.speed) : settings.colorName)
                    .monospacedDigit()
                    .contentTransition(.numericText())
            } detail: {
                detail
            }

            HStack(spacing: 24) {
                if draft.colorChange {
                    FillSlider(value: Double(draft.speed), range: 0...255, step: 13, isEnabled: store.canWrite,
                               fill: Self.speedFill, label: "Tempo",
                               valueText: "\(percent(draft.speed))", identifier: "lightScene.speed",
                               topSymbol: "gauge.with.dots.needle.100percent",
                               bottomSymbol: "gauge.with.dots.needle.0percent") { value in
                        draft.speed = Int(min(max(value, 0), 255).rounded())
                        changed()
                    } onDragging: { dragging in
                        if !dragging { previewNow() }
                    }
                    .frame(width: OspaStyle.cardSliderWidth)
                } else {
                    HueSlider(hue: hue, isEnabled: store.canWrite) { value in
                        hue = value
                        hueChanged = true
                        changed()
                    } onDragging: { dragging in
                        if !dragging { previewNow() }
                    }
                    .frame(width: OspaStyle.cardSliderWidth)
                    FillSlider(value: Double(draft.white), range: 0...255, step: 13, isEnabled: store.canWrite,
                               fill: Self.whiteFill, label: "Weiß",
                               valueText: "\(percent(draft.white))", identifier: "lightScene.white") { value in
                        draft.white = Int(min(max(value, 0), 255).rounded())
                        changed()
                    } onDragging: { dragging in
                        if !dragging { previewNow() }
                    }
                    .frame(width: OspaStyle.cardSliderWidth)
                }
            }
            .frame(minHeight: 130, maxHeight: .infinity)

            ModeSwitch(colorChange: colorChangeBinding)
                .cardControlRow()
        }
        .cardContentPadding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .overlay(alignment: .topLeading) { backButton }
        .overlay(alignment: .topTrailing) { saveButton }
        .disabled(!store.canWrite)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Szene \(scene + 1) bearbeiten")
        .onAppear { store.loadLightScene(scene) }
        .onChange(of: store.state.reportedLightSceneSettings) { _, reported in
            // The real values arrive after the load request; take them as long as the user has not changed anything.
            guard let reported, reported.scene == scene, !touched else { return }
            draft = reported
            hue = Self.hue(of: reported)
        }
        .onDisappear {
            previewTask?.cancel()
            if !finished { store.cancelLightSceneEdit(scene) }
        }
        #if os(iOS)
        .sensoryFeedback(.selection, trigger: draft.colorChange)
        #endif
    }

    // MARK: - Values

    /// What is previewed and saved: the hue slider's color once it moved, otherwise the scene's own RGB.
    private var settings: LightSceneSettings {
        var result = draft
        if hueChanged && !draft.colorChange {
            let rgb = Self.rgb(hue: hue)
            result.red = rgb.red
            result.green = rgb.green
            result.blue = rgb.blue
        }
        return result
    }

    /// Like the temperature's gradient (user request), dark enough at the top that the white handle stays visible.
    private static let whiteFill = [Color(red: 0.30, green: 0.40, blue: 0.60), Color(red: 0.72, green: 0.78, blue: 0.90)]
    private static let speedFill = [Color(red: 0.62, green: 0.12, blue: 0.22), Color(red: 0.95, green: 0.33, blue: 0.30)]

    private var colorChangeBinding: Binding<Bool> {
        Binding {
            draft.colorChange
        } set: { colorChange in
            withAnimation(.snappy) {
                draft.colorChange = colorChange
                // A speed of 0 would leave the slider empty; start in the middle.
                if colorChange && draft.speed == 0 { draft.speed = 128 }
            }
            changed()
            previewNow()
        }
    }

    private func percent(_ value: Int) -> String {
        "\(Int((Double(value) / 255 * 100).rounded())) %"
    }

    // MARK: - Preview, save, discard

    private func changed() {
        touched = true
        // At most about four previews a second while a slider moves.
        guard previewTask == nil else { return }
        previewTask = Task {
            try? await Task.sleep(for: .milliseconds(250))
            guard !Task.isCancelled else { return }
            previewTask = nil
            store.previewLightScene(settings)
        }
    }

    private func previewNow() {
        previewTask?.cancel()
        previewTask = nil
        guard touched else { return }
        store.previewLightScene(settings)
    }

    private func save() {
        previewTask?.cancel()
        finished = true
        store.saveLightScene(settings)
        done()
    }

    private func discard() {
        previewTask?.cancel()
        finished = true
        store.cancelLightSceneEdit(scene)
        done()
    }

    // MARK: - Views

    private var backButton: some View {
        Button(action: discard) {
            Image(systemName: "chevron.left")
                .font(.system(size: CardCloseButton.symbolSize, weight: .semibold))
                .foregroundStyle(.secondary)
                .frame(width: CardCloseButton.diameter, height: CardCloseButton.diameter)
                .glassEffect(.regular.interactive(), in: .circle)
                .contentShape(.circle)
        }
        .buttonStyle(.plain)
        .padding(CardCloseButton.inset)
        .accessibilityLabel("Zurück ohne zu sichern")
        .accessibilityIdentifier("lightScene.back")
    }

    private var saveButton: some View {
        Button(action: save) {
            // Styled like the back button and the card's X (user request).
            Image(systemName: "checkmark")
                .font(.system(size: CardCloseButton.symbolSize, weight: .semibold))
                .foregroundStyle(.secondary)
                .frame(width: CardCloseButton.diameter, height: CardCloseButton.diameter)
                .glassEffect(.regular.interactive(), in: .circle)
                .contentShape(.circle)
        }
        .buttonStyle(.plain)
        .padding(CardCloseButton.inset)
        .accessibilityLabel("Sichern")
        .accessibilityIdentifier("lightScene.save")
    }

    /// Under the value: the white (color) or the speed's name (color change); a message replaces it for a while.
    @ViewBuilder private var detail: some View {
        if !store.canWrite {
            Label("Keine Verbindung zur Steuerung", systemImage: "wifi.exclamationmark")
        } else if let error = store.lightWriteError {
            Label(error, systemImage: "exclamationmark.triangle.fill")
                .foregroundStyle(.yellow)
        } else if case .sending(.loadLightScene) = store.writeStatus(.lightSceneEdit) {
            CardProgressMessage(text: "Wird geladen …")
        } else if draft.colorChange {
            Text(LightScene.speedName(draft.speed))
        } else {
            Text("Weiß \(percent(draft.white))")
        }
    }

    // MARK: - Color math

    /// Hue in degrees of an RGB color (0 for gray).
    static func hue(of settings: LightSceneSettings) -> Double {
        let r = Double(settings.red) / 255, g = Double(settings.green) / 255, b = Double(settings.blue) / 255
        let maxValue = max(r, g, b), delta = maxValue - min(r, g, b)
        guard delta > 0 else { return 0 }
        var hue: Double
        if maxValue == r { hue = (g - b) / delta } else if maxValue == g { hue = 2 + (b - r) / delta } else { hue = 4 + (r - g) / delta }
        hue *= 60
        return hue < 0 ? hue + 360 : hue
    }

    /// The fully saturated, full brightness RGB of a hue.
    static func rgb(hue: Double) -> (red: Int, green: Int, blue: Int) {
        func channel(_ n: Double) -> Int {
            let k = (n + hue / 60).truncatingRemainder(dividingBy: 6)
            return Int(((1 - max(0, min(k, 4 - k, 1))) * 255).rounded())
        }
        return (channel(5), channel(3), channel(1))
    }
}

/// A vertical rainbow capsule with a handle at the selected hue. Tapping or dragging sets the hue where the
/// finger is (unlike `FillSlider`, a color is picked by position).
struct HueSlider: View {
    let hue: Double
    let isEnabled: Bool
    let onChange: (Double) -> Void
    let onDragging: (Bool) -> Void

    private static let colors = stride(from: 0.0, through: 360, by: 30).map {
        Color(hue: $0 / 360, saturation: 1, brightness: 1)
    }

    var body: some View {
        GeometryReader { proxy in
            let height = proxy.size.height
            ZStack(alignment: .top) {
                Capsule().fill(LinearGradient(colors: Self.colors, startPoint: .top, endPoint: .bottom))
                Capsule()
                    .fill(Color(hue: hue / 360, saturation: 1, brightness: 1))
                    .strokeBorder(.white, lineWidth: 3)
                    .frame(width: 76, height: 16)
                    .shadow(color: .black.opacity(0.35), radius: 3, y: 1)
                    .offset(y: min(max(hue / 360 * height - 8, 10), height - 26))
            }
            .clipShape(.capsule)
            .glassEffect(.regular, in: .capsule)
            .opacity(isEnabled ? 1 : 0.5)
            .contentShape(.capsule)
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { drag in
                        onDragging(true)
                        onChange(min(max(drag.location.y / max(height, 1), 0), 1) * 359)
                    }
                    .onEnded { _ in onDragging(false) }
            )
        }
        .accessibilityElement()
        .accessibilityLabel("Farbe")
        .accessibilityValue(LightSceneSettings(scene: 0, red: LightSceneEditor.rgb(hue: hue).red,
                                               green: LightSceneEditor.rgb(hue: hue).green,
                                               blue: LightSceneEditor.rgb(hue: hue).blue,
                                               white: 0, speed: 0, colorChange: false).colorName)
        .accessibilityIdentifier("lightScene.hue")
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: onChange(min(hue + 15, 359)); onDragging(false)
            case .decrement: onChange(max(hue - 15, 0)); onDragging(false)
            @unknown default: break
            }
        }
    }
}

/// "Farbe" or "Farbwechsel", a segmented switch exactly `cardControlHeight` high like the large buttons of the other
/// cards (the system's segmented picker cannot be made that high).
private struct ModeSwitch: View {
    @Binding var colorChange: Bool

    var body: some View {
        HStack(spacing: 4) {
            segment("Farbe", selected: !colorChange) { colorChange = false }
            segment("Farbwechsel", selected: colorChange) { colorChange = true }
        }
        .padding(4)
        .frame(height: OspaStyle.cardControlHeight)
        .glassEffect(.regular, in: .capsule)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Modus")
        .accessibilityIdentifier("lightScene.mode")
    }

    private func segment(_ title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.headline)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background {
                    if selected { Capsule().fill(.white.opacity(0.25)) }
                }
                .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
