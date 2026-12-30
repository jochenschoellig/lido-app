import SwiftUI
import OspaKit

/// Switches the filter pump on or off (user decision, 2026-11-29): one button, because the state is known, and it
/// must be held like the cover's buttons (`HoldToConfirmButton`), so the pump is never switched by accident.
/// It sends the web app's "temporarily on/off" (`FilterpumpeVoruebergehendSchalten` 1/2), which the controller
/// resets at the next program start; the button does not say "temporarily", the detail line does.
/// Laid out like the other cards (`CardLayout`): the state and the program on top, the fan in the middle.
struct FilterPumpView: View {
    @Environment(PoolStore.self) private var store

    let close: () -> Void

    @State private var selectedMode: FilterMode

    init(initialMode: FilterMode?, close: @escaping () -> Void) {
        self.close = close
        var selected = initialMode ?? .program
        #if DEBUG
        // Screenshots of the draft: `-filterDraftSelect <0|1|2>` preselects a mode in the switch.
        if let raw = UserDefaults.standard.string(forKey: "filterDraftSelect").flatMap(Int.init),
           let mode = FilterMode(rawValue: raw) { selected = mode }
        #endif
        _selectedMode = State(initialValue: selected)
    }

    private var state: PoolState { store.state }

    var body: some View {
        content
            .cardContentPadding()
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .cardCloseButton(close)
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Filterpumpe")
            .frame(height: LidoStyle.cardHeight)
            #if os(macOS)
            .frame(width: 300)
            #endif
            .onAppear { store.clearWriteError(.filter) }
            #if DEBUG
            .task {
                // `-switchFilterAfter <s>` switches the pump in demo mode without holding, for recordings.
                let arguments = ProcessInfo.processInfo.arguments
                guard case .demo = store.mode, let index = arguments.firstIndex(of: "-switchFilterAfter"),
                      index + 1 < arguments.count, let seconds = Double(arguments[index + 1]) else { return }
                try? await Task.sleep(for: .seconds(seconds))
                store.switchFilter(on: !state.filterRunning)
            }
            #endif
    }

    private var content: some View {
        VStack(spacing: LidoStyle.cardSpacing) {
            TimelineView(.everyMinute) { context in
                CardHeader {
                    Text("Filterpumpe")
                } value: {
                    (state.filterRunning ? Text("Läuft") : Text("Aus"))
                        .contentTransition(.interpolate)
                        .animation(.snappy, value: state.filterRunning)
                        .accessibilityIdentifier("filter.state")
                } detail: {
                    detail(at: context.date)
                }
            }

            Image(systemName: state.filterRunning ? "fanblades.fill" : "fanblades.slash.fill")
                .font(.system(size: 72))
                .symbolEffect(.rotate, options: .repeat(.continuous), isActive: state.filterRunning)
                // A new view per state, otherwise the slashed fan kept turning after switching off.
                .id(state.filterRunning)
                .frame(maxHeight: .infinity)
                .accessibilityHidden(true)

            #if DEBUG
            if Self.draft == 2 {
                CardSegmentedSwitch(selection: $selectedMode, options: [
                    .init(title: "Programm", value: .program, identifier: "filter.mode.program"),
                    .init(title: "Dauerbetrieb", value: .on, identifier: "filter.mode.on"),
                    .init(title: "Aus", value: .off, identifier: "filter.mode.off"),
                ])
                .disabled(store.filterModeLockReason != nil || isSending)
            }
            #endif

            controlButton
                .cardControlRow()
        }
        .onChange(of: state.filterMode) { selectedMode = state.filterMode ?? .program }
        .onChange(of: store.filterWriteError) { selectedMode = state.filterMode ?? .program }
    }

    #if DEBUG
    /// Draft for the user (2026-12-30): `-filterDraft 2` shows all three modes in the card, otherwise only
    /// "Zum Zeitprogramm" when the display set another mode.
    static var draft: Int { UserDefaults.standard.integer(forKey: "filterDraft") }
    #else
    static var draft: Int { 1 }
    #endif

    /// Selected in the mode switch (draft 2), sent only by holding the button below.
    private var pendingMode: FilterMode? {
        Self.draft == 2 && selectedMode != state.filterMode ? selectedMode : nil
    }

    // A new identity per action, so a running hold never carries over to the opposite command.
    @ViewBuilder private var controlButton: some View {
        if let pendingMode {
            HoldToConfirmButton(title: Self.confirmTitle(pendingMode), identifier: "filter.mode.confirm") {
                store.clearWriteError(.filter)
                store.setFilterMode(pendingMode)
            }
            .id("mode-\(pendingMode.rawValue)")
            .disabled(store.filterModeLockReason != nil || isSending)
        } else if Self.draft != 2, let mode = state.filterMode, mode != .program {
            HoldToConfirmButton(title: String(localized: "Zum Zeitprogramm"), identifier: "filter.mode.program") {
                store.clearWriteError(.filter)
                store.setFilterMode(.program)
            }
            .id("program")
            .disabled(store.filterModeLockReason != nil || isSending)
        } else {
            HoldToConfirmButton(title: state.filterRunning ? String(localized: "Ausschalten") : String(localized: "Einschalten"),
                                identifier: "filter.switch") {
                store.clearWriteError(.filter)
                store.switchFilter(on: !state.filterRunning)
            }
            .id(state.filterRunning)
            .disabled(store.filterLockReason != nil || isSending)
        }
    }

    private static func confirmTitle(_ mode: FilterMode) -> String {
        switch mode {
        case .program: String(localized: "Zeitprogramm einstellen")
        case .on: String(localized: "Dauerbetrieb einstellen")
        case .off: String(localized: "Dauerhaft ausschalten")
        }
    }

    private var isSending: Bool {
        if case .sending = store.writeStatus(.filter) { true } else { false }
    }

