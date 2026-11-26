import SwiftUI
import OspaKit

/// Coordinate space and scroll information the dashboard shares with the tile grid.
enum DashboardSpace {
    /// Named coordinate space of the scroll view's content. Tile frames and finger positions use it.
    static let content = "dashboardContent"
}

/// Grid of equally sized tiles that can be rearranged (M3, decisions in `docs/SPEC.md`).
///
/// iPhone/iPad, like the Home Screen on the iPhone Duo:
/// - Touch and hold a tile (0.45 s): it lifts (haptic tap) and moving mode starts. All other tiles jiggle.
/// - While the finger stays down the tile can be dragged right away. In moving mode any tile can be
///   picked up and dragged directly, as often as wanted.
/// - The lifted tile is opaque. Its old place stays empty and the other tiles move to fill the gaps.
/// - Near the top or bottom edge the dashboard scrolls automatically, so every position is reachable.
/// - Moving mode ends only with the checkmark button in the toolbar (`isRearranging = false`).
///
/// Mac, like desktop widgets: click and drag a tile directly, without a mode and without jiggling.
struct TileGrid<Tile: View>: View {
    let tiles: [TileID]
    @Binding var order: [TileID]
    let columns: [GridItem]
    @Binding var isRearranging: Bool
    /// Live scroll geometry of the dashboard, used for automatic scrolling while dragging.
    @Binding var scroll: ScrollGeometry?
    let scrollBy: (CGFloat) -> Void
    @ViewBuilder let content: (TileID) -> Tile

    @State private var frames: [TileID: CGRect] = [:]
    @State private var gridFrame: CGRect = .zero

    /// The tile currently lifted.
    @State private var moving: TileID?
    @State private var movingSize: CGSize = .zero
    /// Finger position relative to the lifted tile's top left corner.
    @State private var grabOffset: CGSize = .zero
    /// Last finger position reported by the gesture, and the scroll offset at that moment. While
    /// auto-scrolling the finger may not move, so its content position is corrected by the scroll delta.
    @State private var lastLocation: CGPoint = .zero
    @State private var offsetAtLastEvent: CGFloat = 0
    /// Drop animation: the lifted copy flies into its slot before it disappears.
    @State private var settling = false

    @State private var autoscrollTask: Task<Void, Never>?
    @State private var autoscrollSpeed: CGFloat = 0
    @State private var liftCount = 0
    /// Reset by SwiftUI also when a gesture is cancelled without `onEnded` (this happens when the dragged
    /// tile changes its place in the grid). Its reset ends the move, so no tile can stay "grabbed".
    @GestureState private var touching = false
    /// Where the current touch started; the long press itself does not report a location.
    @State private var touchStart: CGPoint?

