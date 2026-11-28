import SwiftUI

extension View {
    /// The X at the top right of a card (user request, 2026-11-27). On iOS it sits concentric in the card's
    /// corner (inset = corner radius 36 − button radius 22), which the user liked. In the Mac popover it is
    /// centered on the height of the small title (user request). Tapping beside the card closes too.
    func cardCloseButton(_ close: @escaping () -> Void) -> some View {
        overlay(alignment: .topTrailing) {
            Button(action: close) {
                // Bright like the settings button on the dashboard (user request).
                Image(systemName: "xmark")
                    .font(.system(size: CardCloseButton.symbolSize, weight: .semibold))
                    .foregroundStyle(.primary)
                    .frame(width: CardCloseButton.diameter, height: CardCloseButton.diameter)
                    .glassEffect(.regular.interactive(), in: .circle)
                    .contentShape(.circle)
            }
            .buttonStyle(.plain)
            .padding(CardCloseButton.inset)
            .accessibilityLabel("Schließen")
            .accessibilityIdentifier("card.close")
        }
    }
}

enum CardCloseButton {
    #if os(macOS)
    static let diameter: CGFloat = 28
    static let symbolSize: CGFloat = 12
    #else
    static let diameter: CGFloat = 44
    static let symbolSize: CGFloat = 17
    #endif
    #if os(macOS)
    /// Centered on the small title above the value (measured from the user's screenshot, about 26 pt from the
    /// top), the same distance from the right edge.
    static let inset: CGFloat = 12
    #else
    /// Concentric in `TileZoomOverlay`'s corner (radius 36).
    static let inset: CGFloat = 36 - diameter / 2
    #endif
}
