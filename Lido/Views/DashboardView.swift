import SwiftUI
import OspaKit

/// Main screen: status summary (filter, refill, heating, messages), messages banner and tiles for water and controls.
struct DashboardView: View {
    /// Debug only: `-hideFooter YES` hides the footer ("Demodaten") for App Store screenshots.
    #if DEBUG
    private static let hidesFooter = UserDefaults.standard.bool(forKey: "hideFooter")
    #else
    private static let hidesFooter = false
    #endif

    @Environment(PoolStore.self) private var store
    @State private var showsSettings = false
    @State private var showsTargetTemperature = false
    /// While a card is open, the dashboard keeps its layout: switching the pump changes the chips (heating,
    /// settling), the winter card and possibly the messages, the tiles moved and the Mac popover attached to the
    /// filter pump tile moved with them (user report, 2026-11-30). Holds the layout until all cards are closed;
    /// the tiles' values still update.
    @State private var heldLayout: DashboardLayout?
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
    @State private var showsFilter = false
    @State private var filterCardVisible = false
    @State private var filterSourceFrame = CGRect.zero
    /// The light tile is pressed (it shrinks a little, like in Apple Home).
    @State private var lightTilePressed = false
    /// The tiles' area in global coordinates (below the title bar, inside the safe area); the card is centered in it.
    @State private var tileArea = CGRect.zero
    /// False until the first state has been shown. The switch from the "Verbinde …" placeholder to the
    /// tiles must not be animated, otherwise the footer slides in after launch.
    @State private var showedFirstState = false

    private var state: PoolState { store.state }
    #if os(iOS)
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    #endif

