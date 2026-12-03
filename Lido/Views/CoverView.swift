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
/// So the app works out where the cover probably is from the presses it saw and the travel time
/// (`CoverSituation`, user decision 2026-11-30: the cover is used only from this app, so "Offen"/"Geschlossen"
/// instead of "… gedrückt").
struct CoverView: View {
    @Environment(PoolStore.self) private var store

    let close: () -> Void

    private var cover: CoverStatus { store.state.cover }

    var body: some View {
        content
            .cardContentPadding()
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .cardCloseButton(close)
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Abdeckung")
            .frame(height: LidoStyle.cardHeight)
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
        VStack(spacing: LidoStyle.cardSpacing) {
            TimelineView(.periodic(from: .now, by: 1)) { context in
                CardHeader {
                    Text("Abdeckung")
                } value: {
                    Text(CoverText.title(situation))
                        .contentTransition(.interpolate)
                        .accessibilityIdentifier("cover.state")
                } detail: {
                    detail(at: context.date)
                }
                .animation(.snappy, value: store.coverPress)
                .animation(.snappy, value: store.coverMove)
            }

            Image(systemName: symbol)
                .font(.system(size: 72))
                .contentTransition(.symbolEffect(.replace))
                .frame(maxHeight: .infinity)
                .accessibilityHidden(true)

            // Just as wide as the text needs without an extra line (user request: three lines on the iPhone),
            // centered, the symbol centered on the text's height.
            NarrowestFit {
                HStack(alignment: .center, spacing: 10) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.title3)
                        .foregroundStyle(.yellow)
                        .accessibilityHidden(true)
                    Text("Nur betätigen, wenn du das Schwimmbecken siehst. Lebensgefahr, wenn sich Personen im Wasser befinden!")
                        .fixedSize(horizontal: false, vertical: true)
                }
                .font(.footnote.weight(.medium))
            }

            Group {
                if store.coverMove != nil {
                    // Exactly `cardControlHeight` high: the prominent glass button style would add its own padding.
                    Button(action: store.stopCover) {
                        Text("Anhalten")
                            .font(.title3.weight(.semibold))
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .glassEffect(.regular.tint(.red).interactive(), in: .capsule)
                            .contentShape(.capsule)
                    }
                    .buttonStyle(.plain)
                    .disabled(!store.canStopCover)
                    .accessibilityHint("Sendet die Richtung noch einmal, das hält die Abdeckung an.")
                    .accessibilityIdentifier("cover.stop")
                } else {
                    // Both stay enabled: the controller never reports whether the cover is already at the end.
                    HStack(spacing: 12) {
                        // Schließen left, Öffnen right (user request).
                        HoldToConfirmButton(title: String(localized: "Schließen"), identifier: "cover.close") { store.closeCover() }
                        HoldToConfirmButton(title: String(localized: "Öffnen"), identifier: "cover.open") { store.openCover() }
                    }
                    .disabled(store.coverLockReason != nil)
                }
            }
            .cardControlRow()
            .animation(.snappy, value: store.coverMove == nil)
        }
    }

    private var situation: CoverSituation {
        CoverSituation(press: store.coverPress, move: store.coverMove, cover: cover, travel: store.coverTravelSeconds)
    }

    /// Closed, or the direction of the movement.
    private var symbol: String {
        if case .closing = situation { return "window.shade.closed" }
        return situation.isClosed ? "window.shade.closed" : "window.shade.open"
    }

    /// Since when it is open or closed, or the remaining travel time; a lock or a message replaces it.
    @ViewBuilder private func detail(at date: Date) -> some View {
        if let reason = store.coverLockReason {
            Label(reason, systemImage: "lock.fill")
                .accessibilityIdentifier("cover.lock")
        } else if let error = store.coverWriteError {
            Label(error, systemImage: "exclamationmark.triangle.fill")
                .foregroundStyle(.yellow)
        } else if case .sending = store.writeStatus(.cover) {
            CardProgressMessage(text: String(localized: "Wird gesendet …"))
        } else {
            Text(CoverText.detail(situation, at: date))
                .monospacedDigit()
                .accessibilityIdentifier("cover.detail")
        }
    }
}

