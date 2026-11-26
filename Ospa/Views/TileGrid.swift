import SwiftUI
import OspaKit

/// Coordinate space of the dashboard's scroll content. Tile frames and pointer positions use it.
enum DashboardSpace {
    static let content = "dashboardContent"
}

/// Grid of equally sized tiles that can be rearranged, modeled on the pinned tabs of the Crest browser
/// (github.com/pauljoda/Crest, `PinnedTabGrid`), decisions in `docs/SPEC.md`:
///
/// - Touch and hold (iOS) or click (Mac) a tile and drag it. No edit mode, no jiggling, no buttons.
/// - While dragging, the order does **not** change. `TileSlotLayout` only opens a gap at the insertion
///   point and the other tiles slide aside. The dragged tile stays in the view tree at its old place
///   (invisible), so its drag is never torn down. The new order is committed when the tile is dropped.
/// - iOS uses the native drag and drop of the system (lift animation, scrolling and haptics by iOS),
///   bridged like Crest's `BrowserMobileDragSource` (see `TileDragSource`). The Mac uses its own drag gesture with an opaque lifted
///   copy that follows the pointer, like Crest's sidebar reorder on macOS.
struct TileGrid<Tile: View>: View {
    let tiles: [TileID]
    @Binding var order: [TileID]
    /// Live scroll geometry of the dashboard, used for automatic scrolling while dragging on the Mac.
    @Binding var scroll: ScrollGeometry?
    let scrollBy: (CGFloat) -> Void
    @ViewBuilder let content: (TileID) -> Tile

    /// The tile being dragged and the slot where it would land.
    @State private var lifted: TileID?
    @State private var insertionIndex: Int?
    @State private var gridWidth: CGFloat = 0
    @State private var gridFrame: CGRect = .zero
    @State private var settling = false

    // Pointer (Mac) or finger (iOS) in content coordinates, for the insertion point and automatic scrolling
    @State private var pointer: CGPoint = .zero
    @State private var offsetAtPointer: CGFloat = 0
    @State private var grabOffset: CGSize = .zero
    @State private var autoscrollTask: Task<Void, Never>?
    @State private var autoscrollSpeed: CGFloat = 0


    private var metrics: TileSlotLayout.Metrics {
        TileSlotLayout.Metrics(width: gridWidth, minimumTileWidth: OspaStyle.tileMinWidth,
                               tileHeight: OspaStyle.tileContentHeight + 28, spacing: OspaStyle.spacing)
    }

    private var projection: TileSlotLayout.Projection {
        TileSlotLayout.Projection(ids: tiles, lifted: lifted, insertionIndex: insertionIndex)
    }

