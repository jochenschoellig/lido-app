import SwiftUI
import OspaKit

/// The pool cover (M5), design A of the user ("remote control", 2026-11-28), on one page (user request, 2026-11-28),
/// with the safety concept from `docs/SPEC.md`:
/// 1. the buttons are locked without a safe state, and the reason is shown,
/// 2. the warning is always on the card, above the buttons,
/// 3. "Öffnen" and "Schließen" must be held for 2 s (`HoldToConfirmButton`), releasing early sends nothing,
/// 4. while this app's own movement probably runs, a large stop button works with one tap. It sends the same
///    direction again: that stops the cover, the web app's stop command does not.
///
/// The controller only reports the last button pressed, at once (see `CoverStatus`): no movement, no end position.
/// So the card shows the last press, and when this app saw it, the time and whether it came from this app. After
/// an own command the remaining travel time is estimated with `PoolStore.coverTravel`.
struct CoverView: View {
    @Environment(PoolStore.self) private var store

    let close: () -> Void

    private var cover: CoverStatus { store.state.cover }

    var body: some View {
        content
            .padding(20)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .cardCloseButton(close)
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Abdeckung")
            .frame(height: OspaStyle.cardHeight)
            #if os(macOS)
            .frame(width: 300)
            #endif
            .onAppear { store.clearWriteError(.cover) }
            #if DEBUG
            .task {
                let arguments = ProcessInfo.processInfo.arguments
                // `-closeCoverNow` starts closing in demo mode (the store refuses it live), for screenshots.
                if arguments.contains("-closeCoverNow"), case .demo = store.mode { store.closeCover() }
                // `-coverOtherDevice <s>` lets another device press "open" after a while (demo only).
                if let index = arguments.firstIndex(of: "-coverOtherDevice"), index + 1 < arguments.count,
                   let seconds = Double(arguments[index + 1]) {
                    try? await Task.sleep(for: .seconds(seconds))
                    store.simulateOtherDeviceCoverPress(.open)
                }
            }
            #endif
    }

    private var content: some View {
        VStack(spacing: 16) {
            TimelineView(.periodic(from: .now, by: 1)) { context in
                VStack(spacing: 2) {
                    Text("Abdeckung")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.secondary)
                    Text(CoverText.title(press: store.coverPress, move: store.coverMove, cover: cover))
                        .font(.system(size: 36, weight: .semibold, design: .rounded))
                        .contentTransition(.interpolate)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                        .accessibilityIdentifier("cover.state")
                    Text(CoverText.detail(press: store.coverPress, move: store.coverMove, at: context.date))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .accessibilityIdentifier("cover.detail")
                }
                .animation(.snappy, value: store.coverPress)
                .animation(.snappy, value: store.coverMove)
            }

            Image(systemName: symbol)
                .font(.system(size: 72))
                .contentTransition(.symbolEffect(.replace))
                .frame(maxHeight: .infinity)
                .accessibilityHidden(true)

            Label {
                Text("Nur betätigen, wenn Sie das Schwimmbecken sehen. Lebensgefahr, wenn sich Personen im Wasser befinden.")
            } icon: {
                Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.yellow)
            }
            .font(.footnote.weight(.medium))
            .fixedSize(horizontal: false, vertical: true)

            Group {
                if store.coverMove != nil {
                    Button(action: store.stopCover) {
                        Text("Anhalten")
                            .font(.title3.weight(.semibold))
                            .frame(maxWidth: .infinity, minHeight: 56)
                    }
                    .buttonStyle(.glassProminent)
                    .tint(.red)
                    .disabled(!store.canStopCover)
                    .accessibilityHint("Sendet die Richtung noch einmal, das hält die Abdeckung an.")
                    .accessibilityIdentifier("cover.stop")
                } else {
                    // Both stay enabled: the controller never reports whether the cover is already at the end.
                    HStack(spacing: 12) {
                        HoldToConfirmButton(title: "Öffnen", identifier: "cover.open") { store.openCover() }
                        HoldToConfirmButton(title: "Schließen", identifier: "cover.close") { store.closeCover() }
                    }
                    .disabled(store.coverLockReason != nil)
                }
            }
            .animation(.snappy, value: store.coverMove == nil)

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

    /// The last button, or the direction of this app's own movement.
    private var symbol: String {
        (store.coverMove?.action.button ?? cover.lastButton) == .close ? "window.shade.closed" : "window.shade.open"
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
        } else if store.coverMove == nil {
            Text("Zum Auslösen gedrückt halten")
                .foregroundStyle(.secondary)
        }
    }
}

enum CoverAction: String {
    case open, close

    /// The button the controller reports after this command.
    var button: CoverStatus.Button { self == .open ? .open : .close }
}

/// The texts of the cover card and tile. Only what the controller really reports, plus this app's own knowledge.
enum CoverText {
    static func title(press: CoverPress?, move: CoverMove?, cover: CoverStatus) -> String {
        if let move { return move.action == .open ? "Öffnet …" : "Schließt …" }
        if let press, press.stopped { return "Angehalten" }
        return switch press?.button ?? cover.lastButton {
        case .open: "Öffnen gedrückt"
        case .close: "Schließen gedrückt"
        case .none: "Stopp gedrückt"
        }
    }

    static func detail(press: CoverPress?, move: CoverMove?, at date: Date) -> String {
        if let move {
            let seconds = Int(move.remaining(at: date).rounded(.up))
            return seconds > 0 ? "vermutlich, noch ca. \(seconds) s" : "vermutlich"
        }
        guard let press else { return "Zeitpunkt unbekannt" }
        let time = press.date.formatted(date: .omitted, time: .shortened)
        return "um \(time) Uhr · " + (press.fromThisApp ? "in dieser App" : "an einem anderen Gerät")
    }

    /// Short for the tile.
    static func tile(press: CoverPress?, move: CoverMove?, cover: CoverStatus) -> String {
        if let move { return move.action == .open ? "Öffnet …" : "Schließt …" }
        if let press, press.stopped { return "Angehalten" }
        return switch press?.button ?? cover.lastButton {
        case .open: "Zuletzt auf"
        case .close: "Zuletzt zu"
        case .none: "Stopp gedrückt"
        }
    }
}

/// Must be held for `duration` (safety concept, rule 3), like the skip button on Netflix: the text stays the same
/// and the button fills from the left while held. Releasing early drains it and sends nothing; the haptics get
/// stronger while it fills. VoiceOver users trigger it with the default action.
struct HoldToConfirmButton: View {
    let title: String
    let identifier: String
    let action: () -> Void

    static let duration: Double = 2

    @Environment(\.isEnabled) private var isEnabled
    @State private var progress: Double = 0
    @State private var holdTask: Task<Void, Never>?
    /// 1–3 while holding, for increasing haptics; 4 when done.
    @State private var stage = 0

    var body: some View {
        Text(title)
            .font(.headline)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .frame(maxWidth: .infinity, minHeight: 56)
            .padding(.horizontal, 12)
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
            .opacity(isEnabled ? 1 : 0.4)
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { _ in if isEnabled && holdTask == nil && progress == 0 { begin() } }
                    .onEnded { _ in cancel() }
            )
            .onChange(of: isEnabled) { _, enabled in if !enabled { cancel() } }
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
            .accessibilityAction { if isEnabled { action() } }
            .accessibilityIdentifier(identifier)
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
