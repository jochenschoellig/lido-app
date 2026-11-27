import Foundation

/// The controller state, built from the `m_`-prefixed datapoints the controller sends.
///
/// The controller first sends a full snapshot and afterwards only changes, so the state
/// keeps all datapoints and merges every message into them (see `docs/OSPA_API.md`).
public struct PoolState: Sendable, Equatable {
    public static let datapointPrefix = "m_"

    /// Datapoints keyed by name without the `m_` prefix.
    public private(set) var datapoints: [String: DatapointValue]

    public init(datapoints: [String: DatapointValue] = [:]) {
        self.datapoints = datapoints
    }

    /// Merges one controller message. Keys without the `m_` prefix (e.g. `accessKey`) are ignored.
    public mutating func apply(_ message: [String: DatapointValue]) {
        for (key, value) in message where key.hasPrefix(Self.datapointPrefix) {
            datapoints[String(key.dropFirst(Self.datapointPrefix.count))] = value
        }
    }

    /// Merges one raw JSON message. Returns `false` if it is not a JSON object.
    @discardableResult
    public mutating func apply(json data: Data) -> Bool {
        guard let message = try? JSONDecoder().decode([String: DatapointValue].self, from: data) else {
            return false
        }
        apply(message)
        return true
    }

    public subscript(name: String) -> DatapointValue? { datapoints[name] }

    func bool(_ name: String) -> Bool { datapoints[name]?.boolValue ?? false }
    private func double(_ name: String) -> Double? { datapoints[name]?.doubleValue }
}

// MARK: - Typed accessors

extension PoolState {
    public var plantName: String? { datapoints["Anlagenname"]?.stringValue }

    /// The controller only measures correctly while water circulates (filter pump running).
    public var waterValuesValid: Bool { bool("WasserwerteGueltig") }

    public var waterTemperature: Double? { double("TempIst_1_2") }
    public var targetTemperature: Double? { double("TempSoll_1") }
    public var pH: Double? { double("pHIst") }
    public var pHTarget: Double? { double("pHSoll") }
    public var redox: Double? { double("RedoxIst") }
    public var redoxTarget: Double? { double("RedoxSoll") }
    public var chlorine: Double? { double("ChlorIst") }
    public var chlorineTarget: Double? { double("ChlorSoll") }
    public var redoxControlActive: Bool { bool("Redoxregelung") }

    public var filterRunning: Bool { bool("FilteranlageBetrieb") }
    public var heatingOn: Bool { bool("HeizungEin") }
    public var freshWaterRefilling: Bool { bool("MvFrischwasser") }
    public var halfLoad: Bool { bool("Halblast") }

    public var filterOverride: FilterOverride {
        FilterOverride(rawValue: datapoints["FilterpumpeVoruebergehendSchalten"]?.intValue ?? 0) ?? .none
    }

    public var hasLight: Bool { bool("LichtVorhanden") }
    public var lightDimmable: Bool { bool("LichtDimmbar") }
    public var lightOn: Bool { bool("Uws1SchwimmbeckenEin") }
    public var lightDimmer: Int { datapoints["Uws1SchwimmbeckenDimmer"]?.intValue ?? 100 }

    public var hasCover: Bool { bool("AbdeckungVorhanden") && bool("WebAbdeckungSichtbar") }
    public var cover: CoverStatus { CoverStatus(raw: datapoints["AppAbdeckung"]?.arrayValue ?? []) }

    public var hasCollectiveFault: Bool { bool("Sammelstoerung") }
    public var hasCollectiveWarning: Bool { bool("SammelWarnung") }

    /// Active messages, faults first.
    public var activeMessages: [PoolMessage] {
        PoolMessage.catalog
            .filter { bool($0.id) }
            .sorted { $0.severity > $1.severity }
    }
}

/// Temporary manual override of the filter pump (`FilterpumpeVoruebergehendSchalten`).
public enum FilterOverride: Int, Sendable {
    case none = 0
    case temporarilyOn = 1
    case temporarilyOff = 2
}

/// Cover state from `AppAbdeckung`. Semantics partly inferred from the web app, see `docs/OSPA_API.md`.
public struct CoverStatus: Sendable, Equatable {
    public let raw: [Double]

    public init(raw: [Double]) { self.raw = raw }

    private func flag(_ index: Int) -> Bool { raw.indices.contains(index) && raw[index] != 0 }

    public var opening: Bool { flag(2) }
    public var closing: Bool { flag(4) }
    public var isMoving: Bool { opening || closing }
    /// Best guess: the web app highlights the "open" button.
    public var isOpen: Bool { flag(3) }
    /// Best guess: the web app highlights the "close" button.
    public var isClosed: Bool { flag(5) }

    public enum Position: Sendable, Equatable {
        case opening, closing, open, closed
        /// Neither moving nor at an end position, e.g. after a stop (assumed).
        case between
    }

    public var position: Position {
        if opening { return .opening }
        if closing { return .closing }
        if isOpen { return .open }
        if isClosed { return .closed }
        return .between
    }

    /// The assumed end state after a movement, for the demo mode: `[3]` after opening, `[5]` after closing.
    public static let openState: [Double] = [1, 0, 0, 1, 0, 0, 0]
    public static let closedState: [Double] = [1, 0, 0, 0, 0, 1, 0]
}

extension PoolState {
    /// Why the cover must not be moved, from the controller's own fault messages (safety concept, rule 1).
    public var coverFault: String? {
        if bool("KomFehlerRolloansteuerung") { return "Störung der Rollladensteuerung" }
        if bool("AbdeckungZeitueberschreitung") { return "Zeitüberschreitung der Abdeckung" }
        return nil
    }
}
