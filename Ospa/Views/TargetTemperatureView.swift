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
    /// On iPhone and iPad, `TargetTemperatureView` opens like the accessory controls in Apple Home (see
    /// `TileZoomOverlay`). Apply it to the whole screen; `sourceFrame` is the tapped tile in global coordinates.
    func targetTemperatureOverlay(isPresented: Binding<Bool>, isExpanded: Binding<Bool>, initial: Double,
                                  sourceFrame: CGRect) -> some View {
        overlay {
            TileZoomOverlay(isPresented: isPresented, expanded: isExpanded, sourceFrame: sourceFrame) {
                TargetTemperatureView(initial: initial) { isPresented.wrappedValue = false }
            }
        }
    }
    #endif
}

#if os(iOS)
/// Opens a compact card like the accessory controls in Apple Home: the screen behind blurs, and the card's glass
/// grows out of the tapped tile while its content scales up and fades in. Closing runs the same way backwards.
///
/// Only the background shape's frame, the content's scale/offset and opacities are animated; the card's layout
/// never changes, so nothing flickers. `expanded` is shared with the dashboard, which fades the source tile out
/// and in with the same animation, so the tile and the card cross-fade like in Apple Home.
private struct TileZoomOverlay<Card: View>: View {
    @Binding var isPresented: Bool
    /// false = shrunk into the tile, true = open. Animated.
    @Binding var expanded: Bool
    let sourceFrame: CGRect
    @ViewBuilder let card: () -> Card

    /// True from opening until the closing animation has finished.
    @State private var isVisible = false
    @State private var cardSize = CGSize.zero

    static var cardCornerRadius: CGFloat { 36 }

    var body: some View {
        GeometryReader { proxy in
            let container = proxy.frame(in: .global)
            let source = sourceFrame.offsetBy(dx: -container.minX, dy: -container.minY)
            let target = CGRect(x: (container.width - cardSize.width) / 2, y: (container.height - cardSize.height) / 2,
                                width: cardSize.width, height: cardSize.height)
            let shape = expanded ? target : source
            let scale = cardSize.width > 0 ? source.width / cardSize.width : 1

            if isVisible {
                ZStack {
                    Rectangle()
                        .fill(.ultraThinMaterial)
                        .overlay(Color.black.opacity(0.15))
                        .opacity(expanded ? 1 : 0)
                        .contentShape(.rect)
                        .onTapGesture { isPresented = false }
                        .accessibilityHidden(true)

                    // The card's glass, morphing from the tile's frame to the card's frame.
                    Color.clear
                        .glassEffect(.regular, in: RoundedRectangle(
                            cornerRadius: expanded ? Self.cardCornerRadius : OspaStyle.tileCornerRadius, style: .continuous))
                        .frame(width: shape.width, height: shape.height)
                        .position(x: shape.midX, y: shape.midY)
                        // Fades while it lands on the tile, so the tile shows through instead of popping in at the end.
                        .opacity(expanded ? 1 : 0)

                    card()
                        .frame(maxWidth: 360)
                        .onGeometryChange(for: CGSize.self) { $0.size } action: { cardSize = $0 }
                        .scaleEffect(expanded ? 1 : scale)
                        .offset(x: expanded ? 0 : source.midX - target.midX, y: expanded ? 0 : source.midY - target.midY)
                        .opacity(expanded ? 1 : 0)
                        .padding(20)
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
                // Let the card lay out at its final size first, then grow it out of the tile.
                DispatchQueue.main.async {
                    withAnimation(.spring(duration: 0.45, bounce: 0.12)) { expanded = true }
                }
            } else {
                withAnimation(.spring(duration: 0.38, bounce: 0)) {
                    expanded = false
                } completion: {
                    if !isPresented { isVisible = false }
                }
            }
        }
    }
}
#endif
