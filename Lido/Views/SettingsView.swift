import SwiftUI

struct SettingsView: View {
    @Environment(PoolStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @AppStorage(AppSettings.hostKey) private var host = ""
    @AppStorage(AppSettings.coverTravelKey) private var coverTravel = AppSettings.defaultCoverTravel
    /// The travel time while it is being typed; applied (and limited to 10–600 s) only when the field loses focus or
    /// the settings close, otherwise typing "90" would turn the "9" into 10 right away.
    @State private var travelDraft = AppSettings.defaultCoverTravel
    @FocusState private var travelFocused: Bool
    @State private var password = Keychain.controllerPassword
    @State private var useDemo = false
    @State private var scenario = PoolStore.DemoScenario.winter

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("IP-Adresse", text: $host, prompt: Text(verbatim: "192.168.1.50"))
                        .autocorrectionDisabled()
                        #if os(iOS)
                        .keyboardType(.numbersAndPunctuation)
                        .textInputAutocapitalization(.never)
                        #endif
                        .onSubmit { applyMode() }
                        .formFieldLabel("IP-Adresse")
                    SecureField("Passwort (optional)", text: $password, prompt: Text(verbatim: ""))
                        .textContentType(.password)
                        .onSubmit(savePassword)
                        .formFieldLabel("Passwort (optional)")
                } header: {
                    Text("Steuerung")
                } footer: {
                    Text("Nur nötig, wenn an der Steuerung ein Passwort gesetzt ist. Es wird in der Keychain gespeichert.")
                }

                // Only where there is a cover: the controller reports one, or the demo shows one.
                if store.state.hasCover {
                    Section {
                        LabeledContent("Fahrzeit") {
                            HStack(spacing: 4) {
                                TextField("Fahrzeit", value: $travelDraft, format: .number)
                                    .focused($travelFocused)
                                    .onSubmit(applyCoverTravel)
                                    .labelsHidden()
                                    .multilineTextAlignment(.trailing)
                                    #if os(iOS)
                                    .keyboardType(.numberPad)
                                    #else
                                    .frame(width: 64)
                                    #endif
                                    .accessibilityIdentifier("coverTravel")
                                Text(verbatim: "s").foregroundStyle(.secondary)
                            }
                        }
                    } header: {
                        Text("Abdeckung")
                    } footer: {
                        Text("So lange fährt die Abdeckung von ganz offen bis ganz geschlossen. Lido zeigt damit, ob sie vermutlich noch fährt. Am besten einmal mit der Stoppuhr messen.")
                    }
                    .onAppear { travelDraft = coverTravel }
                    .onChange(of: travelFocused) { if !travelFocused { applyCoverTravel() } }
                }

                Section("Demodaten") {
                    Toggle("Demodaten anzeigen", isOn: $useDemo)
                    if useDemo {
                        Picker("Szenario", selection: $scenario) {
                            ForEach(PoolStore.DemoScenario.allCases) { scenario in
                                Text(scenario.title).tag(scenario)
                            }
                        }
                        #if os(iOS)
                        .pickerStyle(.inline)
                        .labelsHidden()
                        #endif
                    }
                }

                Section("Über") {
                    // Like Apple's own "Version 26.1 (23B85)": version and build number, plus the commit it was built
                    // from (written by the "Stamp Build Number" build phase).
                    LabeledContent("Version", value: Self.version)
                    if let commit = Bundle.main.object(forInfoDictionaryKey: "LidoCommit") as? String {
                        LabeledContent {
                            Text(commit).textSelection(.enabled)
                        } label: {
                            Text(verbatim: "Commit")
                        }
                    }
                    LabeledContent("Steuerung", value: "Ospa CompactControl Web S")
                    // Apple wants the privacy policy reachable inside the app, not only in App Store Connect.
                    SettingsLink(title: Text("Support"), url: Website.support)
                    SettingsLink(title: Text("Datenschutzerklärung"), url: Website.privacy)
                    SettingsLink(title: Text("Quellcode auf GitHub"), url: Website.sourceCode)
                }
            }
            .formStyle(.grouped)
            .navigationTitle("Einstellungen")
            .toolbar {
                #if os(iOS)
                // The number pad has no return key: "Fertig" above it ends typing the travel time.
                ToolbarItemGroup(placement: .keyboard) {
                    if travelFocused {
                        Spacer()
                        Button("Fertig") { travelFocused = false }
                            .accessibilityIdentifier("keyboardDone")
                    }
                }
                #endif
                ToolbarItem(placement: .confirmationAction) {
                    Button("Fertig") {
                        savePassword()
                        applyCoverTravel()
                        applyMode(closing: true)
                        dismiss()
                    }
                }
            }
            .onAppear {
                if case .demo(let current) = store.mode {
                    useDemo = true
                    scenario = current
                }
            }
            // Closed without "Fertig" (swiped down, Escape): apply what is set now.
            .onDisappear {
                applyCoverTravel()
                applyMode(closing: true)
            }
            .onChange(of: useDemo) { applyMode() }
            .onChange(of: scenario) { applyMode() }
        }
        #if os(macOS)
        .frame(minWidth: 460, minHeight: 420)
        #endif
    }

    /// "0.7.0 (19)".
    private static var version: String {
        let info = Bundle.main.infoDictionary ?? [:]
        let short = info["CFBundleShortVersionString"] as? String ?? "–"
        guard let build = info["CFBundleVersion"] as? String else { return short }
        return "\(short) (\(build))"
    }

    private func savePassword() {
        guard password != Keychain.controllerPassword else { return }
        Keychain.setControllerPassword(password)
        store.restart()
    }

    /// Stores the typed travel time, limited to the allowed range, and lets the store recalculate the cover.
    private func applyCoverTravel() {
        let range = AppSettings.coverTravelRange
        let seconds = min(max(travelDraft, range.lowerBound), range.upperBound)
        travelDraft = seconds
        guard seconds != coverTravel else { return }
        coverTravel = seconds
        store.coverTravelChanged()
    }

    /// `closing` is true when the settings close (Fertig, swiping down, Escape).
    private func applyMode(closing: Bool = false) {
        let trimmed = host.trimmingCharacters(in: .whitespaces)
        let mode: PoolStore.Mode = useDemo ? .demo(scenario) : .live(host: trimmed)
        // Without an address the welcome screen replaces the dashboard. That happens only once the settings are
        // closed, not while they are open, e.g. right when the demo is switched off (user request, 2026-12-01).
        if mode == .live(host: ""), !closing { return }
        store.setMode(mode)
        store.start()
    }
}

/// Pages of the website (GitHub Pages, folder `website/`) and the repository.
enum Website {
    static let support = page("support/")
    static let privacy = page("privacy/")
    static let sourceCode = URL(string: "https://github.com/jochenschoellig/lido-app")!

    /// The pages are in English with a German version below; German users land on that one.
    private static func page(_ path: String) -> URL {
        let german = Locale.preferredLanguages.first?.hasPrefix("de") == true
        return URL(string: "https://jochenschoellig.github.io/lido-app/" + path + (german ? "#deutsch" : ""))!
    }
}

/// A row that opens a web page: title in the accent color and an arrow, like links in Apple's own settings.
private struct SettingsLink: View {
    let title: Text
    let url: URL

    var body: some View {
        Link(destination: url) {
            HStack {
                title
                Spacer()
                Image(systemName: "arrow.up.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
            }
            .contentShape(Rectangle())
        }
    }
}
