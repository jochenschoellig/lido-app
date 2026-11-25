import SwiftUI
import OspaKit

/// Main screen: status summary (filter, refill, heating, messages), messages banner and tiles for water and controls.
struct DashboardView: View {
    @Environment(PoolStore.self) private var store
    @State private var showsSettings = false

    private var state: PoolState { store.state }
    private let columns = [GridItem(.adaptive(minimum: OspaStyle.tileMinWidth), spacing: OspaStyle.spacing)]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    StatusSummary(state: state)

                    if !state.activeMessages.isEmpty {
                        MessagesBanner(messages: state.activeMessages)
                    }

                    if !state.waterValuesValid {
                        section("Wasser", grid: false) {
                            WaterValuesPausedCard(targetTemperature: state.targetTemperature.map { $0.formatted(digits: 1) })
                        }
                    } else {
                        section("Wasser") { waterTiles }
                    }
                    section("Steuerung") { controlTiles }

                    DemoFooter(lastUpdate: store.lastUpdate)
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
                .animation(.smooth, value: state)
            }
            .background { PoolBackground() }
            .environment(\.colorScheme, .dark)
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
    }

    private func section(_ title: String, grid: Bool = true, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(.title3.weight(.semibold))
                .foregroundStyle(.white)
                .accessibilityAddTraits(.isHeader)
            GlassEffectContainer(spacing: OspaStyle.spacing) {
                if grid {
                    LazyVGrid(columns: columns, spacing: OspaStyle.spacing) {
                        content()
                    }
                } else {
                    content()
                }
            }
        }
    }

    @ViewBuilder private var waterTiles: some View {
        MeasurementTile(title: "Temperatur", value: format(state.waterTemperature, 1), unit: "°C",
                        target: state.targetTemperature.map { $0.formatted(digits: 1) },
                        systemImage: "thermometer.and.liquid.waves")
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
        AccessoryTile(title: "Filterpumpe", status: filterStatus,
                      systemImage: state.filterRunning ? "fanblades.fill" : "fanblades.slash.fill",
                      isActive: state.filterRunning, activeTint: OspaStyle.water,
                      symbolAnimates: state.filterRunning)
        if state.hasCover {
            AccessoryTile(title: "Abdeckung", status: coverStatus,
                          systemImage: state.cover.isOpen ? "window.shade.open" : "window.shade.closed",
                          isActive: state.cover.isMoving, activeTint: .orange)
        }
        if state.hasLight {
            AccessoryTile(title: "Licht", status: lightStatus, systemImage: state.lightOn ? "lightbulb.max.fill" : "lightbulb.fill",
                          isActive: state.lightOn, activeTint: .yellow)
        }
    }

    private func format(_ value: Double?, _ digits: Int) -> String {
        value.map { $0.formatted(digits: digits) } ?? "–"
    }

    private var filterStatus: String {
        switch state.filterOverride {
        case .temporarilyOn: "Vorübergehend an"
        case .temporarilyOff: "Vorübergehend aus"
        case .none: state.filterRunning ? (state.halfLoad ? "Läuft, Halblast" : "Läuft") : "Aus"
        }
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

    var body: some View {
        GlassEffectContainer(spacing: 8) {
            FlowLayout(spacing: 8, lineSpacing: 8) {
                chip(state.filterRunning ? "Filter läuft" : "Filter aus",
                     state.filterRunning ? "fanblades.fill" : "fanblades.slash.fill")
                if state.freshWaterRefilling { chip("Nachspeisung", "spigot.fill") }
                if state.heatingOn { chip("Heizt", "flame.fill") }
                if state.activeMessages.isEmpty { chip("Keine Meldungen", "checkmark.circle.fill") }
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

private struct DemoFooter: View {
    let lastUpdate: Date

    var body: some View {
        Label("Demodaten, noch keine Verbindung zur Steuerung", systemImage: "info.circle")
            .font(.footnote)
            .foregroundStyle(.white.opacity(0.6))
            .frame(maxWidth: .infinity)
            .padding(.top, 8)
    }
}

#Preview("Winter") {
    DashboardView().environment(PoolStore(demoScenario: .winter))
}

#Preview("Sommer") {
    DashboardView().environment(PoolStore(demoScenario: .summer))
}

#Preview("Meldungen") {
    DashboardView().environment(PoolStore(demoScenario: .messages))
}