    /// The program (e.g. "bis 16:00", "Start 12:00"); a lock or a message replaces it.
    @ViewBuilder private func detail(at date: Date) -> some View {
        if let reason = store.filterModeLockReason {
            Label(reason, systemImage: "lock.fill")
                .accessibilityIdentifier("filter.lock")
        } else if pendingMode == .off, case .idle = store.writeStatus(.filter) {
            Label("Kein Filtern, keine Heizung", systemImage: "exclamationmark.triangle.fill")
                .foregroundStyle(.yellow)
        } else if let error = store.filterWriteError {
            Label(error, systemImage: "exclamationmark.triangle.fill")
                .foregroundStyle(.yellow)
        } else if case .sending = store.writeStatus(.filter) {
            CardProgressMessage(text: String(localized: "Wird übernommen …"))
                .accessibilityIdentifier("filter.sending")
        } else {
            Text(FilterText.detail(state, at: date))
                .accessibilityIdentifier("filter.detail")
        }
    }
}

/// The filter pump's texts for the tile, the card and VoiceOver, including the timer program.
enum FilterText {
    /// What the pump does with respect to the timer program.
    enum Situation: Equatable {
        case runningUntil(Date)
        case running
        /// Off until the next program start, also after switching it off (the controller resets the override
        /// there, confirmed on 2026-11-26, so the start is all the user needs: user request, 2026-11-29).
        case offUntil(Date)
        case off
        case temporarilyOn
        /// Switched off without a program that would start it again.
        case temporarilyOff
        /// Set to "Ein" on the controller's display: runs regardless of the program.
        case continuous
        /// Set to "Aus" on the controller's display: the program does not start it.
        case offAtDisplay
    }

    static func situation(_ state: PoolState, at date: Date) -> Situation {
        switch state.filterMode {
        case .on: return .continuous
        case .off: return .offAtDisplay
        case .program, nil: break
        }
        let schedule = state.filterSchedule
        switch state.filterOverride {
        case .temporarilyOn: return .temporarilyOn
        case .temporarilyOff:
            return schedule?.nextStart(after: date).map(Situation.offUntil) ?? .temporarilyOff
        case .none: break
        }
        let status = schedule?.status(at: date)
        if state.filterRunning {
            if case .runningUntil(let end)? = status { return .runningUntil(end) }
            return .running
        }
        if case .nextStart(let start)? = status { return .offUntil(start) }
        return .off
    }

    /// For VoiceOver, e.g. "Läuft bis 16:00", "Aus · Start 12:00", "Vorübergehend an".
    static func full(_ state: PoolState, at date: Date) -> String {
        switch situation(state, at: date) {
        case .runningUntil(let end): String(localized: "Läuft bis \(time(end))")
        case .running: String(localized: "Läuft")
        case .offUntil(let start): String(localized: "Aus · Start \(relativeStart(start, now: date))")
        case .off: String(localized: "Aus")
        case .temporarilyOn: String(localized: "Vorübergehend an")
        case .temporarilyOff: String(localized: "Vorübergehend aus")
        case .continuous: state.filterRunning ? String(localized: "Läuft · Dauerbetrieb") : String(localized: "Dauerbetrieb")
        case .offAtDisplay: String(localized: "Dauerhaft aus")
        }
    }

    /// For the tile, whose brightness already shows on or off (user request): "bis 16:00", "Start 12:00",
    /// "Vorübergehend".
    static func tile(_ state: PoolState, at date: Date) -> String {
        switch situation(state, at: date) {
        case .runningUntil(let end): String(localized: "bis \(time(end))")
        case .running: String(localized: "Läuft")
        case .offUntil(let start): String(localized: "Start \(relativeStart(start, now: date))")
        case .off: String(localized: "Aus")
        case .temporarilyOn, .temporarilyOff: String(localized: "Vorübergehend")
        case .continuous: String(localized: "Dauerbetrieb")
        case .offAtDisplay: String(localized: "Dauerhaft aus")
        }
    }

    /// Under "Läuft"/"Aus" in the card: the program, without repeating the state.
    static func detail(_ state: PoolState, at date: Date) -> String {
        switch situation(state, at: date) {
        case .runningUntil(let end): String(localized: "bis \(time(end))")
        case .offUntil(let start): String(localized: "Start \(relativeStart(start, now: date))")
        case .running, .off: String(localized: "Kein Zeitprogramm")
        case .temporarilyOn: String(localized: "Vorübergehend an")
        case .temporarilyOff: String(localized: "Vorübergehend aus")
        case .continuous: String(localized: "Dauerbetrieb")
        case .offAtDisplay: String(localized: "Dauerhaft aus")
        }
    }

    private static func time(_ date: Date) -> String {
        date.formatted(date: .omitted, time: .shortened)
    }

    /// "12:00", "morgen 12:00" or "Mo 12:00".
    static func relativeStart(_ start: Date, now: Date, calendar: Calendar = .current) -> String {
        let time = time(start)
        if calendar.isDate(start, inSameDayAs: now) { return time }
        if let tomorrow = calendar.date(byAdding: .day, value: 1, to: now), calendar.isDate(start, inSameDayAs: tomorrow) {
            return String(localized: "morgen \(time)")
        }
        return start.formatted(.dateTime.weekday(.abbreviated)) + " " + time
    }
}

extension View {
    #if os(macOS)
    /// On the Mac, `FilterPumpView` opens as a popover at the tile.
    func filterPopover(isPresented: Binding<Bool>, initialMode: FilterMode?) -> some View {
        popover(isPresented: isPresented, arrowEdge: .bottom) {
            FilterPumpView(initialMode: initialMode) { isPresented.wrappedValue = false }
                .cardPopoverBackground()
        }
    }
    #endif
}