    /// Columns of the tile grid and the tile size (user request, 2026-12-03): in landscape four tiles per row, so
    /// the four water values fill one row; in portrait at most three. Narrow screens get fewer (iPhone two, the
    /// smallest Mac window one), never narrower than `tileMinWidth`. The tiles grow with the column width on
    /// iPhone and iPad (not with compact height, e.g. an iPhone in landscape); on the Mac the titles must not be
    /// larger than the window title, so they stay at their size there.
    private var tileGrid: (columns: Int, scale: CGFloat) {
        let spacing = LidoStyle.spacing
        let available = min(tileArea.width, LidoStyle.dashboardMaxWidth) - 2 * LidoStyle.dashboardPadding
        guard available > 0 else { return (2, 1) }
        let maxColumns = tileArea.width > tileArea.height ? 4 : 3
        let columns = min(maxColumns, max(1, Int((available + spacing) / (LidoStyle.tileMinWidth + spacing))))
        #if os(iOS)
        guard verticalSizeClass == .regular else { return (columns, 1) }
        let columnWidth = (available - CGFloat(columns - 1) * spacing) / CGFloat(columns)
        return (columns, min(max(columnWidth / LidoStyle.tileReferenceWidth, 1), LidoStyle.maxTileScale))
        #else
        return (columns, 1)
        #endif
    }
    private var tileScale: CGFloat { tileGrid.scale }
    private var columns: [GridItem] {
        Array(repeating: GridItem(.flexible(), spacing: LidoStyle.spacing * tileScale), count: tileGrid.columns)
    }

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
                    if store.connection != .connected, !Self.hidesFooter {
                        ConnectionFooter(connection: store.connection, lastUpdate: store.lastUpdate)
                    }
                }
                .padding(.horizontal, LidoStyle.dashboardPadding)
                #if os(macOS)
                .padding(.top, 20)
                #else
                .padding(.top, 12)
                #endif
                .padding(.bottom, 32)
                .frame(maxWidth: LidoStyle.dashboardMaxWidth)
                .frame(maxWidth: .infinity)
                // Behind the open temperature card, nothing else can be tapped until it has fully closed.
                .allowsHitTesting(!anyCardVisible)
                .environment(\.tilesReactToTouches, !anyCardVisible)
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
            #if os(macOS)
            // App Store screenshots: an active window (tinted glass, colored traffic lights). Activating later from
            // outside would close the popover.
            if arguments.contains("-activate") { NSApp.activate(ignoringOtherApps: true) }
            #endif
            guard arguments.contains("-openTargetTemperature") || arguments.contains("-openLight")
                    || arguments.contains("-openCover") || arguments.contains("-openFilter") else { return }
            try? await Task.sleep(for: .seconds(1.5))
            if arguments.contains("-openLight") { showsLight = true }
            else if arguments.contains("-openCover") { showsCover = true }
            else if arguments.contains("-openFilter") { showsFilter = true }
            else { showsTargetTemperature = true }
            #if os(macOS)
            if arguments.contains("-activate") {
                try? await Task.sleep(for: .seconds(1))
                NSApp.activate(ignoringOtherApps: true)
            }
            #endif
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
        .tileZoomOverlay(isPresented: $showsFilter, isVisible: $filterCardVisible, sourceFrame: filterSourceFrame,
                         area: tileArea) {
            filterTileFace(at: .now)
        } card: {
            FilterPumpView(initialMode: state.filterMode) { showsFilter = false }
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
        // Outermost, so the tile copies that the cards grow out of have the same size as the tiles.
        .environment(\.tileScale, tileScale)
        // Held from the moment a card opens: holding it only when the layout changed was one frame late, the
        // tiles moved for that frame and the Mac popover jumped about 200 pt and slid back (measured 2026-11-30).
        .onChange(of: anyCardOpen) { _, open in
            if open {
                heldLayout = liveLayout
            } else if heldLayout != nil {
                withAnimation(.smooth) { heldLayout = nil }
            }
        }
    }

    /// No section headings (user request): water values and controls share one grid of equally sized tiles.
    @ViewBuilder private var content: some View {
        if !layout.chips.isEmpty {
            StatusSummary(chips: layout.chips)
        }

        if !layout.messages.isEmpty {
            MessagesBanner(messages: layout.messages)
        }

        // No GlassEffectContainer around the tiles: inside one, the glass ignores `scaleEffect`, so a pressed tile
        // shrank its content and bright fill but not its glass (double edge, user report).
        VStack(spacing: LidoStyle.spacing * tileScale) {
            if !waterTilesShown {
                // In winter, this card is the way to the target temperature.
                temperatureButton(id: "card.waterValuesPaused") { temperatureSource }
            }
            // Two grids with the same columns: the control tiles always start a new row (user request).
            if waterTilesShown {
                LazyVGrid(columns: columns, spacing: LidoStyle.spacing * tileScale) { waterTiles }
            }
            LazyVGrid(columns: columns, spacing: LidoStyle.spacing * tileScale) { controlTiles }
        }
    }

    @ViewBuilder private var waterTiles: some View {
        temperatureButton(id: "tile.temperature") { temperatureSource }
        MeasurementTile(title: String(localized: "pH"), value: format(state.pH, 2), unit: "",
                        target: state.pHTarget.map { $0.formatted(digits: 2) },
                        systemImage: "testtube.2")
        MeasurementTile(title: String(localized: "Chlor"), value: format(state.chlorine, 2), unit: "mg/l",
                        target: state.chlorineTarget.map { $0.formatted(digits: 2) },
                        systemImage: "bubbles.and.sparkles.fill")
        MeasurementTile(title: String(localized: "Redox"), value: format(state.redox, 0), unit: "mV",
                        target: state.redoxControlActive ? state.redoxTarget.map { $0.formatted(digits: 0) } : nil,
                        systemImage: "bolt.fill")
    }

    /// Order requested by the user: filter pump, cover, light.
    @ViewBuilder private var controlTiles: some View {
        filterTile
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
        if waterTilesShown {
            MeasurementTile(title: String(localized: "Temperatur"), value: format(state.waterTemperature, 1), unit: "°C",
                            target: state.targetTemperature.map { $0.formatted(digits: 1) },
                            systemImage: "thermometer.and.liquid.waves")
        } else {
            WaterValuesPausedCard(targetTemperature: state.targetTemperature.map { $0.formatted(digits: 1) },
                                  backwash: layout.chips.contains(.backwash))
        }
    }

    /// What decides the dashboard's layout, from the current state.
    private var liveLayout: DashboardLayout {
        var chips: [StatusSummary.Chip] = []
        // Only active states, per user request (the filter pump has its own tile).
        if store.backwashRunning { chips.append(.backwash) }
        if store.valuesSettling { chips.append(.settling) }
        if state.freshWaterRefilling { chips.append(.refilling) }
        if state.heatingOn { chips.append(.heating) }
        return DashboardLayout(waterTiles: state.waterValuesValid, chips: chips, messages: state.activeMessages)
    }

    /// The layout shown: held while a card is open (see `heldLayout`).
    private var layout: DashboardLayout { heldLayout ?? liveLayout }

    /// The four water tiles, or the winter card instead.
    private var waterTilesShown: Bool { layout.waterTiles }

    /// A card is open or still closing; on the Mac also an open popover.
    private var anyCardOpen: Bool {
        anyCardVisible || showsTargetTemperature || showsLight || showsCover || showsFilter
    }

    private var anyCardVisible: Bool {
        temperatureCardVisible || lightCardVisible || coverCardVisible || filterCardVisible
    }

    private func filterTileFace(at date: Date) -> some View {
        AccessoryTile(title: String(localized: "Filterpumpe"), status: FilterText.tile(state, at: date),
                      systemImage: state.filterRunning ? "fanblades.fill" : "fanblades.slash.fill",
                      isActive: state.filterRunning, activeTint: LidoStyle.water,
                      symbolAnimates: state.filterRunning,
                      accessibilityStatus: FilterText.full(state, at: date))
    }

    /// Tapping opens `FilterPumpView` (growing out of the tile on iOS, popover on the Mac).
    private var filterTile: some View {
        Button { showsFilter = true } label: {
            TimelineView(.everyMinute) { context in
                filterTileFace(at: context.date)
            }
            .contentShape(.rect(cornerRadius: LidoStyle.tileCornerRadius))
        }
        .buttonStyle(.plain)
        .accessibilityHint("Filterpumpe schalten")
        .accessibilityIdentifier("tile.filter")
        #if os(iOS)
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { filterSourceFrame = $0 }
        #endif
        #if os(macOS)
        .filterPopover(isPresented: $showsFilter, initialMode: state.filterMode)
        #endif
    }

    /// Bright unless closed, red while it probably moves (user request; until the estimated travel time
    /// `PoolStore.coverTravel` has passed). See `CoverSituation`. An unknown state looks like an open cover
    /// (`window.shade.open`, bright), as the user chose on 2026-11-30.
    private var coverTileFace: some View {
        let situation = CoverSituation(press: store.coverPress, move: store.coverMove, cover: state.cover, travel: store.coverTravelSeconds)
        let closedSymbol: Bool = if case .closing = situation { true } else { situation.isClosed }
        return AccessoryTile(title: String(localized: "Abdeckung"),
                             status: CoverText.tile(situation),
                             systemImage: closedSymbol ? "window.shade.closed" : "window.shade.open",
                             isActive: !situation.isClosed,
                             activeTint: situation.isMoving ? .red : LidoStyle.water)
    }

    /// Tapping opens `CoverView` (growing out of the tile on iOS, popover on the Mac). Never a direct action.
    private var coverTile: some View {
        Button { showsCover = true } label: {
            coverTileFace.contentShape(.rect(cornerRadius: LidoStyle.tileCornerRadius))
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
        return AccessoryTile(title: String(localized: "Licht"), status: lightTileText,
                             systemImage: store.displayedLightOn ? "lightbulb.max.fill" : "lightbulb.slash.fill",
                             isActive: store.displayedLightOn, activeTint: .yellow, activeFill: scene?.fill,
                             activeSymbolColor: scene?.isLight == true ? .black.opacity(0.7) : .white,
                             interactive: false,
                             statusSymbol: store.lightWriteError != nil || scene?.colorChange != true ? nil : scene?.speedSymbol,
                             accessibilityStatus: lightStatus)
    }

    /// A short tap on the whole tile switches the light, a long press opens its card with the colors
    /// (user request, differs from Apple Home where tapping the name opens the controls).
    private var lightTile: some View {
        lightTileFace
            .contentShape(.rect(cornerRadius: LidoStyle.tileCornerRadius))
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
            label().contentShape(.rect(cornerRadius: LidoStyle.tileCornerRadius))
        }
            .buttonStyle(.plain)
            .accessibilityHint("Solltemperatur ändern")
            .accessibilityIdentifier(id)
            #if os(iOS)
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { frame in
                // When the pump stops, the temperature tile is replaced by the winter card (or the other way round).
                // The leaving one may report its old frame last, and the card then grew out of the wrong place
                // (user report, 2026-11-29): only the one that is shown sets the source.
                if (id == "card.waterValuesPaused") == !waterTilesShown { temperatureSourceFrame = frame }
            }
            #endif
            #if os(macOS)
            .targetTemperaturePopover(isPresented: $showsTargetTemperature, initial: state.targetTemperature ?? 28)
            #endif
    }

    private func format(_ value: Double?, _ digits: Int) -> String {
        value.map { $0.formatted(digits: digits) } ?? "–"
    }

    /// "An · Gelb", "An · 70 %" or "Aus". Shows the switch command's target at once (see `displayedLightOn`).
    private var lightStatus: String {
        if store.lightWriteError != nil { return String(localized: "Nicht übernommen") }
        guard store.displayedLightOn else { return String(localized: "Aus") }
        if state.lightDimmerAvailable { return String(localized: "An · \(state.lightDimmer) %") }
        if let scene = state.lightScenes.first(where: { $0.number == store.displayedLightScene }) {
            return String(localized: "An · \(scene.colorName)")
        }
        return String(localized: "An")
    }

    /// The visible status without "An"/"Aus", the tile's brightness already shows that (user request):
    /// "Gelb" or "Farbwechsel" (with the speed gauge), even while the light is off; without DMX "70 %" or "Aus".
    private var lightTileText: String {
        if store.lightWriteError != nil { return String(localized: "Nicht übernommen") }
        if state.lightDimmerAvailable {
            return store.displayedLightOn ? state.lightDimmer.formatted(.percent) : String(localized: "Aus")
        }
        if let scene = state.lightScenes.first(where: { $0.number == store.displayedLightScene }) { return scene.colorName }
        return store.displayedLightOn ? String(localized: "An") : String(localized: "Aus")
    }
}

