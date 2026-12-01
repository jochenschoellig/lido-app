import SwiftUI

struct SettingsView: View {
    @Environment(PoolStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @AppStorage(AppSettings.hostKey) private var host = ""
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
                ToolbarItem(placement: .confirmationAction) {
                    Button("Fertig") {
                        savePassword()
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
            .onDisappear { applyMode(closing: true) }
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
