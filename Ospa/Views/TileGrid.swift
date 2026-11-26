import SwiftUI
import OspaKit

/// Grid of equally sized tiles that can be rearranged like apps on the Home Screen.
///
/// iOS (like the Home Screen): touch and hold a tile until it lifts. That alone starts moving mode:
/// the tile grows, there is a haptic tap and all other tiles start to jiggle. Drag the tile; the other
/// tiles make room live. Lifting the finger drops it and ends the mode. There is no edit button,
/// no "Done" and nothing can be deleted (user decisions in `docs/SPEC.md`).
///
/// Mac (like desktop widgets): click and drag a tile directly, without a mode and without jiggling.
struct TileGrid<Tile: View>: View {
    let tiles: [TileID]
    @Binding var order: [TileID]
    let columns: [GridItem]
    @ViewBuilder let content: (TileID) -> Tile

    /// The tile being moved and its frame when the move started.
    @State private var moving: TileID?
    @State private var startFrame: CGRect = .zero
    @State private var translation: CGSize = .zero
    /// Frames of all tiles in the grid's coordinate space.
    @State private var frames: [TileID: CGRect] = [:]
    @State private var liftCount = 0

    private let space = "tileGrid"
    #if os(iOS)
    private let jiggles = true
    #else
    /// Desktop widgets on the Mac do not jiggle while they are moved.
    private let jiggles = false
    #endif

    var body: some View {
        LazyVGrid(columns: columns, spacing: OspaStyle.spacing) {
            ForEach(tiles) { tile in
                content(tile)
                    .jiggle(jiggles && moving != nil && moving != tile)
                    // The original stays in place as an invisible slot; a lifted copy follows the finger.
                    .opacity(moving == tile ? 0 : 1)
                    .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(space)) } action: { frames[tile] = $0 }
                    .gesture(moveGesture(for: tile))
            }
        }
        .coordinateSpace(.named(space))
        .overlay(alignment: .topLeading) {
            if let moving {
                content(moving)
                    .frame(width: startFrame.width, height: startFrame.height)
                    .scaleEffect(1.06)
                    .shadow(color: .black.opacity(0.35), radius: 18, y: 10)
                    .offset(x: startFrame.minX + translation.width, y: startFrame.minY + translation.height)
                    .allowsHitTesting(false)
            }
        }
        #if os(iOS)
        .sensoryFeedback(.impact(weight: .medium), trigger: liftCount)
        #endif
    }

    // MARK: - Gestures

    private func moveGesture(for tile: TileID) -> some Gesture {
        #if os(iOS)
        // Touch and hold starts the mode; the drag after it moves the tile. Releasing ends the mode,
        // also when the tile was not moved. A quick swipe fails the long press, so scrolling still works.
        LongPressGesture(minimumDuration: 0.45)
            .sequenced(before: DragGesture(minimumDistance: 0, coordinateSpace: .named(space)))
            .onChanged { value in
                switch value {
                case .first(true): lift(tile)
                case .second(true, let drag): lift(tile); if let drag { move(to: drag.translation) }
                default: break
                }
            }
            .onEnded { _ in drop() }
        #else
        DragGesture(minimumDistance: 4, coordinateSpace: .named(space))
            .onChanged { drag in
                lift(tile)
                move(to: drag.translation)
            }
            .onEnded { _ in drop() }
        #endif
    }

    private func lift(_ tile: TileID) {
        guard moving == nil, let frame = frames[tile] else { return }
        startFrame = frame
        translation = .zero
        liftCount += 1
        withAnimation(.spring(duration: 0.25)) { moving = tile }
    }

    private func move(to newTranslation: CGSize) {
        guard let moving else { return }
        translation = newTranslation
        let point = CGPoint(x: startFrame.midX + newTranslation.width, y: startFrame.midY + newTranslation.height)
        guard let target = frames.first(where: { $0.key != moving && tiles.contains($0.key) && $0.value.contains(point) })?.key
        else { return }
        withAnimation(.smooth(duration: 0.3)) {
            order = TileOrder.move(moving, onto: target, in: order)
        }
    }

    private func drop() {
        guard let tile = moving else { return }
        // Let the lifted copy settle into the tile's new slot, then end the mode.
        let slot = frames[tile] ?? startFrame
        withAnimation(.spring(duration: 0.3)) {
            translation = CGSize(width: slot.minX - startFrame.minX, height: slot.minY - startFrame.minY)
        } completion: {
            moving = nil
            translation = .zero
        }
    }
}

// MARK: - Jiggle

private struct JiggleModifier: ViewModifier {
    let active: Bool
    /// Slightly different speed and direction per tile, so they do not wiggle in sync.
    @State private var seed = Double.random(in: 0...1)
    @State private var phase = false

    func body(content: Content) -> some View {
        content
            .rotationEffect(.degrees(active ? (phase ? 1.4 : -1.4) * (seed > 0.5 ? 1 : -1) : 0))
            .offset(y: active ? (phase ? 0.6 : -0.6) : 0)
            .onChange(of: active, initial: true) { _, isActive in
                if isActive {
                    withAnimation(.easeInOut(duration: 0.12 + seed * 0.04).repeatForever(autoreverses: true)) {
                        phase.toggle()
                    }
                } else {
                    // A new, non-repeating animation replaces the repeating one.
                    withAnimation(.easeOut(duration: 0.15)) { phase = false }
                }
            }
    }
}

private extension View {
    func jiggle(_ active: Bool) -> some View {
        modifier(JiggleModifier(active: active))
    }
}
