import SwiftUI

struct SettingsView: View {
    @Environment(PoolStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @AppStorage("controllerHost") private var host = "192.168.1.76"

    var body: some View {
        @Bindable var store = store
        NavigationStack {
            Form {
                Section {
                    TextField("IP-Adresse", text: $host)
                        .autocorrectionDisabled()
                        #if os(iOS)
                        .keyboardType(.numbersAndPunctuation)
                        .textInputAutocapitalization(.never)
                        #endif
                } header: {
                    Text("Steuerung")
                } footer: {
                    Text("Die Verbindung zur Ospa-Steuerung folgt im nächsten Schritt.")
                }

                Section("Demodaten") {
                    Picker("Szenario", selection: $store.demoScenario) {
                        ForEach(PoolStore.DemoScenario.allCases) { scenario in
                            Text(scenario.title).tag(scenario)
                        }
                    }
                    #if os(iOS)
                    .pickerStyle(.inline)
                    .labelsHidden()
                    #endif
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
                    Button("Fertig") { dismiss() }
                }
            }
        }
        #if os(macOS)
        .frame(minWidth: 460, minHeight: 420)
        #endif
    }
}
