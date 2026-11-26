import SwiftUI
import OspaKit

/// Main screen: status summary (filter, refill, heating, messages), messages banner and tiles for water and controls.
struct DashboardView: View {
    @Environment(PoolStore.self) private var store
    @State private var showsSettings = false
    @AppStorage(TileOrder.key) private var storedOrder = ""
    @State private var draggedTile: TileID?
    /// False until the first state has been shown. The switch from the "Verbinde …" placeholder to the
    /// tiles must not be animated, otherwise the footer slides down after launch (seen on the Mac).
    @State private var showedFirstState = false

    private var state: PoolState { store.state }
    private let columns = [GridItem(.adaptive(minimum: OspaStyle.tileMinWidth), spacing: OspaStyle.spacing)]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    if store.hasState {
                        if store.isStale {
                            StaleBanner(connection: store.connection, lastUpdate: store.lastUpdate)
                        }
                        // Grey out everything when the values may be outdated (user request).
                        VStack(alignment: .leading, spacing: 24) { content }
                            .saturation(store.isStale ? 0 : 1)
                            .opacity(store.isStale ? 0.45 : 1)
                            .allowsHitTesting(!store.isStale)
                            .animation(.smooth, value: store.isStale)
                    } else {
                        ConnectionPlaceholder(connection: store.connection)
                    }
                    ConnectionFooter(connection: store.connection, lastUpdate: store.lastUpdate)
                }
                .padding(.horizontal, 20)
                #if os(macOS)
                .padding(.top, 20)
                #else
                .padding(.top, 12)
                #endif
                .padding(.bottom, 32)
                .frame(maxWidth: 1100)
                .frame(maxWidth: .infinity)
                .animation(showedFirstState ? .smooth : nil, value: state)
                .onChange(of: store.hasState, initial: true) { _, hasState in
                    // Enable animations only after the first state was rendered without one.
                    if hasState { DispatchQueue.main.async { showedFirstState = true } } else { showedFirstState = false }
                }
            }
            .background { PoolBackground() }
            .navigationTitle("Pool")
            #if os(iOS)
            .toolbarTitleDisplayMode(.inlineLarge)
            .toolbarColorScheme(.dark, for: .navigationBar)
            #endif
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button("Einstellungen", systemImage: "gearshape") { showsSettings = true }
                }
            }
            .sheet(isPresented: $showsSettings) {
                SettingsView()
            }
        }
        // The background is always dark. Setting the scheme for the whole hierarchy keeps the status bar
        // light; overriding only the environment let it switch colors while scrolling (iPhone Duo outer display).
        .preferredColorScheme(.dark)
    }

    /// No section headings (user request): water values and controls share one grid of equally sized tiles.
    @ViewBuilder private var content: some View {
        if StatusSummary.hasChips(state, settling: store.valuesSettling) {
            StatusSummary(state: state, settling: store.valuesSettling)
        }

        if !state.activeMessages.isEmpty {
            MessagesBanner(messages: state.activeMessages)
        }

        GlassEffectContainer(spacing: OspaStyle.spacing) {
            VStack(spacing: OspaStyle.spacing) {
                if !state.waterValuesValid {
                    WaterValuesPausedCard(targetTemperature: state.targetTemperature.map { $0.formatted(digits: 1) })
                }
                // Long-press (iOS) or click (Mac) and drag a tile to move it. No edit mode, no buttons.
                LazyVGrid(columns: columns, spacing: OspaStyle.spacing) {
                    ForEach(visibleTiles) { tile in
                        self.tile(tile)
                            .contentShape(.dragPreview, RoundedRectangle(cornerRadius: OspaStyle.tileCornerRadius, style: .continuous))
                            .onDrag {
                                draggedTile = tile
                                return NSItemProvider(object: tile.rawValue as NSString)
                            }
                            .onDrop(of: [.text], delegate: TileDropDelegate(target: tile, dragged: $draggedTile, order: orderBinding))
                    }
                }
            }
        }
    }

    private var order: [TileID] { TileOrder.decode(storedOrder) }

    private var orderBinding: Binding<[TileID]> {
        Binding(get: { order }, set: { storedOrder = TileOrder.encode($0) })
    }

    /// Tiles shown in the user's order. Water tiles are hidden while the values are invalid
    /// (the "Keine Messung" card is shown above the grid instead), cover and light only if installed.
    private var visibleTiles: [TileID] {
        order.filter { tile in
            switch tile {
            case .temperature, .pH, .chlorine, .redox: state.waterValuesValid
            case .filterPump: true
            case .cover: state.hasCover
            case .light: state.hasLight
            }
        }
    }

    @ViewBuilder private func tile(_ tile: TileID) -> some View {
        switch tile {
        case .temperature:
            MeasurementTile(title: "Temperatur", value: format(state.waterTemperature, 1), unit: "°C",
                            target: state.targetTemperature.map { $0.formatted(digits: 1) },
                            systemImage: "thermometer.and.liquid.waves")
        case .pH:
            MeasurementTile(title: "pH", value: format(state.pH, 2), unit: "",
                            target: state.pHTarget.map { $0.formatted(digits: 2) },
                            systemImage: "testtube.2")
        case .chlorine:
            MeasurementTile(title: "Chlor", value: format(state.chlorine, 2), unit: "mg/l",
                            target: state.chlorineTarget.map { $0.formatted(digits: 2) },
                            systemImage: "bubbles.and.sparkles.fill")
        case .redox:
            MeasurementTile(title: "Redox", value: format(state.redox, 0), unit: "mV",
                            target: state.redoxControlActive ? state.redoxTarget.map { $0.formatted(digits: 0) } : nil,
                            systemImage: "bolt.fill")
        case .filterPump:
            TimelineView(.everyMinute) { context in
                AccessoryTile(title: "Filterpumpe", status: filterStatus(at: context.date),
                              systemImage: state.filterRunning ? "fanblades.fill" : "fanblades.slash.fill",
                              isActive: state.filterRunning, activeTint: OspaStyle.water,
                              symbolAnimates: state.filterRunning)
            }
        case .cover:
            AccessoryTile(title: "Abdeckung", status: coverStatus,
                          systemImage: state.cover.isOpen ? "window.shade.open" : "window.shade.closed",
                          isActive: state.cover.isMoving, activeTint: .orange)
        case .light:
            AccessoryTile(title: "Licht", status: lightStatus, systemImage: state.lightOn ? "lightbulb.max.fill" : "lightbulb.fill",
                          isActive: state.lightOn, activeTint: .yellow)
        }
    }

    private func format(_ value: Double?, _ digits: Int) -> String {
        value.map { $0.formatted(digits: digits) } ?? "–"
    }

    /// Status including the timer program, e.g. "Läuft bis 16:00" or "Aus · Start 12:00".
    private func filterStatus(at date: Date) -> String {
        let schedule = state.filterSchedule?.status(at: date)
        switch state.filterOverride {
        case .temporarilyOn: return "Vorübergehend an"
        case .temporarilyOff:
            // The user wants to know when the pump starts again. Confirmed on 2026-11-26: the controller
            // resets the override at the next program start and starts the pump.
            if case .nextStart(let start)? = schedule {
                return "Vorübergehend aus · Start \(Self.relativeStart(start, now: date))"
            }
            return "Vorübergehend aus"
        case .none: break
        }
        if state.filterRunning {
            if case .runningUntil(let end)? = schedule { return "Läuft bis \(end.formatted(date: .omitted, time: .shortened))" }
            return "Läuft"
        }
        if case .nextStart(let start)? = schedule { return "Aus · Start \(Self.relativeStart(start, now: date))" }
        return "Aus"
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

    private var lightStatus: String {
        guard state.lightOn else { return "Aus" }
        return state.lightDimmable ? "An · \(state.lightDimmer) %" : "An"
    }

    private var coverStatus: String {
        let cover = state.cover
        if cover.opening { return "Öffnet …" }
        if cover.closing { return "Schließt …" }
        if cover.isOpen { return "Offen" }
        if cover.isClosed { return "Geschlossen" }
        return "Unbekannt"
    }
}