    var body: some View {
        TileSlotLayout(projection: projection, metrics: metrics) {
            // The views keep one fixed order; only the layout places them. If the views were reordered,
            // iOS would keep each drag source at its old position and report the wrong tile when lifted.
            ForEach(projection.viewOrder) { tile in
                content(tile)
                    // The dragged tile leaves its place: only the lifted copy is visible. Not exactly 0, so the
                    // tile stays in the accessibility tree (VoiceOver, UI tests) while it is being dragged.
                    .opacity(lifted == tile ? 0.001 : 1)
                    #if os(iOS)
                    .tileDragSource(id: tile.rawValue) {
                        beginSystemDrag(tile)
                    } ended: {
                        // Dropped in the grid: already committed. Cancelled or dropped elsewhere: put it back.
                        stopAutoscroll()
                        if lifted == tile { reset() }
                    } preview: {
                        liftedTile(tile)
                    }
                    #endif
                    .accessibilityIdentifier("tile.\(tile.rawValue)")
            }
            // The gap where the tile would land, a faint outline like Crest's drop slot.
            RoundedRectangle(cornerRadius: OspaStyle.tileCornerRadius, style: .continuous)
                .strokeBorder(.white.opacity(0.25), style: StrokeStyle(lineWidth: 1.5, dash: [6, 5]))
                .opacity(insertionIndex == nil || settling ? 0 : 1)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
        .animation(.smooth(duration: 0.3), value: projection.slots)
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(DashboardSpace.content)) } action: {
            gridFrame = $0
            gridWidth = $0.width
        }
        #if os(iOS)
        .tileDropTarget { location in
            guard lifted != nil else { return }
            pointer = CGPoint(x: location.x + gridFrame.minX, y: location.y + gridFrame.minY)
            offsetAtPointer = contentOffsetY
            updatePointerTarget()
            updateAutoscroll()
        } perform: { location in
            stopAutoscroll()
            _ = performSystemDrop(at: location)
        }
        #else
        .gesture(pointerGesture)
        .overlay(alignment: .topLeading) { pointerPreview }
        #endif
    }

    /// The lifted look: the tile on an opaque backing, so nothing shows through.
    private func liftedTile(_ tile: TileID) -> some View {
        content(tile)
            .frame(width: metrics.tileWidth, height: metrics.tileHeight)
            .background(OspaStyle.liftedTileBackground,
                        in: RoundedRectangle(cornerRadius: OspaStyle.tileCornerRadius, style: .continuous))
            .clipShape(RoundedRectangle(cornerRadius: OspaStyle.tileCornerRadius, style: .continuous))
            .environment(\.colorScheme, .dark)
    }

    // MARK: - Insertion and commit

    /// The slot nearest to `point` (grid coordinates), as an index among the slots without the lifted tile.
    private func insertionIndex(at point: CGPoint) -> Int {
        metrics.nearestIndex(to: point, count: tiles.count)
    }

    private func commit() {
        guard let lifted, let insertionIndex else { return }
        var visible = tiles.filter { $0 != lifted }
        visible.insert(lifted, at: min(max(0, insertionIndex), visible.count))
        // Hidden tiles (e.g. water values in winter) keep their place relative to the visible ones.
        order = TileOrder.reordering(order, visible: visible)
    }

    private func reset() {
        lifted = nil
        insertionIndex = nil
        settling = false
    }

    private func commitWithoutAnimation() {
        var transaction = Transaction(animation: nil)
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            commit()
            reset()
        }
    }

    // MARK: - iOS: native drag and drop

    #if os(iOS)
    private func beginSystemDrag(_ tile: TileID) {
        lifted = tile
        insertionIndex = tiles.firstIndex(of: tile)
    }

    private func performSystemDrop(at location: CGPoint) -> Bool {
        guard lifted != nil else { return false }
        // Always use the release point: with a quick movement the last update can lag behind.
        insertionIndex = insertionIndex(at: location)
        commitWithoutAnimation()
        return true
    }

    #endif

    // MARK: - Pointer and automatic scrolling (both platforms)

    private var contentOffsetY: CGFloat { scroll?.contentOffset.y ?? 0 }

    /// Pointer or finger in content coordinates, corrected for automatic scrolling since the last event.
    private var pointerInContent: CGPoint {
        CGPoint(x: pointer.x, y: pointer.y + contentOffsetY - offsetAtPointer)
    }

    /// The point that decides the gap: the lifted copy's center on the Mac, the finger on iOS
    /// (the system draws the lifted preview there).
    private var targetPoint: CGPoint {
        #if os(macOS)
        CGPoint(x: liftedOrigin.x + metrics.tileWidth / 2, y: liftedOrigin.y + metrics.tileHeight / 2)
        #else
        CGPoint(x: pointerInContent.x - gridFrame.minX, y: pointerInContent.y - gridFrame.minY)
        #endif
    }

    private func updatePointerTarget() {
        guard lifted != nil, !settling else { return }
        let index = insertionIndex(at: targetPoint)
        if index != insertionIndex { insertionIndex = index }
    }

    private func updateAutoscroll() {
        guard lifted != nil, !settling, let scroll else { return stopAutoscroll() }
        let edge: CGFloat = 60
        let top = scroll.visibleRect.minY + scroll.contentInsets.top + edge
        let bottom = scroll.visibleRect.maxY - scroll.contentInsets.bottom - edge
        let y = pointerInContent.y
        let speed: CGFloat = y < top ? -min(top - y, edge) / 5 : y > bottom ? min(y - bottom, edge) / 5 : 0
        guard speed != 0 else { return stopAutoscroll() }
        autoscrollSpeed = speed
        guard autoscrollTask == nil else { return }
        autoscrollTask = Task { @MainActor in
            while !Task.isCancelled {
                scrollBy(autoscrollSpeed)
                try? await Task.sleep(for: .milliseconds(16))
                updatePointerTarget()
                updateAutoscroll()
            }
        }
    }

    private func stopAutoscroll() {
        autoscrollTask?.cancel()
        autoscrollTask = nil
    }

    // MARK: - Mac: pointer drag

    #if os(macOS)

    private var pointerGesture: some Gesture {
        DragGesture(minimumDistance: 4, coordinateSpace: .named(DashboardSpace.content))
            .onChanged { value in
                pointer = value.location
                offsetAtPointer = contentOffsetY
                if lifted == nil || settling {
                    if settling { commitWithoutAnimation() }
                    let start = CGPoint(x: value.startLocation.x - gridFrame.minX,
                                        y: value.startLocation.y - gridFrame.minY)
                    guard let index = metrics.index(containing: start, count: tiles.count) else { return }
                    let origin = metrics.frame(at: index).origin
                    grabOffset = CGSize(width: start.x - origin.x, height: start.y - origin.y)
                    lifted = tiles[index]
                    insertionIndex = index
                }
                updatePointerTarget()
                updateAutoscroll()
            }
            .onEnded { _ in drop() }
    }

    /// Top left corner of the lifted copy in grid coordinates.
    private var liftedOrigin: CGPoint {
        if settling, let insertionIndex { return metrics.frame(at: insertionIndex).origin }
        let p = pointerInContent
        return CGPoint(x: p.x - gridFrame.minX - grabOffset.width, y: p.y - gridFrame.minY - grabOffset.height)
    }

    private func drop() {
        stopAutoscroll()
        guard lifted != nil, !settling else { return }
        // The copy settles into the gap, then the order is committed.
        withAnimation(.spring(duration: 0.3)) { settling = true }
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(300))
            if settling { commitWithoutAnimation() }
        }
    }

    @ViewBuilder private var pointerPreview: some View {
        if let lifted {
            liftedTile(lifted)
                .scaleEffect(settling ? 1 : 1.04)
                .shadow(color: .black.opacity(settling ? 0 : 0.4), radius: 18, y: 10)
                .offset(x: liftedOrigin.x, y: liftedOrigin.y)
                .allowsHitTesting(false)
        }
    }

    #endif
}

