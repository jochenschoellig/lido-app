import SwiftUI
import OspaKit

/// Changes the pool's target temperature (M3, design variant A chosen by the user on 2026-11-26):
/// a large vertical slider like the thermostat in Apple Home, plus − and + for 0.2 °C steps.
///
/// Nothing is sent while the user is still changing the value: only after `sendDelay` without a change,
/// or when the view closes. The store then waits for the controller to report the new value.
struct TargetTemperatureView: View {
    @Environment(PoolStore.self) private var store

    /// Starts with the current target, so nothing animates when the view opens.
    @State private var draft: Double
    /// The draft was changed and not sent yet.
    @State private var hasEdit = false
    @State private var isDragging = false
    @State private var sendTask: Task<Void, Never>?

    static let sendDelay: Duration = .seconds(1)
    private let range = OspaCommand.targetTemperatureRange
    private let step = OspaCommand.targetTemperatureStep

    private let close: () -> Void

    private var state: PoolState { store.state }

    init(initial: Double, close: @escaping () -> Void) {
        _draft = State(initialValue: OspaCommand.normalizedTargetTemperature(initial))
        self.close = close
    }

    var body: some View {
        VStack(spacing: 14) {
            header
            content
        }
        .padding(20)
        #if os(macOS)
        .frame(width: 300, height: 470)
        #endif
    }

    /// Title with a round close button on the right, like the compact overlays in Things.
    private var header: some View {
        ZStack {
            Text("Temperatur").font(.headline)
            #if os(iOS)
            HStack {
                Spacer()
                Button(action: close) {
                    Label("Schließen", systemImage: "xmark")
                        .labelStyle(.iconOnly)
                        .font(.body.weight(.semibold))
                        .frame(width: 32, height: 32)
                }
                .buttonStyle(.glass)
                .buttonBorderShape(.circle)
            }
            #endif
        }
    }

