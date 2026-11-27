import SwiftUI
import OspaKit

/// The pool cover (M5) with the safety concept from `docs/SPEC.md`:
/// 1. the buttons are locked without a safe state, and the reason is shown,
/// 2. opening or closing first pushes a warning with the statement "Ich sehe das Becken, niemand ist im Wasser",
/// 3. then the button must be held for 2 s (`HoldToConfirmButton`), releasing early sends nothing,
/// 4. while moving, a large stop button works with one tap.
///
/// The controller reports no position, only the movement and the end positions (assumed, see `CoverStatus`).
struct CoverView: View {
    @Environment(PoolStore.self) private var store
    /// The movement waiting for confirmation, pushed into the card like the light scene editor.
    @State private var confirming: CoverAction?

    let close: () -> Void

    private var cover: CoverStatus { store.state.cover }

    var body: some View {
        ZStack {
            content
                .padding(20)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .cardCloseButton(close)
                .offset(x: confirming == nil ? 0 : -90)
                .opacity(confirming == nil ? 1 : 0)
                .allowsHitTesting(confirming == nil)
                .accessibilityHidden(confirming != nil)
                .accessibilityElement(children: .contain)
                .accessibilityLabel("Abdeckung")

            if let action = confirming {
                CoverConfirmView(action: action) {
                    withAnimation(Self.pushAnimation) { confirming = nil }
                } confirmed: {
                    switch action {
                    case .open: store.openCover()
                    case .close: store.closeCover()
                    }
                    withAnimation(Self.pushAnimation) { confirming = nil }
                }
                .transition(.move(edge: .trailing))
            }
        }
        .frame(height: OspaStyle.cardHeight)
        #if os(macOS)
        .frame(width: 300)
        #endif
        .clipped()
        .onAppear { store.clearWriteError(.cover) }
        #if DEBUG
        .task {
            // `-confirmCover` opens the warning page for screenshots.
            guard ProcessInfo.processInfo.arguments.contains("-confirmCover") else { return }
            try? await Task.sleep(for: .milliseconds(600))
            withAnimation(Self.pushAnimation) { confirming = cover.isOpen ? .close : .open }
        }
        #endif
        // A lock while the warning is open (e.g. the connection drops) takes the user back.
        .onChange(of: store.coverLockReason) { _, reason in
            if reason != nil { withAnimation(Self.pushAnimation) { confirming = nil } }
        }
        #if os(iOS)
        .sensoryFeedback(.impact(weight: .heavy), trigger: cover.isMoving) { _, moving in !moving }
        #endif
    }

    static let pushAnimation = Animation.smooth(duration: 0.35)

    private var content: some View {
        VStack(spacing: 16) {
            VStack(spacing: 0) {
                Text("Abdeckung")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.secondary)
                Text(stateText)
                    .font(.system(size: 44, weight: .semibold, design: .rounded))
                    .contentTransition(.interpolate)
                    .animation(.snappy, value: cover.position)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .accessibilityIdentifier("cover.state")
            }

            CoverPicture(position: cover.position)
                .frame(maxHeight: .infinity)

            Group {
                if cover.isMoving {
                    Button(action: store.stopCover) {
                        Label("Stopp", systemImage: "stop.fill")
                            .font(.title3.weight(.semibold))
                            .frame(maxWidth: .infinity, minHeight: 56)
                    }
                    .buttonStyle(.glassProminent)
                    .tint(.red)
                    .disabled(!store.canStopCover)
                    .accessibilityIdentifier("cover.stop")
                } else {
                    HStack(spacing: 12) {
                        moveButton(.open)
                        moveButton(.close)
                    }
                }
            }
            .animation(.snappy, value: cover.isMoving)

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
    }

    private var stateText: String {
        switch cover.position {
        case .opening: "Öffnet …"
        case .closing: "Schließt …"
        case .open: "Offen"
        case .closed: "Zu"
        case .between: "Gestoppt"
        }
    }

    private func moveButton(_ action: CoverAction) -> some View {
        let atEnd = action == .open ? cover.isOpen : cover.isClosed
        return Button {
            store.clearWriteError(.cover)
            withAnimation(Self.pushAnimation) { confirming = action }
        } label: {
            Label(action.title, systemImage: action.symbol)
                .font(.headline)
                .frame(maxWidth: .infinity, minHeight: 56)
        }
        .buttonStyle(.glass)
        .disabled(store.coverLockReason != nil || atEnd)
        .accessibilityIdentifier("cover.\(action.rawValue)")
    }

    @ViewBuilder private var statusLine: some View {
        if let reason = store.coverLockReason {
            Label(reason, systemImage: "lock.fill")
                .foregroundStyle(.secondary)
                .accessibilityIdentifier("cover.lock")
        } else if let error = store.coverWriteError {
            Label(error, systemImage: "exclamationmark.triangle.fill")
                .foregroundStyle(.yellow)
        } else if case .sending = store.writeStatus(.cover) {
            HStack(spacing: 6) {
                ProgressView().controlSize(.small)
                Text("Wird gesendet …")
            }
            .foregroundStyle(.secondary)
        }
    }
}

enum CoverAction: String {
    case open, close

    var title: String { self == .open ? "Öffnen" : "Schließen" }
    var symbol: String { self == .open ? "window.shade.open" : "window.shade.closed" }
}

/// The cover as a large symbol in a glass circle; it pulses while the cover moves.
private struct CoverPicture: View {
    let position: CoverStatus.Position