/// Places the tiles in a grid of slots, like Crest's `BrowserPinnedTabSlotLayout`: the lifted tile keeps
/// its resting frame (it is invisible there) and occupies no slot; a gap slot is inserted where it would land.
/// The subviews come in `Projection.viewOrder`; the last subview is the gap indicator.
struct TileSlotLayout: Layout {
    struct Metrics: Equatable {
        var width: CGFloat
        var minimumTileWidth: CGFloat
        var tileHeight: CGFloat
        var spacing: CGFloat

        /// Same column rule as `GridItem(.adaptive(minimum:))`.
        var columns: Int { max(1, Int((width + spacing) / (minimumTileWidth + spacing))) }
        var tileWidth: CGFloat { max(0, (width - CGFloat(columns - 1) * spacing) / CGFloat(columns)) }

        func frame(at index: Int) -> CGRect {
            CGRect(x: CGFloat(index % columns) * (tileWidth + spacing),
                   y: CGFloat(index / columns) * (tileHeight + spacing),
                   width: tileWidth, height: tileHeight)
        }

        func height(for count: Int) -> CGFloat {
            let rows = (count + columns - 1) / columns
            return rows == 0 ? 0 : CGFloat(rows) * tileHeight + CGFloat(rows - 1) * spacing
        }

        /// Index of the slot nearest to `point`, among `count` slots.
        func nearestIndex(to point: CGPoint, count: Int) -> Int {
            guard count > 0 else { return 0 }
            return (0..<count).min { a, b in
                let fa = frame(at: a), fb = frame(at: b)
                return hypot(fa.midX - point.x, fa.midY - point.y) < hypot(fb.midX - point.x, fb.midY - point.y)
            } ?? 0
        }

        func index(containing point: CGPoint, count: Int) -> Int? {
            (0..<count).first { frame(at: $0).contains(point) }
        }
    }

    struct Projection: Equatable {
        /// The tiles in display order.
        let ids: [TileID]
        var lifted: TileID?
        var insertionIndex: Int?

        /// The order of the subviews: always the same canonical order, independent of the display order.
        var viewOrder: [TileID] { TileID.allCases.filter(ids.contains) }

        enum Slot: Hashable {
            case tile(TileID)
            case gap
        }

        var slots: [Slot] {
            var result = ids.filter { $0 != lifted }.map(Slot.tile)
            if let insertionIndex, lifted != nil {
                result.insert(.gap, at: min(max(0, insertionIndex), result.count))
            }
            return result
        }
    }

    let projection: Projection
    let metrics: Metrics

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        var resolved = metrics
        resolved.width = proposal.width ?? metrics.width
        return CGSize(width: resolved.width, height: resolved.height(for: projection.ids.count))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var resolved = metrics
        resolved.width = bounds.width
        let slots = projection.slots
        let viewOrder = projection.viewOrder
        for (index, subview) in subviews.enumerated() {
            let slotIndex: Int?
            if index < viewOrder.count {
                let id = viewOrder[index]
                // The lifted tile stays at its resting place, invisible, so its drag is not torn down.
                slotIndex = slots.firstIndex(of: .tile(id)) ?? projection.ids.firstIndex(of: id)
            } else {
                slotIndex = slots.firstIndex(of: .gap)
            }
            let frame = slotIndex.map(resolved.frame(at:)) ?? .zero
            subview.place(at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY),
                          anchor: .topLeading, proposal: ProposedViewSize(frame.size))
        }
    }
}
