import Foundation

/// All tiles of the dashboard. The raw value is stored, so do not rename cases.
public enum TileID: String, CaseIterable, Identifiable, Sendable {
    case temperature, pH, chlorine, redox, filterPump, cover, light

    public var id: Self { self }

    public var isWaterValue: Bool {
        switch self {
        case .temperature, .pH, .chlorine, .redox: true
        default: false
        }
    }
}

/// The user's tile order, stored per device in UserDefaults (no iCloud sync, see `docs/SPEC.md`).
public enum TileOrder {
    public static let key = "tileOrder"
    /// Default order requested by the user: water values, then filter pump, cover, light.
    public static let defaultOrder = TileID.allCases

    /// Parses the stored value. Unknown entries are dropped, missing tiles are appended in default order,
    /// so the order survives app updates that add or remove tiles.
    public static func decode(_ stored: String) -> [TileID] {
        var order: [TileID] = []
        for raw in stored.split(separator: ",") {
            if let tile = TileID(rawValue: String(raw)), !order.contains(tile) { order.append(tile) }
        }
        return order + defaultOrder.filter { !order.contains($0) }
    }

    public static func encode(_ order: [TileID]) -> String {
        order.map(\.rawValue).joined(separator: ",")
    }

    /// Moves `tile` to the position of `target` within the full order.
    public static func move(_ tile: TileID, onto target: TileID, in order: [TileID]) -> [TileID] {
        guard tile != target, let from = order.firstIndex(of: tile), let to = order.firstIndex(of: target) else {
            return order
        }
        var result = order
        result.remove(at: from)
        result.insert(tile, at: to)
        return result
    }

    /// Applies a new order of the visible tiles to the full order: the slots the visible tiles occupy
    /// are refilled in the new order, hidden tiles keep their positions.
    public static func reordering(_ order: [TileID], visible newVisible: [TileID]) -> [TileID] {
        let visibleSet = Set(newVisible)
        var remaining = newVisible[...]
        return order.map { tile in
            guard visibleSet.contains(tile), let next = remaining.popFirst() else { return tile }
            return next
        }
    }
}
