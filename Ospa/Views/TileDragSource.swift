#if os(iOS)
import SwiftUI
import UIKit

// Native drag and drop for the tiles on iOS, modeled on Crest's `BrowserMobileDragSource`.
//
// SwiftUI's `onDrag` reported the wrong tile after the grid had been reordered once, and `onDrop` did not
// accept drags started from UIKit. So, like Crest, the tiles and the grid only carry invisible anchor views
// that know their current frame. One `UIDragInteraction` and one `UIDropInteraction` on the dashboard's
// scroll view look up the anchor under the finger. The anchors never receive touches, so taps and
// scrolling are left alone.

/// Drag source anchor for one tile.
struct TileDragSource<Preview: View>: UIViewRepresentable {
    let id: String
    let begin: () -> Void
    let ended: () -> Void
    @ViewBuilder let preview: () -> Preview

    func makeUIView(context: Context) -> TileDragAnchor {
        let view = TileDragAnchor()
        updateUIView(view, context: context)
        return view
    }

    func updateUIView(_ view: TileDragAnchor, context: Context) {
        view.id = id
        view.begin = begin
        view.ended = ended
        let environment = context.environment
        view.makePreview = { scale in
            let renderer = ImageRenderer(content: preview().environment(\.self, environment))
            renderer.scale = scale
            return renderer.uiImage
        }
        view.connect()
    }
}

/// Drop target anchor for the whole grid. Locations are reported in the anchor's (= the grid's) coordinates.
struct TileDropTarget: UIViewRepresentable {
    let update: (CGPoint) -> Void
    let perform: (CGPoint) -> Void

    func makeUIView(context: Context) -> TileDropAnchor {
        let view = TileDropAnchor()
        updateUIView(view, context: context)
        return view
    }

    func updateUIView(_ view: TileDropAnchor, context: Context) {
        view.update = update
        view.perform = perform
        view.connect()
    }
}

/// Base for the anchors: never touchable, attaches itself to the router of its scroll view.
class TileAnchorView: UIView {
    fileprivate weak var router: TileDragRouter?

    init() {
        super.init(frame: .zero)
        isUserInteractionEnabled = false
        backgroundColor = .clear
    }

    required init?(coder: NSCoder) { nil }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        connect()
    }

    func connect() {
        guard let window else {
            router?.remove(self)
            router = nil
            return
        }
        // The interactions sit on the dashboard's scroll view, which receives the touches
        // (on the window, the drag session reported no touch location).
        var host: UIView = window
        var ancestor = superview
        while let view = ancestor {
            if view is UIScrollView { host = view; break }
            ancestor = view.superview
        }
        let next = TileDragRouter.forHost(host)
        guard router !== next else { return }
        router?.remove(self)
        next.add(self)
        router = next
    }

    var isHiddenInHierarchy: Bool {
        var view: UIView? = self
        while let current = view {
            if current.isHidden { return true }
            view = current.superview
        }
        return false
    }
}

final class TileDragAnchor: TileAnchorView {
    var id = ""
    var begin: (() -> Void)?
    var ended: (() -> Void)?
    var makePreview: ((CGFloat) -> UIImage?)?
}

final class TileDropAnchor: TileAnchorView {
    var update: ((CGPoint) -> Void)?
    var perform: ((CGPoint) -> Void)?
}

/// One drag and one drop interaction per scroll view, routing to the anchors.
@MainActor
final class TileDragRouter: NSObject, UIDragInteractionDelegate, UIDropInteractionDelegate {
    private static let routers = NSMapTable<UIView, TileDragRouter>.weakToStrongObjects()

    static func forHost(_ host: UIView) -> TileDragRouter {
        if let router = routers.object(forKey: host) { return router }
        let router = TileDragRouter()
        host.addInteraction(UIDragInteraction(delegate: router))
        host.addInteraction(UIDropInteraction(delegate: router))
        routers.setObject(router, forKey: host)
        return router
    }

    private let anchors = NSHashTable<TileAnchorView>.weakObjects()
    /// The tile being dragged in the current session.
    private weak var active: TileDragAnchor?

    func add(_ anchor: TileAnchorView) { anchors.add(anchor) }
    func remove(_ anchor: TileAnchorView) { anchors.remove(anchor) }

    private func visibleAnchors<A: TileAnchorView>(_ type: A.Type, in host: UIView) -> [A] {
        anchors.allObjects.compactMap { $0 as? A }.filter { $0.window === host.window && !$0.isHiddenInHierarchy }
    }