/// Lays out its content as narrow as possible without making it taller than at the full width, e.g. a wrapped
/// text keeps its number of lines but gets balanced line lengths instead of one long and one short line.
struct NarrowestFit: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let view = subviews.first else { return .zero }
        let width = narrowestWidth(of: view, within: proposal.width)
        return CGSize(width: proposal.width ?? width, height: view.sizeThatFits(.init(width: width, height: nil)).height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard let view = subviews.first else { return }
        let width = narrowestWidth(of: view, within: bounds.width)
        view.place(at: CGPoint(x: bounds.midX, y: bounds.midY), anchor: .center,
                   proposal: .init(width: width, height: nil))
    }

    private func narrowestWidth(of view: LayoutSubview, within available: CGFloat?) -> CGFloat {
        let maxWidth = available ?? view.sizeThatFits(.unspecified).width
        let height = view.sizeThatFits(.init(width: maxWidth, height: nil)).height
        var low: CGFloat = 0, high = maxWidth
        // Binary search for the smallest width that keeps the height.
        while high - low > 1 {
            let mid = (low + high) / 2
            if view.sizeThatFits(.init(width: mid, height: nil)).height <= height + 0.5 { high = mid } else { low = mid }
        }
        return ceil(high)
    }
}

enum CoverAction: String, Codable {
    case open, close

    init?(_ button: CoverStatus.Button) {
        switch button {
        case .open: self = .open
        case .close: self = .close
        case .none: return nil
        }
    }

    /// The button the controller reports after this command.
    var button: CoverStatus.Button { self == .open ? .open : .close }
}

/// Where the cover probably is (user decision 2026-11-30: no "… gedrückt"). From the last press this app saw and
/// the travel time; if it saw none, from the controller's last button, without a time.
enum CoverSituation: Equatable {
    case opening(until: Date)
    case closing(until: Date)
    /// `since` is nil when the app did not see it happen.
    case open(since: Date?)
    case closed(since: Date?)
    case partlyOpen(since: Date)
    /// Only the web app's (ineffective) stop button was pressed last.
    case unknown

    init(press: CoverPress?, move: CoverMove?, cover: CoverStatus, travel: TimeInterval = PoolStore.coverTravel) {
        if let move {
            self = move.action == .open ? .opening(until: move.until) : .closing(until: move.until)
        } else if let press {
            let arrived = press.date.addingTimeInterval(travel)
            self = press.stopped ? .partlyOpen(since: press.date)
                : press.action == .open ? .open(since: arrived) : .closed(since: arrived)
        } else {
            switch cover.lastButton {
            case .open: self = .open(since: nil)
            case .close: self = .closed(since: nil)
            case .none: self = .unknown
            }
        }
    }

    var isClosed: Bool { if case .closed = self { true } else { false } }
    var isMoving: Bool {
        switch self {
        case .opening, .closing: true
        default: false
        }
    }
}

/// The texts of the cover card and tile.
enum CoverText {
    static func title(_ situation: CoverSituation) -> String {
        switch situation {
        case .opening: String(localized: "Öffnet …")
        case .closing: String(localized: "Schließt …")
        case .open: String(localized: "Offen")
        case .closed: String(localized: "Geschlossen")
        case .partlyOpen: String(localized: "Teilweise offen")
        case .unknown: String(localized: "Zustand unbekannt")
        }
    }

    static func detail(_ situation: CoverSituation, at date: Date) -> String {
        switch situation {
        case .opening(let until), .closing(let until):
            let seconds = Int(until.timeIntervalSince(date).rounded(.up))
            return String(localized: "noch ca. \(max(seconds, 1)) s")
        case .open(let since?), .closed(let since?), .partlyOpen(let since):
            return String(localized: "seit \(since.formatted(date: .omitted, time: .shortened)) Uhr")
        default:
            return String(localized: "Zeitpunkt unbekannt")
        }
    }

    /// Short for the tile.
    static func tile(_ situation: CoverSituation) -> String {
        if case .unknown = situation { return String(localized: "Unbekannt") }
        return title(situation)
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
            .padding(.horizontal, 12)
            .frame(maxWidth: .infinity)
            .frame(height: LidoStyle.cardControlHeight)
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
                .cardPopoverBackground()
        }
    }
    #endif
}