    var body: some View {
        Image(systemName: position == .open || position == .opening ? "window.shade.open" : "window.shade.closed")
            .font(.system(size: 72, weight: .regular))
            .contentTransition(.symbolEffect(.replace))
            .symbolEffect(.pulse, options: .repeat(.continuous),
                          isActive: position == .opening || position == .closing)
            .foregroundStyle(.white)
            .frame(width: 150, height: 150)
            .glassEffect(.regular, in: .circle)
            .accessibilityHidden(true)
    }
}

/// The warning page (safety concept, rules 2 and 3).
private struct CoverConfirmView: View {
    @Environment(PoolStore.self) private var store
    let action: CoverAction
    let back: () -> Void
    let confirmed: () -> Void

    @State private var seesPool = false

    var body: some View {
        VStack(spacing: 18) {
            HStack {
                Button(action: back) {
                    Image(systemName: "chevron.left")
                        .font(.system(size: CardCloseButton.symbolSize, weight: .semibold))
                        .frame(width: CardCloseButton.diameter, height: CardCloseButton.diameter)
                }
                .buttonStyle(.plain)
                .glassEffect(.regular.interactive(), in: .circle)
                .accessibilityLabel("Zurück")
                .accessibilityIdentifier("cover.back")
                Spacer()
            }

            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 44))
                .foregroundStyle(.yellow)
                .accessibilityHidden(true)

            Text("Abdeckung nur betätigen, wenn Sie das Schwimmbecken sehen. Lebensgefahr, wenn sich Personen im Wasser befinden.")
                .font(.body.weight(.medium))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)

            Toggle("Ich sehe das Becken, niemand ist im Wasser", isOn: $seesPool)
                .font(.subheadline.weight(.semibold))
                .toggleStyle(.switch)
                .padding(14)
                .glassEffect(.regular, in: .rect(cornerRadius: 18))
                .accessibilityIdentifier("cover.seesPool")

            Spacer(minLength: 0)

            HoldToConfirmButton(title: action.title, symbol: action.symbol, isEnabled: seesPool, action: confirmed)
        }
        .padding(.horizontal, 20)
        .padding(.top, CardCloseButton.inset)
        .padding(.bottom, 20 + OspaStyle.cardStatusHeight)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.clear)
    }
}

/// Must be held for `duration` (safety concept, rule 3): a ring fills, the haptics get stronger, releasing early
/// cancels and sends nothing. VoiceOver users trigger it with the default action once the statement is confirmed.
struct HoldToConfirmButton: View {
    let title: String
    let symbol: String
    let isEnabled: Bool
    let action: () -> Void

    static let duration: Double = 2

    @State private var progress: Double = 0
    @State private var holdTask: Task<Void, Never>?
    /// 1–3 while holding, for increasing haptics; 4 when done.
    @State private var stage = 0

    var body: some View {
        HStack(spacing: 12) {
            ZStack {
                Circle().stroke(.white.opacity(0.25), lineWidth: 5)
                Circle()
                    .trim(from: 0, to: progress)
                    .stroke(.white, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Image(systemName: symbol)
                    .font(.system(size: 17, weight: .semibold))
            }
            .frame(width: 40, height: 40)
            Text(holdTask == nil ? "\(title): 2 Sekunden halten" : "Weiter halten …")
                .font(.headline)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, minHeight: 64)
        .padding(.horizontal, 12)
        .background(Capsule().fill(isEnabled ? Color.orange.opacity(0.85) : .white.opacity(0.12)))
        .glassEffect(.regular, in: .capsule)
        .opacity(isEnabled ? 1 : 0.5)
        .contentShape(.capsule)
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { _ in if holdTask == nil && isEnabled { begin() } }
                .onEnded { _ in cancel() }
        )
        #if os(iOS)
        .sensoryFeedback(trigger: stage) { _, stage in
            switch stage {
            case 1: .impact(weight: .light)
            case 2: .impact(weight: .medium)
            case 3: .impact(weight: .heavy)
            case 4: .success
            default: nil
            }
        }
        #endif
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel(title)
        .accessibilityHint(isEnabled ? "Doppeltippen \(title.lowercased()) die Abdeckung"
                                     : "Erst bestätigen, dass Sie das Becken sehen")
        .accessibilityAction { if isEnabled { action() } }
        .accessibilityIdentifier("cover.hold")
    }

    private func begin() {
        stage = 1
        holdTask = Task {
            let start = ContinuousClock.now
            while !Task.isCancelled {
                let elapsed = Double((ContinuousClock.now - start).components.attoseconds) / 1e18
                    + Double((ContinuousClock.now - start).components.seconds)
                progress = min(elapsed / Self.duration, 1)
                stage = progress >= 1 ? 4 : min(3, Int(progress * 3) + 1)
                if progress >= 1 {
                    holdTask = nil
                    action()
                    return
                }
                try? await Task.sleep(for: .milliseconds(16))
            }
        }
    }

    private func cancel() {
        holdTask?.cancel()
        holdTask = nil
        stage = 0
        withAnimation(.snappy) { progress = 0 }
    }
}

extension View {
    #if os(macOS)
    /// On the Mac, `CoverView` opens as a popover at the tile.
    func coverPopover(isPresented: Binding<Bool>) -> some View {
        popover(isPresented: isPresented, arrowEdge: .bottom) {
            CoverView { isPresented.wrappedValue = false }
        }
    }
    #endif
}
