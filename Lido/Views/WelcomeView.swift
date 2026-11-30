import SwiftUI
import OspaKit

/// First launch without a controller address (draft B of the user, 2026-11-30): a welcome page like Apple's own apps,
/// then `ControllerSetupView`, which searches the controller in the local network or takes an address by hand.
/// "Demo ansehen" shows the demo data without a controller (also for App Review).
struct WelcomeView: View {
    @Environment(PoolStore.self) private var store
    @State private var showsSetup = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 32) {
                    VStack(spacing: 16) {
                        Image("WelcomeIcon")
                            .resizable()
                            .frame(width: 88, height: 88)
                            .accessibilityHidden(true)
                        Text("Willkommen bei Lido")
                            .font(.largeTitle.bold())
                            .multilineTextAlignment(.center)
                    }
                    VStack(alignment: .leading, spacing: 22) {
                        FeatureRow(symbol: "thermometer.and.liquid.waves", title: Text("Wasserwerte auf einen Blick"),
                                   detail: Text("Temperatur, pH, Chlor und Redox, dazu Meldungen der Steuerung."))
                        FeatureRow(symbol: "lightbulb.max.fill", title: Text("Licht, Pumpe und Abdeckung"),
                                   detail: Text("Licht und Farben, Filterpumpe und Abdeckung direkt steuern."))
                        FeatureRow(symbol: "wifi", title: Text("Nur im eigenen WLAN"),
                                   detail: Text("Ohne Cloud und ohne Konto: Lido spricht direkt mit deiner Steuerung."))
                    }
                }
                .padding(.horizontal, 32)
                .padding(.top, 48)
                .padding(.bottom, 24)
                .frame(maxWidth: 520)
                .frame(maxWidth: .infinity)
            }
            .scrollBounceBehavior(.basedOnSize)
            .safeAreaInset(edge: .bottom) {
                VStack(spacing: 14) {
                    Text(verbatim: Self.unbreakableProductName(
                        String(localized: "Lido ist eine inoffizielle App für Pools mit Ospa-CompactControl Web S und gehört nicht zu Ospa.")))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                    Button {
                        showsSetup = true
                    } label: {
                        Text("Steuerung einrichten")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 6)
                    }
                    .buttonStyle(.glassProminent)
                    .controlSize(.large)
                    Button("Demo ansehen") {
                        store.setMode(.demo(.summer))
                    }
                    .buttonStyle(.borderless)
                    .foregroundStyle(.primary)
                    .padding(.vertical, 4)
                }
                .padding(.horizontal, 32)
                .padding(.bottom, 16)
                .frame(maxWidth: 520)
            }
            .background(PoolBackground())
            .navigationDestination(isPresented: $showsSetup) { ControllerSetupView() }
            #if DEBUG
            // Screenshots without XCUITest: `-openSetup` opens the setup page right away.
            .onAppear { if UserDefaults.standard.bool(forKey: "openSetup") { showsSetup = true } }
            #endif
            #if os(iOS)
            .toolbarVisibility(.hidden, for: .navigationBar)
            #endif
        }
        .preferredColorScheme(.dark)
    }
}

extension WelcomeView {
    /// Keeps the product name on one line: "Ospa-" at the end of a line and "CompactControl Web S" on the next looked
    /// broken (user request). Non-breaking hyphen and spaces at display time, so the translations stay as they are.
    /// The last word stays with the one before, so "Ospa." does not stand alone on the last line.
    static func unbreakableProductName(_ text: String) -> String {
        var result = text.replacingOccurrences(of: "Ospa-CompactControl", with: "Ospa\u{2011}CompactControl")
            .replacingOccurrences(of: "Web S", with: "Web\u{00A0}S")
        if let lastSpace = result.lastIndex(of: " ") {
            result.replaceSubrange(lastSpace...lastSpace, with: "\u{00A0}")
        }
        return result
    }
}

private struct FeatureRow: View {
    let symbol: String
    let title: Text
    let detail: Text

