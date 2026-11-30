import SwiftUI
import OspaKit

/// Prominent banner at the top of the dashboard when the controller reports faults or warnings.
struct MessagesBanner: View {
    let messages: [PoolMessage]
    @State private var showsList = false

    private var hasFault: Bool { messages.contains { $0.severity == .fault } }

    var body: some View {
        Button {
            showsList = true
        } label: {
            HStack(spacing: 14) {
                Image(systemName: hasFault ? "exclamationmark.octagon.fill" : "exclamationmark.triangle.fill")
                    .font(.title)
                    .symbolEffect(.pulse, options: .repeat(.continuous), isActive: hasFault)
                VStack(alignment: .leading, spacing: 2) {
                    Text(headline)
                        .font(.headline)
                    Text(messages.first?.title ?? "")
                        .font(.subheadline)
                        .opacity(0.9)
                        .lineLimit(1)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.subheadline.weight(.semibold))
                    .opacity(0.7)
            }
            .foregroundStyle(.white)
            .padding(16)
            .frame(maxWidth: .infinity)
            .glassEffect(.regular.tint(hasFault ? .red.opacity(0.75) : .orange.opacity(0.75)).interactive(),
                         in: RoundedRectangle(cornerRadius: OspaStyle.tileCornerRadius, style: .continuous))
        }
        .buttonStyle(.plain)
        .sheet(isPresented: $showsList) {
            MessagesListView(messages: messages)
        }
    }

    private var headline: String {
        let faults = messages.filter { $0.severity == .fault }.count
        let warnings = messages.count - faults
        // Plural forms per language are in the string catalog.
        return [faults > 0 ? String(localized: "\(faults) Störungen") : nil,
                warnings > 0 ? String(localized: "\(warnings) Warnungen") : nil]
            .compactMap { $0 }
            .joined(separator: ", ")
    }
}

struct MessagesListView: View {
    let messages: [PoolMessage]
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List(messages) { message in
                Label {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(message.title).font(.headline)
                        if let advice = message.advice {
                            Text(advice).font(.subheadline).foregroundStyle(.secondary)
                        }
                    }
                } icon: {
                    Image(systemName: message.severity == .fault ? "exclamationmark.octagon.fill" : "exclamationmark.triangle.fill")
                        .foregroundStyle(message.severity == .fault ? .red : .orange)
                }
                .padding(.vertical, 4)
            }
            .navigationTitle("Meldungen")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Fertig") { dismiss() }
                }
            }
        }
        #if os(macOS)
        .frame(minWidth: 420, minHeight: 320)
        #endif
    }
}