    var body: some View {
        LazyVGrid(columns: columns, spacing: OspaStyle.spacing) {
            ForEach(tiles) { tile in
                content(tile)
                    .accessibilityIdentifier("tile.\(tile.rawValue)")
                    .jiggle(jiggles && isRearranging && moving != tile)
                    // The lifted tile leaves an empty slot behind; only the opaque copy above is visible.
                    .opacity(moving == tile ? 0 : 1)
                    .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(DashboardSpace.content)) } action: {
                        frames[tile] = $0
                    }
            }
        }
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(DashboardSpace.content)) } action: { gridFrame = $0 }
        // One gesture for the whole grid: the grid itself never moves, unlike the tiles while reordering.
        .gesture(moveGesture)
        #if os(iOS)
        // Only records where a touch starts (the long press has no location). Does nothing else.
        .simultaneousGesture(
            DragGesture(minimumDistance: 0, coordinateSpace: .named(DashboardSpace.content))
                .onChanged { value in if touchStart != value.startLocation { touchStart = value.startLocation } }
        )
        #endif
        #if os(iOS)
        // In moving mode a transparent layer above the tiles grabs any tile immediately, like in jiggle mode
        // on the Home Screen. It only appears after the touch that started the mode, so that touch continues.
        .overlay {
            if isRearranging {
                Color.clear
                    .contentShape(Rectangle())
                    .gesture(grabGesture)
            }
        }
        #endif
        .onChange(of: touching) { _, isTouching in
            if !isTouching { ended() }
        }
        .overlay(alignment: .topLeading) {
            if let moving {
                content(moving)
                    .frame(width: movingSize.width, height: movingSize.height)
                    // Opaque, so nothing shows through the lifted tile.
                    .background(OspaStyle.liftedTileBackground,
                                in: RoundedRectangle(cornerRadius: OspaStyle.tileCornerRadius, style: .continuous))
                    .scaleEffect(settling ? 1 : 1.06)
                    .shadow(color: .black.opacity(settling ? 0 : 0.4), radius: 18, y: 10)
                    .offset(x: floatingOrigin.x - gridFrame.minX, y: floatingOrigin.y - gridFrame.minY)
                    .allowsHitTesting(false)
            }
        }
        #if os(iOS)
        .sensoryFeedback(.impact(weight: .medium), trigger: liftCount)
        #endif
    }

    #if os(iOS)
    /// UI tests turn jiggling off: its endless animation keeps the app from becoming idle for XCUITest.
    private let jiggles = ProcessInfo.processInfo.environment["OSPA_UITEST_NO_JIGGLE"] != "1"
    #else
    /// Desktop widgets on the Mac do not jiggle while they are moved.
    private let jiggles = false
    #endif

    // MARK: - Geometry

    private var contentOffsetY: CGFloat { scroll?.contentOffset.y ?? 0 }

    /// Finger position in content coordinates, corrected for auto-scrolling since the last event.
    private var finger: CGPoint {
        CGPoint(x: lastLocation.x, y: lastLocation.y + contentOffsetY - offsetAtLastEvent)
    }

    private var floatingOrigin: CGPoint {
        if settling, let moving, let slot = frames[moving] { return slot.origin }
        return CGPoint(x: finger.x - grabOffset.width, y: finger.y - grabOffset.height)
    }

    // MARK: - Gestures

    /// The tile at a point of the grid, if any (not in the gaps between tiles).
    private func tile(at point: CGPoint) -> TileID? {
        tiles.first { frames[$0]?.contains(point) == true }
    }

    private var moveGesture: some Gesture {
        #if os(iOS)
        // Touch and hold, then drag, as one gesture: a quick swipe fails the hold, so the dashboard still
        // scrolls. Its parameters never change, otherwise SwiftUI stops delivering later touches.
        LongPressGesture(minimumDuration: 0.45, maximumDistance: 12)
            .sequenced(before: DragGesture(minimumDistance: 0, coordinateSpace: .named(DashboardSpace.content)))
            .updating($touching) { value, state, _ in
                if case .second = value { state = true }
            }
            .onChanged { value in
                switch value {
                case .first:
                    break
                case .second(true, nil):
                    // Held long enough: start moving mode and lift the tile under the finger right away.
                    if settling { finishSettling() }
                    guard moving == nil, let start = touchStart, let tile = tile(at: start) else { return }
                    if !isRearranging { withAnimation(.smooth(duration: 0.2)) { isRearranging = true } }
                    record(start)
                    lift(tile, grabPoint: start)
                case .second(true, let drag?):
                    record(drag.location)
                    if moving == nil || settling {
                        if settling { finishSettling() }
                        guard let tile = tile(at: drag.startLocation) else { return }
                        if !isRearranging { withAnimation(.smooth(duration: 0.2)) { isRearranging = true } }
                        lift(tile, grabPoint: drag.startLocation)
                    }
                    follow()
                default:
                    break
                }
            }
            .onEnded { _ in ended() }
        #else
        DragGesture(minimumDistance: 4, coordinateSpace: .named(DashboardSpace.content))
            .updating($touching) { _, state, _ in state = true }
            .onChanged { value in
                record(value.location)
                if moving == nil || settling {
                    if settling { finishSettling() }
                    guard let tile = tile(at: value.startLocation) else { return }
                    lift(tile, grabPoint: value.startLocation)
                }
                follow()
            }
            .onEnded { _ in ended() }
        #endif
    }

    #if os(iOS)
    /// Moving mode: a short movement on a tile picks it up at once.
    private var grabGesture: some Gesture {
        DragGesture(minimumDistance: 2, coordinateSpace: .named(DashboardSpace.content))
            .updating($touching) { _, state, _ in state = true }
            .onChanged { value in
                record(value.location)
                if moving == nil || settling {
                    if settling { finishSettling() }
                    guard let tile = tile(at: value.startLocation) else { return }
                    lift(tile, grabPoint: value.startLocation)
                }
                follow()
            }
            .onEnded { _ in ended() }
    }
    #endif

    private func record(_ location: CGPoint) {
        lastLocation = location
        offsetAtLastEvent = contentOffsetY
    }

    private func ended() {
        stopAutoscroll()
        guard moving != nil else { return }
        withAnimation(.spring(duration: 0.3)) { settling = true }
        // Not relying on the animation's completion, which is not always delivered.
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(320))
            if settling { finishSettling() }
        }
    }

    private func finishSettling() {
        moving = nil
        settling = false
    }

    private func lift(_ tile: TileID, grabPoint: CGPoint) {
        guard moving == nil, let frame = frames[tile] else { return }
        movingSize = frame.size
        grabOffset = CGSize(width: grabPoint.x - frame.minX, height: grabPoint.y - frame.minY)
        settling = false
        liftCount += 1
        moving = tile
    }

    private func follow() {
        updateTarget()
        updateAutoscroll()
    }

    /// Moves the lifted tile to the slot nearest to its center, so gaps and the end of the grid work too.
    private func updateTarget() {
        guard let moving else { return }
        let center = CGPoint(x: floatingOrigin.x + movingSize.width / 2, y: floatingOrigin.y + movingSize.height / 2)
        let nearest = tiles
            .compactMap { tile in frames[tile].map { (tile, hypot($0.midX - center.x, $0.midY - center.y)) } }
            .min { $0.1 < $1.1 }?
            .0
        guard let nearest, nearest != moving else { return }
        withAnimation(.smooth(duration: 0.3)) {
            order = TileOrder.move(moving, onto: nearest, in: order)
        }
    }

    // MARK: - Automatic scrolling

    private func updateAutoscroll() {
        guard moving != nil, let scroll else { return stopAutoscroll() }
        let edge: CGFloat = 70
        let top = scroll.visibleRect.minY + scroll.contentInsets.top + edge
        let bottom = scroll.visibleRect.maxY - scroll.contentInsets.bottom - edge
        let y = finger.y
        let speed: CGFloat = y < top ? -min(top - y, edge) / 5 : y > bottom ? min(y - bottom, edge) / 5 : 0
        guard speed != 0 else { return stopAutoscroll() }
        autoscrollSpeed = speed
        guard autoscrollTask == nil else { return }
        autoscrollTask = Task { @MainActor in
            while !Task.isCancelled {
                scrollBy(autoscrollSpeed)
                try? await Task.sleep(for: .milliseconds(16))
                updateTarget()
                updateAutoscroll()
            }
        }
    }

    private func stopAutoscroll() {
        autoscrollTask?.cancel()
        autoscrollTask = nil
        autoscrollSpeed = 0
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
            // Subtle on purpose: the tiles are much larger than app icons.
            .rotationEffect(.degrees(active ? (phase ? 0.6 : -0.6) * (seed > 0.5 ? 1 : -1) : 0))
            .onChange(of: active, initial: true) { _, isActive in
                if isActive {
                    withAnimation(.easeInOut(duration: 0.14 + seed * 0.04).repeatForever(autoreverses: true)) {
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