    // MARK: - Drag

    func dragInteraction(_ interaction: UIDragInteraction, itemsForBeginning session: UIDragSession) -> [UIDragItem] {
        guard let host = interaction.view, active == nil else { return [] }
        let point = session.location(in: host)
        guard let anchor = visibleAnchors(TileDragAnchor.self, in: host)
            .first(where: { $0.convert($0.bounds, to: host).contains(point) }) else { return [] }
        active = anchor
        anchor.begin?()
        let item = UIDragItem(itemProvider: NSItemProvider(object: anchor.id as NSString))
        item.localObject = anchor.id
        return [item]
    }

    func dragInteraction(_ interaction: UIDragInteraction, previewForLifting item: UIDragItem,
                         session: UIDragSession) -> UITargetedDragPreview? {
        guard let anchor = active, let host = interaction.view,
              let image = anchor.makePreview?(host.traitCollection.displayScale) else { return nil }
        let imageView = UIImageView(image: image)
        imageView.frame = CGRect(origin: .zero, size: image.size)
        let parameters = UIDragPreviewParameters()
        parameters.backgroundColor = .clear
        parameters.visiblePath = UIBezierPath(roundedRect: imageView.bounds, cornerRadius: OspaStyle.tileCornerRadius)
        let frame = anchor.convert(anchor.bounds, to: host)
        let target = UIDragPreviewTarget(container: host, center: CGPoint(x: frame.midX, y: frame.midY))
        return UITargetedDragPreview(view: imageView, parameters: parameters, target: target)
    }

    func dragInteraction(_ interaction: UIDragInteraction,
                         sessionIsRestrictedToDraggingApplication session: UIDragSession) -> Bool { true }

    func dragInteraction(_ interaction: UIDragInteraction, sessionAllowsMoveOperation session: UIDragSession) -> Bool {
        true
    }

    func dragInteraction(_ interaction: UIDragInteraction, session: UIDragSession, didEndWith operation: UIDropOperation) {
        // Reliable end: also a drag that was cancelled or dropped outside the grid ends here.
        active?.ended?()
        active = nil
    }

    // MARK: - Drop

    /// The grid under the finger, or the nearest one: a drop just above or below the grid (e.g. at the top
    /// edge while it scrolls) still lands in the nearest slot.
    private func dropTarget(for session: UIDropSession, in host: UIView) -> (TileDropAnchor, CGPoint)? {
        let anchors = visibleAnchors(TileDropAnchor.self, in: host)
        let located = anchors.map { ($0, session.location(in: $0)) }
        return located.first { $0.0.bounds.contains($0.1) }
            ?? located.min { distance($0.1, to: $0.0.bounds) < distance($1.1, to: $1.0.bounds) }
    }

    private func distance(_ point: CGPoint, to rect: CGRect) -> CGFloat {
        let dx = max(rect.minX - point.x, 0, point.x - rect.maxX)
        let dy = max(rect.minY - point.y, 0, point.y - rect.maxY)
        return hypot(dx, dy)
    }

    func dropInteraction(_ interaction: UIDropInteraction, canHandle session: UIDropSession) -> Bool {
        session.localDragSession != nil && active != nil
    }

    func dropInteraction(_ interaction: UIDropInteraction, sessionDidUpdate session: UIDropSession) -> UIDropProposal {
        guard let host = interaction.view, let (anchor, point) = dropTarget(for: session, in: host) else {
            return UIDropProposal(operation: .cancel)
        }
        anchor.update?(point)
        return UIDropProposal(operation: .move)
    }

    func dropInteraction(_ interaction: UIDropInteraction, performDrop session: UIDropSession) {
        guard let host = interaction.view, let (anchor, point) = dropTarget(for: session, in: host) else { return }
        anchor.perform?(point)
    }
}

extension View {
    /// Makes the view a native drag source; see `TileDragSource`.
    func tileDragSource<Preview: View>(id: String, begin: @escaping () -> Void, ended: @escaping () -> Void,
                                       @ViewBuilder preview: @escaping () -> Preview) -> some View {
        background(TileDragSource(id: id, begin: begin, ended: ended, preview: preview))
    }

    /// Makes the view the drop target of the tile drags; see `TileDragSource`.
    func tileDropTarget(update: @escaping (CGPoint) -> Void, perform: @escaping (CGPoint) -> Void) -> some View {
        background(TileDropTarget(update: update, perform: perform))
    }
}
#endif