/// Short summary chips under the title, like the category buttons in the Home app.
private struct StatusSummary: View {
    let state: PoolState
    let settling: Bool

    static func hasChips(_ state: PoolState, settling: Bool) -> Bool {
        settling || state.freshWaterRefilling || state.heatingOn
    }

    var body: some View {
        GlassEffectContainer(spacing: 8) {
            FlowLayout(spacing: 8, lineSpacing: 8) {
                // Only active states, per user request (the filter pump has its own tile).
                if settling { chip("Werte stabilisieren sich …", "hourglass") }
                if state.freshWaterRefilling { chip("Nachspeisung", "spigot.fill") }
                if state.heatingOn { chip("Heizt", "flame.fill") }
            }
        }
    }

    private func chip(_ text: String, _ systemImage: String) -> some View {
        Label(text, systemImage: systemImage)
            .font(.subheadline.weight(.medium))
            .foregroundStyle(.white)
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .glassEffect(.regular, in: .capsule)
    }
}

/// Moves the dragged tile live while it hovers over other tiles, like on the Home Screen.
private struct TileDropDelegate: DropDelegate {
    let target: TileID
    @Binding var dragged: TileID?
    @Binding var order: [TileID]

    func dropEntered(info: DropInfo) {
        guard let dragged, dragged != target else { return }
        withAnimation(.smooth(duration: 0.25)) {
            order = TileOrder.move(dragged, onto: target, in: order)
        }
    }