    private var content: some View {
        VStack(spacing: 16) {
            VStack(spacing: 0) {
                Text("Solltemperatur")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.secondary)
                Text("\(draft.formatted(digits: 1)) °C")
                    .font(.system(size: 44, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .contentTransition(.numericText(value: draft))
                    .animation(.snappy, value: draft)
                    .accessibilityIdentifier("targetTemperature.value")
            }

            TemperatureSlider(value: draft, range: range, isEnabled: store.canWrite) { newValue in
                change(to: newValue)
            } onDragging: { dragging in
                isDragging = dragging
                if !dragging { scheduleSend() }
            }
            .frame(width: 104)
            .frame(minHeight: 130, maxHeight: 230)

            HStack(spacing: 40) {
                stepButton(-step, systemImage: "minus", label: "Kälter")
                stepButton(step, systemImage: "plus", label: "Wärmer")
            }

            VStack(spacing: 6) {
                waterLine
                statusLine
            }
            .font(.subheadline)
            .multilineTextAlignment(.center)
            .frame(minHeight: 44, alignment: .top)
        }
        .disabled(!store.canWrite)
        .onAppear { store.clearTargetTemperatureError() }
        .onDisappear { sendNow() }
        .onChange(of: state.targetTemperature) { _, reported in
            // Follow changes from the controller (or another client) unless the user is editing.
            guard let reported, !hasEdit, !isDragging, !isSending else { return }
            draft = reported
        }
        .onChange(of: store.targetTemperatureWrite) { _, status in
            // After an error, show the value the controller actually has.
            if case .failed = status, let reported = state.targetTemperature, !hasEdit { draft = reported }
        }
        #if os(iOS)
        .sensoryFeedback(.selection, trigger: Int(draft.rounded(.down)))
        #endif
    }

    private var isSending: Bool {
        if case .sending = store.targetTemperatureWrite { true } else { false }
    }

    @ViewBuilder private var waterLine: some View {
        HStack(spacing: 10) {
            if state.waterValuesValid, let water = state.waterTemperature {
                Label("Wasser \(water.formatted(digits: 1)) °C", systemImage: "thermometer.and.liquid.waves")
            } else {
                Label("Wasser: keine Messung", systemImage: "fanblades.slash.fill")
            }
            if state.heatingOn {
                Label("Heizt", systemImage: "flame.fill").foregroundStyle(.orange)
            }
        }
        .foregroundStyle(.secondary)
    }

    @ViewBuilder private var statusLine: some View {
        if !store.canWrite {
            Label("Keine Verbindung zur Steuerung", systemImage: "wifi.exclamationmark")
                .foregroundStyle(.secondary)
        } else {
            switch store.targetTemperatureWrite {
            case .sending:
                HStack(spacing: 6) {
                    ProgressView().controlSize(.small)
                    Text("Wird übernommen …")
                }
                .foregroundStyle(.secondary)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Wird übernommen …")
                .accessibilityIdentifier("targetTemperature.sending")
            case .failed(let message):
                Label(message, systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(.yellow)
            case .idle:
                EmptyView()
            }
        }
    }

    private func stepButton(_ delta: Double, systemImage: String, label: String) -> some View {
        Button {
            change(to: draft + delta)
            scheduleSend()
        } label: {
            Image(systemName: systemImage)
                .font(.title2.weight(.semibold))
                .frame(width: 52, height: 52)
        }
        .buttonStyle(.glass)
        .buttonBorderShape(.circle)
        .buttonRepeatBehavior(.enabled)
        .accessibilityLabel(label)
        .disabled(delta < 0 ? draft <= range.lowerBound : draft >= range.upperBound)
    }

    private func change(to value: Double) {
        let value = OspaCommand.normalizedTargetTemperature(value)
        guard value != draft else { return }
        draft = value
        hasEdit = true
        store.clearTargetTemperatureError()
    }

    /// Sends once the user paused for `sendDelay` (and is not dragging).
    private func scheduleSend() {
        sendTask?.cancel()
        guard hasEdit, !isDragging else { return }
        sendTask = Task {
            try? await Task.sleep(for: Self.sendDelay)
            guard !Task.isCancelled else { return }
            sendNow()
        }
    }

    private func sendNow() {
        sendTask?.cancel()
        sendTask = nil
        guard hasEdit else { return }
        hasEdit = false
        store.setTargetTemperature(draft)
    }
}

/// Vertical slider in the style of the Home thermostat: a wide capsule that fills from the bottom.
/// Dragging moves the value relative to where the finger started, so a touch never makes it jump.
private struct TemperatureSlider: View {
    let value: Double
    let range: ClosedRange<Double>
    let isEnabled: Bool
    let onChange: (Double) -> Void
    let onDragging: (Bool) -> Void

    @State private var dragStart: Double?

    /// The lowest value still shows a visible fill (user request), so it is clear the slider can be grabbed.
    private static let minimumFill = 0.11

    private var span: Double { range.upperBound - range.lowerBound }
    private var fraction: Double {
        Self.minimumFill + (1 - Self.minimumFill) * (value - range.lowerBound) / span
    }

    var body: some View {
        GeometryReader { proxy in
            let height = proxy.size.height
            ZStack(alignment: .bottom) {
                Capsule().fill(.white.opacity(0.15))
                Rectangle()
                    .fill(LinearGradient(colors: [OspaStyle.water, .orange], startPoint: .bottom, endPoint: .top))
                    .frame(height: max(height * fraction, 0))
                    .overlay(alignment: .top) {
                        Capsule()
                            .fill(.white)
                            .frame(width: 44, height: 5)
                            .padding(.top, 8)
                    }
            }
            .clipShape(.capsule)
            .glassEffect(.regular, in: .capsule)
            .opacity(isEnabled ? 1 : 0.5)
            .contentShape(.capsule)
            .gesture(
                DragGesture(minimumDistance: 2)
                    .onChanged { drag in
                        if dragStart == nil {
                            dragStart = value
                            onDragging(true)
                        }
                        let delta = -drag.translation.height / max(height * (1 - Self.minimumFill), 1) * span
                        onChange((dragStart ?? value) + delta)
                    }
                    .onEnded { _ in
                        dragStart = nil
                        onDragging(false)
                    }
            )
            .animation(.snappy(duration: 0.15), value: value)
        }
        .accessibilityElement()
        .accessibilityLabel("Solltemperatur")
        .accessibilityIdentifier("targetTemperature.slider")
        .accessibilityValue("\(value.formatted(digits: 1)) Grad")
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: onChange(value + OspaCommand.targetTemperatureStep); onDragging(false)
            case .decrement: onChange(value - OspaCommand.targetTemperatureStep); onDragging(false)
            @unknown default: break
            }
        }
    }
}

