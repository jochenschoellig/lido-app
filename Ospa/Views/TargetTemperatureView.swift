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
        content
            .padding(20)
            .frame(height: OspaStyle.cardHeight)
            #if os(macOS)
            .frame(width: 300)
            #endif
            .cardCloseButton(close)
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Temperatur")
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

            FillSlider(value: draft, range: range, step: step, isEnabled: store.canWrite,
                       fill: [OspaStyle.water, .orange], label: "Solltemperatur",
                       valueText: "\(draft.formatted(digits: 1)) Grad", identifier: "targetTemperature.slider") { newValue in
                change(to: newValue)
            } onDragging: { dragging in
                isDragging = dragging
                if !dragging { scheduleSend() }
            }
            .frame(width: 104)
            .frame(minHeight: 130, maxHeight: .infinity)

            HStack(spacing: 40) {
                stepButton(-step, systemImage: "minus", label: "Kälter")
                stepButton(step, systemImage: "plus", label: "Wärmer")
            }

            VStack(spacing: 6) {
                waterLine
                // Always room for one message line, so "Wird übernommen …" never moves the content.
                // (A fixed frame on the empty status alone would reserve nothing.)
                Color.clear
                    .frame(height: OspaStyle.cardStatusHeight)
                    .overlay { statusLine.lineLimit(1).minimumScaleFactor(0.7) }
            }
            .font(.subheadline)
            .multilineTextAlignment(.center)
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
        tileZoomOverlay(isPresented: isPresented, isVisible: isVisible, sourceFrame: sourceFrame, area: area,
                        source: source) {
            TargetTemperatureView(initial: initial) { isPresented.wrappedValue = false }
        }
    }
    #endif
}
