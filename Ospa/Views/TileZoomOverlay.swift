import SwiftUI

#if os(iOS)
/// Grows a compact card out of a tile, like the accessory controls in Apple Home.
///
/// Three layers share one spring: the card's glass morphs from the tile's frame to the card's frame; a copy of
/// the tile starts exactly on top of the real one and grows with it, fading out early; the card's content grows
/// from the tile's size and fades in. Closing runs backwards like in Apple Home: the content stays visible while
/// it flies into the tile, blurring and fading on the way and the copy lands exactly on the tile, so hiding
/// the overlay and showing the real tile again is invisible. Only frames, transforms and opacity animate, never
/// the card's layout. The screen behind is only dimmed slightly (user request).
struct TileZoomOverlay<Source: View, Card: View>: View {
    @Binding var isPresented: Bool
    /// True from opening until the closing animation has finished; the dashboard hides the real tile meanwhile.
    @Binding var isVisible: Bool
    let sourceFrame: CGRect
    /// The tiles' area in global coordinates, without the title bar and the safe area. The card is centered in it,
    /// so on the iPhone Duo's outer display it sits over the tiles, not under the title or the column with the
    /// clock and the settings button.
    let area: CGRect
    let source: () -> Source
    @ViewBuilder let card: () -> Card

    @State private var expanded = false
    @State private var cardSize = CGSize.zero

    private static var cardCornerRadius: CGFloat { 36 }
    // Measured from a screen recording of Apple Home: the card flies back into the tile in about 0.25 s without
    // overshoot, its content still visible, blurring and fading on the way; the tile's own content appears only
    // shortly before landing.
    private static var openAnimation: Animation { .spring(duration: 0.4, bounce: 0.1) }
    private static var closeAnimation: Animation { .smooth(duration: 0.28) }

