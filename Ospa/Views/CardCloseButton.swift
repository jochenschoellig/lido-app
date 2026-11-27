import SwiftUI

extension View {
    /// A round close button in the top right corner of an overlay card. The cards have no title (user request),
    /// the content says what they are. The Mac shows the cards as popovers, which close by clicking outside, so
    /// there is no button there.
    func cardCloseButton(_ close: @escaping () -> Void) -> some View {
        #if os(iOS)
        overlay(alignment: .topTrailing) {
            Button(action: close) {
                Label("Schließen", systemImage: "xmark")
                    .labelStyle(.iconOnly)
                    .font(.body.weight(.semibold))
                    .frame(width: 32, height: 32)
            }
            .buttonStyle(.glass)
            .buttonBorderShape(.circle)
            .padding(10)
        }
        #else
        self
        #endif
    }
}
