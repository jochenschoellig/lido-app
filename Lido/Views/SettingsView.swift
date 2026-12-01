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
                    TextField("IP-Adresse", text: $host)
                        .autocorrectionDisabled()
                        #if os(iOS)
                        .keyboardType(.numbersAndPunctuation)
                        .textInputAutocapitalization(.never)
                        #endif
                        .onSubmit(applyMode)
                    SecureField("Passwort (optional)", text: $password)
                        .textContentType(.password)
                        .onSubmit(savePassword)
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
                    LabeledContent("Steuerung", value: "Ospa-CompactControl Web S")
                }
            }
            .formStyle(.grouped)
            .navigationTitle("Einstellungen")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Fertig") {
                        savePassword()
                        applyMode()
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

    private func applyMode() {
        let trimmed = host.trimmingCharacters(in: .whitespaces)
        if !useDemo && trimmed.isEmpty {
            // Leaving the demo (or clearing the address) without a controller: close the settings and go straight to
            // the setup page with the search (user request).
            store.opensSetupDirectly = true
            dismiss()
        }
        store.setMode(useDemo ? .demo(scenario) : .live(host: trimmed))
        store.start()
    }
}