extension View {
    #if os(macOS)
    /// On the Mac, `TargetTemperatureView` opens as a popover at the tile.
    func targetTemperaturePopover(isPresented: Binding<Bool>, initial: Double) -> some View {
        popover(isPresented: isPresented, arrowEdge: .bottom) {
            TargetTemperatureView(initial: initial) { isPresented.wrappedValue = false }
        }
    }
    #else
    /// On iPhone and iPad, `TargetTemperatureView` grows out of the tapped tile like the accessory controls in
    /// Apple Home (see `TileZoomOverlay`). Apply it to the whole screen. `sourceFrame` is the tile in global
    /// coordinates, `source` draws the tile, so a copy of it can grow into the card. `area` is the part of the
    /// screen with the tiles (global, without title bar and safe area); the card is centered in it.
    func targetTemperatureOverlay(isPresented: Binding<Bool>, isVisible: Binding<Bool>, initial: Double,
                                  sourceFrame: CGRect, area: CGRect,
                                  @ViewBuilder source: @escaping () -> some View) -> some View {
        overlay {
            TileZoomOverlay(isPresented: isPresented, isVisible: isVisible, sourceFrame: sourceFrame, area: area,
                            source: source) {
                TargetTemperatureView(initial: initial) { isPresented.wrappedValue = false }
            }
        }
    }
    #endif
}

#if os(iOS)
/// Grows a compact card out of a tile, like the accessory controls in Apple Home.
///
/// Three layers share one spring: the card's glass morphs from the tile's frame to the card's frame; a copy of
/// the tile starts exactly on top of the real one and grows with it, fading out early; the card's content grows
/// from the tile's size and fades in. Closing runs backwards like in Apple Home: the content stays visible while
/// it flies into the tile, blurring and fading on the way and the copy lands exactly on the tile, so hiding
/// the overlay and showing the real tile again is invisible. Only frames, transforms and opacity animate, never
/// the card's layout. The screen behind is only dimmed slightly (user request).
private struct TileZoomOverlay<Source: View, Card: View>: View {
    @Binding var isPresented: Bool
    /// True from opening until the closing animation has finished; the dashboard hides the real tile meanwhile.
    @Binding var isVisible: Bool
    let sourceFrame: CGRect
    /// The tiles' area in global coordinates, without the title bar and the safe area. The card is centered in it,
    /// so on the iPhone Duo's outer display it sits over the tiles, not under the title or the column with the
    /// clock and the settings button.
    let area: CGRect
    let source: () -> Source
    @ViewBuilder let card: () -> Card

    @State private var expanded = false
    @State private var cardSize = CGSize.zero

    private static var cardCornerRadius: CGFloat { 36 }
    // Measured from a screen recording of Apple Home: the card flies back into the tile in about 0.25 s without
    // overshoot, its content still visible, blurring and fading on the way; the tile's own content appears only
    // shortly before landing.
    private static var openAnimation: Animation { .spring(duration: 0.4, bounce: 0.1) }
    private static var closeAnimation: Animation { .smooth(duration: 0.28) }