    func dropUpdated(info: DropInfo) -> DropProposal? { DropProposal(operation: .move) }

    func performDrop(info: DropInfo) -> Bool {
        dragged = nil
        return true
    }
}

/// Prominent hint when the shown values may be outdated because the connection is gone.
private struct StaleBanner: View {
    let connection: PoolStore.Connection
    let lastUpdate: Date?

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: connection == .accessDenied ? "lock.fill" : "wifi.exclamationmark")
                .font(.title2)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline)
                Text(subtitle).font(.subheadline).opacity(0.8)
            }
            Spacer(minLength: 0)
            if connection != .accessDenied {
                ProgressView().controlSize(.small).tint(.white)
            }
        }
        .foregroundStyle(.white)
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassEffect(.regular.tint(.gray.opacity(0.6)), in: RoundedRectangle(cornerRadius: OspaStyle.tileCornerRadius, style: .continuous))
        .accessibilityElement(children: .combine)
    }

    private var title: String {
        connection == .accessDenied ? "Zugriff verweigert" : "Keine Verbindung zur Steuerung"
    }

    private var subtitle: String {
        let stand = lastUpdate.map { "Stand \($0.formatted(date: .omitted, time: .shortened))" } ?? "Stand unbekannt"
        if connection == .accessDenied { return "Passwort in den Einstellungen prüfen · " + stand }
        return stand + " · neuer Versuch läuft"
    }
}

/// Shown instead of the dashboard until the first state arrives.
private struct ConnectionPlaceholder: View {
    let connection: PoolStore.Connection

    var body: some View {
        VStack(spacing: 14) {
            switch connection {
            case .accessDenied:
                Image(systemName: "lock.fill").font(.largeTitle)
                Text("Zugriff verweigert").font(.headline)
                Text("Die Steuerung hat das Passwort abgelehnt.").font(.subheadline).opacity(0.7)
            case .disconnected(let reason):
                Image(systemName: "wifi.exclamationmark").font(.largeTitle)
                Text("Steuerung nicht erreichbar").font(.headline)
                Text(reason).font(.subheadline).opacity(0.7).multilineTextAlignment(.center)
            default:
                ProgressView().controlSize(.large)
                Text("Verbinde mit der Steuerung …").font(.headline)
            }
        }
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity, minHeight: 300)
    }
}

/// Small connection line at the bottom of the dashboard.
private struct ConnectionFooter: View {
    let connection: PoolStore.Connection
    let lastUpdate: Date?

    var body: some View {
        Label(text, systemImage: symbol)
            .font(.footnote)
            .foregroundStyle(.white.opacity(0.6))
            .frame(maxWidth: .infinity)
            .padding(.top, 8)
    }

    private var symbol: String {
        switch connection {
        case .connected: "checkmark.circle"
        case .demo: "info.circle"
        case .connecting: "arrow.triangle.2.circlepath"
        case .accessDenied, .disconnected: "wifi.exclamationmark"
        }
    }

    private var text: String {
        let updated = lastUpdate.map { " · aktualisiert \($0.formatted(date: .omitted, time: .shortened))" } ?? ""
        switch connection {
        case .connected: return "Verbunden" + updated
        case .demo: return "Demodaten"
        case .connecting: return "Verbinde …" + updated
        case .accessDenied: return "Zugriff verweigert"
        case .disconnected: return "Keine Verbindung, neuer Versuch …" + updated
        }
    }
}

#Preview("Winter") {
    DashboardView().environment(PoolStore(mode: .demo(.winter)))
}

#Preview("Sommer") {
    DashboardView().environment(PoolStore(mode: .demo(.summer)))
}

#Preview("Meldungen") {
    DashboardView().environment(PoolStore(mode: .demo(.messages)))
}
