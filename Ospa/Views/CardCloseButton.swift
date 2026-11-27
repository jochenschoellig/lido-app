import SwiftUI

extension View {
    /// The X at the top right of a card (user request, 2026-11-27). It sits concentric in the card's corner:
    /// its distance from both edges is the corner radius minus its own radius, so its circle follows the rounding.
    /// Tapping beside the card closes it too.
    func cardCloseButton(_ close: @escaping () -> Void) -> some View {
        overlay(alignment: .topTrailing) {
            Button(action: close) {
                Image(systemName: "xmark")
                    .font(.system(size: CardCloseButton.symbolSize, weight: .semibold))
                    .foregroundStyle(.secondary)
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
    /// Corner radius of a popover on macOS 27, measured from a screenshot (about 18 pt).
    static let cornerRadius: CGFloat = 18
    static let diameter: CGFloat = 26
    static let symbolSize: CGFloat = 11
    #else
    /// `TileZoomOverlay`'s card corner radius.
    static let cornerRadius: CGFloat = 36
    static let diameter: CGFloat = 44
    static let symbolSize: CGFloat = 17
    #endif
    static var inset: CGFloat { cornerRadius - diameter / 2 }
}
