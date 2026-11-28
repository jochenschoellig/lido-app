import SwiftUI
import OspaKit

/// Main screen: status summary (filter, refill, heating, messages), messages banner and tiles for water and controls.
struct DashboardView: View {
    @Environment(PoolStore.self) private var store
    @State private var showsSettings = false
    @State private var showsTargetTemperature = false
    /// True while the temperature card is on screen, including its closing animation.
    @State private var temperatureCardVisible = false
    /// The tapped temperature tile (or winter card) in global coordinates; the card grows out of it.
    @State private var temperatureSourceFrame = CGRect.zero
    @State private var showsLight = false
    /// True while the light card is on screen, including its closing animation.
    @State private var lightCardVisible = false
    @State private var lightSourceFrame = CGRect.zero
    @State private var showsCover = false
    @State private var coverCardVisible = false
    @State private var coverSourceFrame = CGRect.zero
    /// The light tile is pressed (it shrinks a little, like in Apple Home).
    @State private var lightTilePressed = false
    /// The tiles' area in global coordinates (below the title bar, inside the safe area); the card is centered in it.
    @State private var tileArea = CGRect.zero
    /// False until the first state has been shown. The switch from the "Verbinde …" placeholder to the
    /// tiles must not be animated, otherwise the footer slides in after launch.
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
                    // While connected the tiles say enough (user request): no footer.
                    if store.connection != .connected {
                        ConnectionFooter(connection: store.connection, lastUpdate: store.lastUpdate)
                    }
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
                // Behind the open temperature card, nothing else can be tapped until it has fully closed.
                .allowsHitTesting(!anyCardVisible)
                .animation(showedFirstState ? .smooth : nil, value: state)
                .onChange(of: store.hasState, initial: true) { _, hasState in
                    // Enable animations only after the first state was rendered without one.
                    if hasState { DispatchQueue.main.async { showedFirstState = true } } else { showedFirstState = false }
                }
            }
            .background { PoolBackground() }
            // The scroll view's frame already leaves out the title bar and the safe area (on the iPhone Duo's
            // outer display also the column with the clock and the settings button).
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { tileArea = $0 }
            .navigationTitle("Pool")
            #if os(iOS)
            .toolbarTitleDisplayMode(.inlineLarge)
            .toolbarColorScheme(.dark, for: .navigationBar)
            #endif
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button("Einstellungen", systemImage: "gearshape") { showsSettings = true }
                        .disabled(anyCardVisible)
                }
            }
            .sheet(isPresented: $showsSettings) {
                SettingsView()
            }
        }
        #if DEBUG
        .task {
            // Screenshots where XCUITest cannot tap (iPhone Duo outer display): open the temperature card on launch.
            let arguments = CommandLine.arguments
            guard arguments.contains("-openTargetTemperature") || arguments.contains("-openLight")
                    || arguments.contains("-openCover") else { return }
            try? await Task.sleep(for: .seconds(1.5))
            if arguments.contains("-openLight") { showsLight = true }
            else if arguments.contains("-openCover") { showsCover = true }
            else { showsTargetTemperature = true }
        }
        #endif
        #if os(iOS)
        .targetTemperatureOverlay(isPresented: $showsTargetTemperature, isVisible: $temperatureCardVisible,
                                  initial: state.targetTemperature ?? 28, sourceFrame: temperatureSourceFrame, area: tileArea) {
            temperatureSource
        }
        .tileZoomOverlay(isPresented: $showsLight, isVisible: $lightCardVisible, sourceFrame: lightSourceFrame,
                         area: tileArea) {
            lightTileFace
        } card: {
            LightView(initialDimmer: state.lightDimmer) { showsLight = false }
        }
        .tileZoomOverlay(isPresented: $showsCover, isVisible: $coverCardVisible, sourceFrame: coverSourceFrame,
                         area: tileArea) {
            coverTileFace
        } card: {
            CoverView { showsCover = false }
        }
        #endif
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

        // No GlassEffectContainer around the tiles: inside one, the glass ignores `scaleEffect`, so a pressed tile
        // shrank its content and bright fill but not its glass (double edge, user report).
        VStack(spacing: OspaStyle.spacing) {
            if !state.waterValuesValid {
                // In winter, this card is the way to the target temperature.
                temperatureButton(id: "card.waterValuesPaused") { temperatureSource }
            }
            LazyVGrid(columns: columns, spacing: OspaStyle.spacing) {
                if state.waterValuesValid { waterTiles }
                controlTiles
            }
        }
    }

    @ViewBuilder private var waterTiles: some View {
        temperatureButton(id: "tile.temperature") { temperatureSource }
        MeasurementTile(title: "pH", value: format(state.pH, 2), unit: "",
                        target: state.pHTarget.map { $0.formatted(digits: 2) },
                        systemImage: "testtube.2")
        MeasurementTile(title: "Chlor", value: format(state.chlorine, 2), unit: "mg/l",
                        target: state.chlorineTarget.map { $0.formatted(digits: 2) },
                        systemImage: "bubbles.and.sparkles.fill")
        MeasurementTile(title: "Redox", value: format(state.redox, 0), unit: "mV",
                        target: state.redoxControlActive ? state.redoxTarget.map { $0.formatted(digits: 0) } : nil,
                        systemImage: "bolt.fill")
    }

    /// Order requested by the user: filter pump, cover, light.
    @ViewBuilder private var controlTiles: some View {
        TimelineView(.everyMinute) { context in
            AccessoryTile(title: "Filterpumpe", status: filterStatus(at: context.date, short: true),
                          systemImage: state.filterRunning ? "fanblades.fill" : "fanblades.slash.fill",
                          isActive: state.filterRunning, activeTint: OspaStyle.water,
                          symbolAnimates: state.filterRunning,
                          accessibilityStatus: fullFilterStatus(at: context.date))
        }
        if state.hasCover {
            coverTile
        }
        if state.hasLight {
            lightTile
        }
    }

    /// Tapping opens `TargetTemperatureView` (growing out of the tile on iOS, popover on the Mac).
    /// The tile that opens the target temperature: the temperature tile, or the winter card while the water
    /// values are invalid. Also drawn by the overlay, which grows a copy of it into the card.
    @ViewBuilder private var temperatureSource: some View {
        if state.waterValuesValid {
            MeasurementTile(title: "Temperatur", value: format(state.waterTemperature, 1), unit: "°C",
                            target: state.targetTemperature.map { $0.formatted(digits: 1) },
                            systemImage: "thermometer.and.liquid.waves")
        } else {
            WaterValuesPausedCard(targetTemperature: state.targetTemperature.map { $0.formatted(digits: 1) })
        }
    }

    private var anyCardVisible: Bool { temperatureCardVisible || lightCardVisible || coverCardVisible }

    /// Bright while the pool is open or the cover moves (like an open shade in Apple Home).
    private var coverTileFace: some View {
        let position = state.cover.position
        return AccessoryTile(title: "Abdeckung", status: coverStatus,
                             systemImage: position == .open || position == .opening ? "window.shade.open"
                                                                                    : "window.shade.closed",
                             isActive: position != .closed, activeTint: position == .opening || position == .closing
                                                                        ? .orange : OspaStyle.water)
    }

    /// Tapping opens `CoverView` (growing out of the tile on iOS, popover on the Mac). Never a direct action.
    private var coverTile: some View {
        Button { showsCover = true } label: {
            coverTileFace.contentShape(.rect(cornerRadius: OspaStyle.tileCornerRadius))
        }
        .buttonStyle(.plain)
        .accessibilityHint("Zeigt die Abdeckung")
        .accessibilityIdentifier("tile.cover")
        #if os(iOS)
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { coverSourceFrame = $0 }
        #endif
        #if os(macOS)
        .coverPopover(isPresented: $showsCover)
        #endif
    }

    /// The light tile as drawn, also used by the overlay for the copy that grows into the card.
    private var lightTileFace: some View {
        // The icon circle shows the selected scene's color (user request), the color change scene as a rainbow.
        let scene = state.lightScenes.first { $0.number == store.displayedLightScene }
        return AccessoryTile(title: "Licht", status: lightTileText,
                             systemImage: store.displayedLightOn ? "lightbulb.max.fill" : "lightbulb.slash.fill",
                             isActive: store.displayedLightOn, activeTint: .yellow, activeFill: scene?.fill,
                             activeSymbolColor: scene?.isLight == true ? .black.opacity(0.7) : .white,
                             interactive: false,
                             statusSymbol: lightStatus.hasPrefix("Nicht") || scene?.colorChange != true ? nil : scene?.speedSymbol,
                             accessibilityStatus: lightStatus)
    }

    /// A short tap on the whole tile switches the light, a long press opens its card with the colors
    /// (user request, differs from Apple Home where tapping the name opens the controls).
    private var lightTile: some View {
        lightTileFace
            .contentShape(.rect(cornerRadius: OspaStyle.tileCornerRadius))
            .scaleEffect(lightTilePressed ? 0.95 : 1)
            .animation(.snappy(duration: 0.2), value: lightTilePressed)
            .onTapGesture {
                store.clearLightErrors()
                withAnimation(.smooth(duration: 0.25)) { store.setLight(!store.displayedLightOn) }
            }
            .onLongPressGesture(minimumDuration: 0.4) {
                showsLight = true
            } onPressingChanged: { pressing in
                lightTilePressed = pressing
            }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isButton)
            .accessibilityHint("Tippen schaltet das Licht, lange drücken zeigt die Farben")
            .accessibilityAction { store.setLight(!store.displayedLightOn) }
            .accessibilityAction(named: "Farben") { showsLight = true }
            .accessibilityIdentifier("tile.light")
            #if os(iOS)
            .sensoryFeedback(.impact(weight: .medium), trigger: showsLight) { _, shows in shows }
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { lightSourceFrame = $0 }
            #endif
            #if os(macOS)
            .lightPopover(isPresented: $showsLight, initialDimmer: state.lightDimmer)
            #endif
    }

    private func temperatureButton(id: String, @ViewBuilder label: () -> some View) -> some View {
        // The whole tile is tappable, not only its text and symbol.
        Button { showsTargetTemperature = true } label: {
            label().contentShape(.rect(cornerRadius: OspaStyle.tileCornerRadius))
        }
            .buttonStyle(.plain)
            .accessibilityHint("Solltemperatur ändern")
            .accessibilityIdentifier(id)
            #if os(iOS)
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { temperatureSourceFrame = $0 }
            #endif
            #if os(macOS)
            .targetTemperaturePopover(isPresented: $showsTargetTemperature, initial: state.targetTemperature ?? 28)
            #endif
    }

    private func format(_ value: Double?, _ digits: Int) -> String {
        value.map { $0.formatted(digits: digits) } ?? "–"
    }

    /// Status including the timer program, e.g. "Läuft bis 16:00" or "Aus · Start 12:00". `short` leaves out
    /// "Läuft"/"Aus"/"an"/"aus" for the tile, whose brightness already shows that (user request): "bis 16:00".
    private func filterStatus(at date: Date, short: Bool = false) -> String {
        let full = fullFilterStatus(at: date)
        guard short else { return full }
        for prefix in ["Läuft ", "Aus · ", "Vorübergehend aus", "Vorübergehend an"] where full.hasPrefix(prefix) {
            let rest = String(full.dropFirst(prefix.count))
            if prefix.hasPrefix("Vorübergehend") { return "Vorübergehend" + rest }
            return rest
        }
        return full
    }

    private func fullFilterStatus(at date: Date) -> String {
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

    /// "An · Gelb", "An · 70 %" or "Aus". Shows the switch command's target at once (see `displayedLightOn`).
    private var lightStatus: String {
        if store.lightWriteError != nil { return "Nicht übernommen" }
        guard store.displayedLightOn else { return "Aus" }
        if state.lightDimmerAvailable { return "An · \(state.lightDimmer) %" }
        if let scene = state.lightScenes.first(where: { $0.number == store.displayedLightScene }) {
            return "An · \(scene.colorName)"
        }
        return "An"
    }

    /// The visible status without "An"/"Aus", the tile's brightness already shows that (user request):
    /// "Gelb" or "Farbwechsel" (with the speed gauge), even while the light is off; without DMX "70 %" or "Aus".
    private var lightTileText: String {
        if store.lightWriteError != nil { return "Nicht übernommen" }
        if state.lightDimmerAvailable { return store.displayedLightOn ? "\(state.lightDimmer) %" : "Aus" }
        if let scene = state.lightScenes.first(where: { $0.number == store.displayedLightScene }) { return scene.colorName }
        return store.displayedLightOn ? "An" : "Aus"
    }

    private var coverStatus: String {
        let cover = state.cover
        switch cover.position {
        case .opening: return "Öffnet …"
        case .closing: return "Schließt …"
        case .open: return "Offen"
        case .closed: return "Geschlossen"
        case .between: return "Gestoppt"
        }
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

/// Small connection line at the bottom of the dashboard, hidden while connected.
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
        // The controller only sends changes, so while connected everything shown is current: no time.
        let stand = lastUpdate.map { " · Stand \($0.formatted(date: .omitted, time: .shortened))" } ?? ""
        switch connection {
        case .connected: return "Verbunden"
        case .demo: return "Demodaten"
        case .connecting: return "Verbinde …" + stand
        case .accessDenied: return "Zugriff verweigert"
        case .disconnected: return "Keine Verbindung, neuer Versuch …" + stand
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