    var body: some View {
        GeometryReader { proxy in
            let container = proxy.frame(in: .global)
            let tile = sourceFrame.offsetBy(dx: -container.minX, dy: -container.minY)
            let safe = area.isEmpty ? CGRect(origin: .zero, size: container.size)
                : area.offsetBy(dx: -container.minX, dy: -container.minY)
            // Centered in the tiles' area; if the card is taller, it may reach into the title bar, never further.
            let centeredY = safe.midY - cardSize.height / 2
            let target = CGRect(x: safe.midX - cardSize.width / 2,
                                y: cardSize.height <= safe.height ? centeredY
                                    : max(min(centeredY, safe.maxY - cardSize.height), (container.height - cardSize.height) / 2),
                                width: cardSize.width, height: cardSize.height)
            let shape = expanded && cardSize != .zero ? target : tile
            let tileScale = tile.width > 0 ? shape.width / tile.width : 1
            let cardScale = cardSize.width > 0 ? shape.width / cardSize.width : 1
            let shapeCornerRadius = expanded ? Self.cardCornerRadius : OspaStyle.tileCornerRadius

            if isVisible {
                ZStack {
                    Color.black.opacity(expanded ? 0.18 : 0)
                        .contentShape(.rect)
                        .onTapGesture { isPresented = false }
                        .accessibilityHidden(true)

                    // The card's glass, morphing from the tile's frame to the card's frame. Slightly navy, so bright
                    // tiles behind do not shine through. Fades out while landing, so it never doubles the tile's glass.
                    // Only the opacity gets its own timing (scoped), the frame follows the shared animation.
                    Color.clear
                        .glassEffect(.regular.tint(OspaStyle.navy.opacity(0.45)),
                                     in: RoundedRectangle(cornerRadius: shapeCornerRadius, style: .continuous))
                        .animation(expanded ? nil : .easeIn(duration: 0.1).delay(0.1)) { $0.opacity(expanded ? 1 : 0) }
                        .frame(width: shape.width, height: shape.height)
                        .position(x: shape.midX, y: shape.midY)

                    // The tile itself growing: fades out quickly when opening, back in (and sharp) only shortly
                    // before landing. The card's glass is gone by then, so the copy lands looking exactly like the
                    // real tile (in a glass container like on the dashboard) and swapping them does not flicker.
                    GlassEffectContainer {
                        source()
                    }
                        .frame(width: tile.width, height: tile.height)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                        .animation(expanded ? .easeOut(duration: 0.12) : .easeOut(duration: 0.12).delay(0.08)) {
                            $0.blur(radius: expanded ? 6 : 0).opacity(expanded ? 0 : 1)
                        }
                        .scaleEffect(tileScale)
                        .position(x: shape.midX, y: shape.midY)

                    // The card's content, scaled to the glass's width and cut off at its edge, like in Apple Home.
                    // Its layout is always the final one. When closing it stays visible while flying into the tile,
                    // blurring and fading on the way.
                    ZStack {
                        card()
                            .frame(maxWidth: 360)
                            .onGeometryChange(for: CGSize.self) { $0.size } action: { cardSize = $0 }
                            .padding(.horizontal, 20)
                            .frame(width: safe.width)
                            .animation(expanded ? .easeOut(duration: 0.24).delay(0.04) : .easeIn(duration: 0.24)) {
                                $0.blur(radius: expanded ? 0 : 8).opacity(expanded ? 1 : 0)
                            }
                            .scaleEffect(expanded ? 1 : cardScale)
                            .offset(x: (expanded ? target.midX : tile.midX) - container.width / 2,
                                    y: (expanded ? target.midY : tile.midY) - container.height / 2)
                    }
                    .frame(width: container.width, height: container.height)
                    .mask {
                        RoundedRectangle(cornerRadius: shapeCornerRadius, style: .continuous)
                            .frame(width: shape.width, height: shape.height)
                            .position(x: shape.midX, y: shape.midY)
                    }
                    .accessibilityAddTraits(.isModal)
                }
                .frame(width: container.width, height: container.height)
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(isVisible)
        .onChange(of: isPresented) { _, presented in
            if presented {
                isVisible = true
                // Lay the card out at its final size first, then grow it out of the tile.
                DispatchQueue.main.async {
                    withAnimation(Self.openAnimation) { expanded = true }
                }
            } else {
                withAnimation(Self.closeAnimation) {
                    expanded = false
                } completion: {
                    // Crossfade the landed copy into the real tile: glass in and outside the overlay never looks
                    // exactly alike, so a hard swap shows as a short flicker.
                    if !isPresented { withAnimation(.easeInOut(duration: 0.12)) { isVisible = false } }
                }
            }
        }
    }
}
#endif
