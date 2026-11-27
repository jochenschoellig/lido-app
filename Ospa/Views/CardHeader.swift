import SwiftUI

/// Title of an overlay card with a round close button on the right, like the compact overlays in Things.
/// The Mac shows the cards as popovers, which close by clicking outside, so there is no button there.
struct CardHeader: View {
    let title: String
    let close: () -> Void

    var body: some View {
        ZStack {
            Text(title).font(.headline)
            #if os(iOS)
            HStack {
                Spacer()
                Button(action: close) {
                    Label("Schließen", systemImage: "xmark")
                        .labelStyle(.iconOnly)
                        .font(.body.weight(.semibold))
                        .frame(width: 32, height: 32)
                }
                .buttonStyle(.glass)
                .buttonBorderShape(.circle)
            }
            #endif
        }
    }
}