/// Short summary chips under the title, like the category buttons in the Home app.
private struct DashboardLayout: Equatable {
    var waterTiles: Bool
    var chips: [StatusSummary.Chip]
    var messages: [PoolMessage]
}

private struct StatusSummary: View {
    enum Chip: Equatable {
        case backwash, settling, refilling, heating
    }

    let chips: [Chip]

    var body: some View {
        GlassEffectContainer(spacing: 8) {
            FlowLayout(spacing: 8, lineSpacing: 8) {
                ForEach(chips, id: \.self) { chip in
                    switch chip {
                    case .backwash: self.chip("Rückspülung", "arrow.triangle.2.circlepath")
                    case .settling: self.chip("Werte stabilisieren sich …", "hourglass")
                    case .refilling: self.chip("Nachspeisung", "spigot.fill")
                    case .heating: self.chip("Heizt", "flame.fill")
                    }
                }
            }
        }
    }

    private func chip(_ text: LocalizedStringKey, _ systemImage: String) -> some View {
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
        .glassEffect(.regular.tint(.gray.opacity(0.6)), in: RoundedRectangle(cornerRadius: LidoStyle.tileCornerRadius, style: .continuous))
        .accessibilityElement(children: .combine)
    }

    private var title: String {
        connection == .accessDenied ? String(localized: "Zugriff verweigert") : String(localized: "Keine Verbindung zur Steuerung")
    }

    private var subtitle: String {
        let stand = lastUpdate.map { String(localized: "Stand \($0.formatted(date: .omitted, time: .shortened))") }
            ?? String(localized: "Stand unbekannt")
        if connection == .accessDenied { return String(localized: "Passwort in den Einstellungen prüfen · \(stand)") }
        return String(localized: "\(stand) · neuer Versuch läuft")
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
        let time = lastUpdate?.formatted(date: .omitted, time: .shortened)
        switch connection {
        case .connected: return String(localized: "Verbunden")
        case .demo: return String(localized: "Demodaten")
        case .connecting:
            return time.map { String(localized: "Verbinde … · Stand \($0)") } ?? String(localized: "Verbinde …")
        case .accessDenied: return String(localized: "Zugriff verweigert")
        case .disconnected:
            return time.map { String(localized: "Keine Verbindung, neuer Versuch … · Stand \($0)") }
                ?? String(localized: "Keine Verbindung, neuer Versuch …")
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