    var body: some View {
        GeometryReader { proxy in
            let container = proxy.frame(in: .global)
            let tile = sourceFrame.offsetBy(dx: -container.minX, dy: -container.minY)
            let safe = area.isEmpty ? CGRect(origin: .zero, size: container.size)
                : area.offsetBy(dx: -container.minX, dy: -container.minY)
            // Centered in the tiles' area; if the card is taller, it may reach into the title bar, never further.
            let centeredY = safe.midY - cardSize.height / 2
            let target = CGRect(x: safe.midX - cardSize.width / 2,
                                y: cardSize.height <= safe.height ? centeredY
                                    : max(min(centeredY, safe.maxY - cardSize.height), (container.height - cardSize.height) / 2),
                                width: cardSize.width, height: cardSize.height)
            let shape = expanded && cardSize != .zero ? target : tile
            let tileScale = tile.width > 0 ? shape.width / tile.width : 1
            let cardScale = cardSize.width > 0 ? shape.width / cardSize.width : 1
            let shapeCornerRadius = expanded ? Self.cardCornerRadius : OspaStyle.tileCornerRadius

            if isVisible {
                ZStack {
                    Color.black.opacity(expanded ? 0.18 : 0)
                        .contentShape(.rect)
                        .onTapGesture { isPresented = false }
                        .accessibilityHidden(true)

                    // The card's glass, morphing from the tile's frame to the card's frame. Slightly navy, so bright
                    // tiles behind do not shine through. Fades out while landing, so it never doubles the tile's glass.
                    // Only the opacity gets its own timing (scoped), the frame follows the shared animation.
                    Color.clear
                        .glassEffect(.regular.tint(OspaStyle.navy.opacity(0.45)),
                                     in: RoundedRectangle(cornerRadius: shapeCornerRadius, style: .continuous))
                        .animation(expanded ? nil : .easeIn(duration: 0.1).delay(0.1)) { $0.opacity(expanded ? 1 : 0) }
                        .frame(width: shape.width, height: shape.height)
                        .position(x: shape.midX, y: shape.midY)

                    // The tile itself growing: fades out quickly when opening, back in (and sharp) only shortly
                    // before landing. The card's glass is gone by then, so the copy lands looking exactly like the
                    // real tile and swapping them does not flicker.
                    source()
                        .frame(width: tile.width, height: tile.height)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                        .animation(expanded ? .easeOut(duration: 0.12) : .easeOut(duration: 0.12).delay(0.08)) {
                            $0.blur(radius: expanded ? 6 : 0).opacity(expanded ? 0 : 1)
                        }
                        .scaleEffect(tileScale)
                        .position(x: shape.midX, y: shape.midY)

                    // The card's content, scaled to the glass's width and cut off at its edge, like in Apple Home.
                    // Its layout is always the final one. When closing it stays visible while flying into the tile,
                    // blurring and fading on the way.
                    ZStack {
                        card()
                            .frame(maxWidth: 360)
                            .onGeometryChange(for: CGSize.self) { $0.size } action: { cardSize = $0 }
                            .padding(.horizontal, 20)
                            .frame(width: safe.width)
                            .animation(expanded ? .easeOut(duration: 0.24).delay(0.04) : .easeIn(duration: 0.24)) {
                                $0.blur(radius: expanded ? 0 : 8).opacity(expanded ? 1 : 0)
                            }
                            .scaleEffect(expanded ? 1 : cardScale)
                            .offset(x: (expanded ? target.midX : tile.midX) - container.width / 2,
                                    y: (expanded ? target.midY : tile.midY) - container.height / 2)
                    }
                    .frame(width: container.width, height: container.height)
                    .mask {
                        RoundedRectangle(cornerRadius: shapeCornerRadius, style: .continuous)
                            .frame(width: shape.width, height: shape.height)
                            .position(x: shape.midX, y: shape.midY)
                    }
                    .accessibilityAddTraits(.isModal)
                    // No close button (user request): tapping beside the card closes it, VoiceOver's escape
                    // gesture (two-finger scrub) too.
                    .accessibilityAction(.escape) { isPresented = false }
                }
                .frame(width: container.width, height: container.height)
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(isVisible)
        .onChange(of: isPresented) { _, presented in
            if presented {
                isVisible = true
                // Lay the card out at its final size first, then grow it out of the tile.
                DispatchQueue.main.async {
                    withAnimation(Self.openAnimation) { expanded = true }
                }
            } else {
                withAnimation(Self.closeAnimation, completionCriteria: .removed) {
                    expanded = false
                } completion: {
                    // `.removed`: only once the copy has really settled on the tile (the default fires while it is
                    // still about a point off). Then swap the landed copy for the real tile in one frame. Any crossfade dims the tile for a moment,
                    // because the copy's half transparent glass covers the real tile's text. A hard swap is
                    // invisible as long as both look exactly alike: the card's glass is gone by now, and the
                    // tiles are not in a GlassEffectContainer (the copy could not be in the same one).
                    if !isPresented {
                        var transaction = Transaction()
                        transaction.disablesAnimations = true
                        withTransaction(transaction) { isVisible = false }
                    }
                }
            }
        }
    }
}
#endif

#if os(iOS)
extension View {
    /// Grows `card` out of a tile like the accessory controls in Apple Home (see `TileZoomOverlay`). Apply it to
    /// the whole screen. `sourceFrame` is the tile and `area` the tiles' area, both in global coordinates;
    /// `source` draws the tile, so a copy of it can grow into the card. Template for all overlays (user request).
    func tileZoomOverlay(isPresented: Binding<Bool>, isVisible: Binding<Bool>, sourceFrame: CGRect, area: CGRect,
                         @ViewBuilder source: @escaping () -> some View,
                         @ViewBuilder card: @escaping () -> some View) -> some View {
        overlay {
            TileZoomOverlay(isPresented: isPresented, isVisible: isVisible, sourceFrame: sourceFrame, area: area,
                            source: source, card: card)
        }
    }
}
#endif
