import SwiftUI
import OspaKit

/// Changes the pool's target temperature (M3, design variant A chosen by the user on 2026-11-26):
/// a large vertical slider like the thermostat in Apple Home, plus − and + for 0.2 °C steps.
///
/// Nothing is sent while the user is still changing the value: only after `sendDelay` without a change,
/// or when the view closes. The store then waits for the controller to report the new value.
struct TargetTemperatureView: View {
    @Environment(PoolStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var draft = 28.0
    /// The draft was changed and not sent yet.
    @State private var hasEdit = false
    @State private var isDragging = false
    @State private var sendTask: Task<Void, Never>?

    static let sendDelay: Duration = .seconds(1)
    private let range = OspaCommand.targetTemperatureRange
    private let step = OspaCommand.targetTemperatureStep

    private var state: PoolState { store.state }

    var body: some View {
        #if os(macOS)
        VStack(spacing: 16) {
            Text("Temperatur").font(.headline)
            content
        }
        .padding(20)
        .frame(width: 300, height: 500)
        #else
        NavigationStack {
            content
                .padding(.horizontal, 24)
                .padding(.vertical, 16)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background { PoolBackground() }
                .navigationTitle("Temperatur")
                .toolbarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button(role: .close) { dismiss() }
                    }
                }
        }
        #endif
    }

    private var content: some View {
        VStack(spacing: 20) {
            VStack(spacing: 2) {
                Text("Solltemperatur")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.secondary)
                Text("\(draft.formatted(digits: 1)) °C")
                    .font(.system(size: 52, weight: .semibold, design: .rounded))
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
            .frame(maxWidth: 120, minHeight: 160, maxHeight: 340)

            HStack(spacing: 48) {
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
        .onAppear {
            draft = state.targetTemperature ?? draft
            store.clearTargetTemperatureError()
        }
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
                .frame(width: 60, height: 60)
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

    private var span: Double { range.upperBound - range.lowerBound }
    private var fraction: Double { (value - range.lowerBound) / span }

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
                            .padding(.top, 10)
                            .opacity(fraction > 0.06 ? 1 : 0)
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
                        let delta = -drag.translation.height / max(height, 1) * span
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
    /// Opens `TargetTemperatureView`: a sheet on iPhone and iPad, a popover at the tile on the Mac.
    func targetTemperatureEditor(isPresented: Binding<Bool>) -> some View {
        #if os(macOS)
        popover(isPresented: isPresented, arrowEdge: .bottom) { TargetTemperatureView() }
        #else
        sheet(isPresented: isPresented) { TargetTemperatureView() }
        #endif
    }
}
