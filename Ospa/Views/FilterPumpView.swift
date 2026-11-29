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

    private var state: PoolState { store.state }

    var body: some View {
        content
            .cardContentPadding()
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .cardCloseButton(close)
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Filterpumpe")
            .frame(height: OspaStyle.cardHeight)
            #if os(macOS)
            .frame(width: 300)
            #endif
            .onAppear { store.clearWriteError(.filter) }
    }

    private var content: some View {
        VStack(spacing: OspaStyle.cardSpacing) {
            TimelineView(.everyMinute) { context in
                CardHeader {
                    Text("Filterpumpe")
                } value: {
                    Text(state.filterRunning ? "Läuft" : "Aus")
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

            // A new identity per state, so a running hold never carries over to the opposite command.
            HoldToConfirmButton(title: state.filterRunning ? "Ausschalten" : "Einschalten", identifier: "filter.switch") {
                store.clearWriteError(.filter)
                store.switchFilter(on: !state.filterRunning)
            }
            .id(state.filterRunning)
            .disabled(store.filterLockReason != nil || isSending)
            .cardControlRow()
        }
    }

    private var isSending: Bool {
        if case .sending = store.writeStatus(.filter) { true } else { false }
    }

    /// The program (e.g. "bis 16:00", "Start 12:00"); a lock or a message replaces it.
    @ViewBuilder private func detail(at date: Date) -> some View {
        if let reason = store.filterLockReason {
            Label(reason, systemImage: "lock.fill")
                .accessibilityIdentifier("filter.lock")
        } else if let error = store.filterWriteError {
            Label(error, systemImage: "exclamationmark.triangle.fill")
                .foregroundStyle(.yellow)
        } else if case .sending = store.writeStatus(.filter) {
            CardProgressMessage(text: "Wird übernommen …")
                .accessibilityIdentifier("filter.sending")
        } else {
            Text(FilterText.detail(state, at: date))
                .accessibilityIdentifier("filter.detail")
        }
    }
}

/// The filter pump's texts for the tile, the card and VoiceOver, including the timer program.
enum FilterText {
    /// E.g. "Läuft bis 16:00", "Aus · Start 12:00" (also when switched off until the next start), "Vorübergehend an".
    static func full(_ state: PoolState, at date: Date) -> String {
        let schedule = state.filterSchedule?.status(at: date)
        switch state.filterOverride {
        case .temporarilyOn: return "Vorübergehend an"
        case .temporarilyOff:
            // The controller resets the override at the next program start and starts the pump (confirmed on
            // 2026-11-26), so the start is all the user needs, no "temporarily" (user request, 2026-11-29).
            if let start = state.filterSchedule?.nextStart(after: date) {
                return "Aus · Start \(relativeStart(start, now: date))"
            }
            return "Vorübergehend aus"
        case .none: break
        }
        if state.filterRunning {
            if case .runningUntil(let end)? = schedule { return "Läuft bis \(end.formatted(date: .omitted, time: .shortened))" }
            return "Läuft"
        }
        if case .nextStart(let start)? = schedule { return "Aus · Start \(relativeStart(start, now: date))" }
        return "Aus"
    }

    /// For the tile, whose brightness already shows on or off (user request): "bis 16:00", "Vorübergehend".
    static func tile(_ state: PoolState, at date: Date) -> String {
        let full = full(state, at: date)
        for prefix in ["Läuft ", "Aus · ", "Vorübergehend aus", "Vorübergehend an"] where full.hasPrefix(prefix) {
            let rest = String(full.dropFirst(prefix.count))
            if prefix.hasPrefix("Vorübergehend") { return "Vorübergehend" + rest }
            return rest
        }
        return full
    }

    /// Under "Läuft"/"Aus" in the card: the program, without repeating the state ("bis 16:00", "Start 12:00",
    /// "Vorübergehend an").
    static func detail(_ state: PoolState, at date: Date) -> String {
        let full = full(state, at: date)
        for prefix in ["Läuft ", "Aus · "] where full.hasPrefix(prefix) { return String(full.dropFirst(prefix.count)) }
        if full == "Läuft" || full == "Aus" { return "Kein Zeitprogramm" }
        return full
    }

    /// "12:00", "morgen 12:00" or "Mo 12:00".
    static func relativeStart(_ start: Date, now: Date, calendar: Calendar = .current) -> String {
        let time = start.formatted(date: .omitted, time: .shortened)
        if calendar.isDate(start, inSameDayAs: now) { return time }
        if let tomorrow = calendar.date(byAdding: .day, value: 1, to: now), calendar.isDate(start, inSameDayAs: tomorrow) {
            return "morgen \(time)"
        }
        return start.formatted(.dateTime.weekday(.abbreviated).locale(Locale(identifier: "de_DE"))) + " " + time
    }
}

extension View {
    #if os(macOS)
    /// On the Mac, `FilterPumpView` opens as a popover at the tile.
    func filterPopover(isPresented: Binding<Bool>) -> some View {
        popover(isPresented: isPresented, arrowEdge: .bottom) {
            FilterPumpView { isPresented.wrappedValue = false }
        }
    }
    #endif
}
