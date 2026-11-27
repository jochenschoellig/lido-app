import SwiftUI
import OspaKit

/// The pool cover (M5) with the safety concept from `docs/SPEC.md`:
/// 1. the buttons are locked without a safe state, and the reason is shown,
/// 2. opening or closing first pushes a warning (the statement toggle was dropped by the user on 2026-11-27),
/// 3. there the button must be held for 2 s (`HoldToConfirmButton`), releasing early sends nothing,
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
            // `-closeCoverNow` starts closing in demo mode (the store refuses it live), for screenshots of the movement.
            if ProcessInfo.processInfo.arguments.contains("-closeCoverNow"), case .demo = store.mode { store.closeCover() }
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

            CoverPicture(estimate: store.coverEstimate, moving: cover.isMoving)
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

/// The cover drawn as a window with a roller shade: the shade slowly moves down or up while the cover moves.
/// SF Symbols can bounce, pulse or swap, but `window.shade.*` has no animation that moves the shade itself, so it
/// is drawn here. The position is estimated (`CoverEstimate`), the controller reports none.
private struct CoverPicture: View {
    let estimate: CoverEstimate
    let moving: Bool

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !moving)) { context in
            CoverShape(closed: estimate.closedFraction(at: context.date))
        }
        .frame(width: 130, height: 170)
        .animation(.smooth(duration: 0.6), value: estimate)
        .accessibilityHidden(true)
    }
}

private struct CoverShape: View {
    /// 0 = open, 1 = closed.
    let closed: Double

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            let box: CGFloat = 22
            let inner = size.height - box - 10
            ZStack(alignment: .top) {
                // Window frame with the pool behind it.
                RoundedRectangle(cornerRadius: 18)
                    .fill(LinearGradient(colors: [OspaStyle.water.opacity(0.9), Color.cyan.opacity(0.55)],
                                         startPoint: .top, endPoint: .bottom))
                    .overlay {
                        Image(systemName: "water.waves")
                            .font(.system(size: 40))
                            .foregroundStyle(.white.opacity(0.35))
                            .offset(y: 14)
                    }
                    .padding(.top, box - 4)
                // The shade: slats from the box downwards.
                VStack(spacing: 3) {
                    ForEach(0..<14, id: \.self) { _ in
                        RoundedRectangle(cornerRadius: 2).fill(Color(white: 0.93)).frame(height: 8)
                    }
                }
                .frame(height: inner, alignment: .bottom)
                .frame(height: max(inner * closed, 0), alignment: .bottom)
                .clipped()
                .padding(.horizontal, 8)
                .padding(.top, box)
                // The box at the top.
                RoundedRectangle(cornerRadius: 8)
                    .fill(.white)
                    .frame(height: box)
            }
            .clipShape(.rect(cornerRadius: 18))
            .overlay { RoundedRectangle(cornerRadius: 18).strokeBorder(.white.opacity(0.6), lineWidth: 3) }
            .frame(width: size.width, height: size.height)
        }
    }
}

/// The warning page (safety concept, rules 2 and 3).
private struct CoverConfirmView: View {
    @Environment(PoolStore.self) private var store
    let action: CoverAction
    let back: () -> Void
    let confirmed: () -> Void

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

            Spacer(minLength: 0)

            HoldToConfirmButton(title: action.title, action: confirmed)
        }
        .padding(.horizontal, 20)
        .padding(.top, CardCloseButton.inset)
        .padding(.bottom, 20 + OspaStyle.cardStatusHeight)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.clear)
    }
}

/// Must be held for `duration` (safety concept, rule 3), like the skip button on Netflix: the text stays the same
/// and the button fills from the left while held. Releasing early drains it and sends nothing; the haptics get
/// stronger while it fills. VoiceOver users trigger it with the default action.
struct HoldToConfirmButton: View {
    let title: String
    let action: () -> Void

    static let duration: Double = 2

    @State private var progress: Double = 0
    @State private var holdTask: Task<Void, Never>?
    /// 1–3 while holding, for increasing haptics; 4 when done.
    @State private var stage = 0

    var body: some View {
        Text("\(title) – gedrückt halten")
            .font(.headline)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .frame(maxWidth: .infinity, minHeight: 60)
            .padding(.horizontal, 16)
            .background(alignment: .leading) {
                GeometryReader { proxy in
                    Rectangle()
                        .fill(Color.orange)
                        .frame(width: proxy.size.width * progress)
                }
            }
            .background(.white.opacity(0.12))
            .clipShape(.capsule)
            .glassEffect(.regular, in: .capsule)
            .contentShape(.capsule)
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { _ in if holdTask == nil && progress == 0 { begin() } }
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
            .accessibilityHint("Gedrückt halten. Mit VoiceOver: Doppeltippen.")
            .accessibilityAction { action() }
            .accessibilityIdentifier("cover.hold")
    }

    private func begin() {
        stage = 1
        holdTask = Task {
            let start = ContinuousClock.now
            while !Task.isCancelled {
                let elapsed = (ContinuousClock.now - start) / .seconds(1)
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
        withAnimation(.smooth(duration: 0.3)) { progress = 0 }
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