    var body: some View {
        HStack(alignment: .top, spacing: 16) {
            Image(systemName: symbol)
                .font(.title2)
                .foregroundStyle(LidoStyle.water.mix(with: .white, by: 0.35))
                .frame(width: 36)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                title.font(.headline)
                detail.font(.subheadline).foregroundStyle(.secondary)
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }
}

/// Searches the controller in the local network (`ControllerDiscovery`, connects only, sends nothing) and lists what
/// it finds. If the search finds nothing, the address can be entered by hand; it is checked the same way.
struct ControllerSetupView: View {
    @Environment(PoolStore.self) private var store
    @AppStorage(AppSettings.hostKey) private var savedHost = ""
    @State private var found: [String] = []
    @State private var searching = false
    /// Changing it starts a new search.
    @State private var searchRun = 0
    @State private var manualHost = ""
    @State private var checking = false
    @State private var manualError = false
    @State private var password = ""

    var body: some View {
        Form {
            Section {
                ForEach(found, id: \.self) { host in
                    Button {
                        use(host)
                    } label: {
                        HStack {
                            Image(systemName: "dot.radiowaves.left.and.right")
                                .foregroundStyle(LidoStyle.water.mix(with: .white, by: 0.35))
                            VStack(alignment: .leading) {
                                Text("Ospa-Steuerung")
                                Text(verbatim: host).font(.subheadline).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Image(systemName: "chevron.right").foregroundStyle(.tertiary)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("foundController")
                }
                if searching {
                    HStack(spacing: 10) {
                        ProgressView().controlSize(.small)
                        Text("Suche im WLAN …").foregroundStyle(.secondary)
                    }
                } else {
                    if found.isEmpty {
                        Text("Keine Steuerung gefunden.").foregroundStyle(.secondary)
                    }
                    Button("Erneut suchen") { searchRun += 1 }
                }
            } header: {
                Text("Im WLAN gefunden")
            } footer: {
                Text("Lido prüft, welches Gerät in deinem WLAN wie eine Ospa-Steuerung antwortet. Dabei wird nichts gesendet.")
            }

            Section {
                TextField("IP-Adresse", text: $manualHost, prompt: Text(verbatim: "192.168.1.50"))
                    .autocorrectionDisabled()
                    #if os(iOS)
                    .keyboardType(.numbersAndPunctuation)
                    .textInputAutocapitalization(.never)
                    #endif
                    .onSubmit(checkManualHost)
                    .accessibilityIdentifier("manualHost")
                    .onChange(of: manualHost) { manualError = false }
                Button(action: checkManualHost) {
                    HStack(spacing: 10) {
                        Text("Verbinden")
                        if checking { ProgressView().controlSize(.small) }
                    }
                }
                .disabled(trimmedManualHost.isEmpty || checking)
                if manualError {
                    Label("Unter dieser Adresse antwortet keine Ospa-Steuerung.", systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                }
            } header: {
                Text("Von Hand eingeben")
            } footer: {
                Text("Die IP-Adresse steht in der Geräteliste deines Routers oder in den Netzwerkeinstellungen der Steuerung.")
            }

            Section {
                SecureField("Passwort (optional)", text: $password)
                    .textContentType(.password)
            } footer: {
                Text("Nur nötig, wenn an der Steuerung ein Passwort gesetzt ist. Es wird in der Keychain gespeichert.")
            }
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
        .background(PoolBackground())
        .navigationTitle("Steuerung einrichten")
        .task(id: searchRun) { await search() }
    }

    private var trimmedManualHost: String { manualHost.trimmingCharacters(in: .whitespaces) }

    private func search() async {
        found = []
        searching = true
        for await host in ControllerDiscovery.scan() where !found.contains(host) {
            found.append(host)
        }
        if !Task.isCancelled { searching = false }
    }

    private func checkManualHost() {
        let host = trimmedManualHost
        guard !host.isEmpty, !checking else { return }
        checking = true
        manualError = false
        Task {
            let isController = await ControllerDiscovery.isController(host: host)
            checking = false
            if isController { use(host) } else { manualError = true }
        }
    }

    /// Saves the address (and password) and switches to the dashboard.
    private func use(_ host: String) {
        Keychain.setControllerPassword(password)
        savedHost = host
        store.setMode(.live(host: host))
        store.start()
    }
}
