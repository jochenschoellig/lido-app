import SwiftUI

struct SettingsView: View {
    @Environment(PoolStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @AppStorage(AppSettings.hostKey) private var host = AppSettings.defaultHost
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
                    Text("Nur nötig, wenn an der Steuerung ein Passwort gesetzt ist. Es wird in der Keychain gespeichert. Die App liest die Werte nur mit und sendet keine Steuerbefehle.")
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
                    LabeledContent("Version", value: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "–")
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

    private func savePassword() {
        guard password != Keychain.controllerPassword else { return }
        Keychain.setControllerPassword(password)
        store.restart()
    }

    private func applyMode() {
        let trimmed = host.trimmingCharacters(in: .whitespaces)
        store.setMode(useDemo ? .demo(scenario) : .live(host: trimmed.isEmpty ? AppSettings.defaultHost : trimmed))
        store.start()
    }
}
