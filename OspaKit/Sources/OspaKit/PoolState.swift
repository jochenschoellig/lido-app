import Foundation

/// The controller state, built from the `m_`-prefixed datapoints the controller sends.
///
/// The controller first sends a full snapshot and afterwards only changes, so the state
/// keeps all datapoints and merges every message into them (see `docs/OSPA_API.md`).
public struct PoolState: Sendable, Equatable {
    public static let datapointPrefix = "m_"

    /// Datapoints keyed by name without the `m_` prefix.
    public private(set) var datapoints: [String: DatapointValue]
    /// How many cover button presses the controller has reported since this state was created (see `apply`).
    public private(set) var coverPressReports = 0

    public init(datapoints: [String: DatapointValue] = [:]) {
        self.datapoints = datapoints
    }

    /// Merges one controller message. Keys without the `m_` prefix (e.g. `accessKey`) are ignored.
    public mutating func apply(_ message: [String: DatapointValue]) {
        for (key, value) in message where key.hasPrefix(Self.datapointPrefix) {
            datapoints[String(key.dropFirst(Self.datapointPrefix.count))] = value
        }
        // A button press on the cover arrives as a message of its own, also when the value does not change
        // (observed 2026-11-28). The full state that every login triggers also carries `AppAbdeckung`, but
        // together with `AbdeckungVorhanden`, so it does not count.
        if message["m_AppAbdeckung"] != nil, message["m_AbdeckungVorhanden"] == nil {
            coverPressReports += 1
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

/// Cover state from `AppAbdeckung`.
///
/// Recorded on 2026-11-28 while the cover was opened, closed and stopped from the web app: the controller only
/// reports the **last button pressed**, at once: `[3]` = "open", `[5]` = "close", neither after the web app's
/// stop button. It reports no movement (`[2]` and `[4]` were never set), no end position and no position. The web
/// app's stop button does not stop the cover; pressing the same direction a second time does.
public struct CoverStatus: Sendable, Equatable {
    public let raw: [Double]

    public init(raw: [Double]) { self.raw = raw }

    private func flag(_ index: Int) -> Bool { raw.indices.contains(index) && raw[index] != 0 }

    public enum Button: Sendable, Equatable {
        case open, close
        /// Neither direction, after the web app's stop button (which does not stop the cover).
        case none
    }

    public var lastButton: Button {
        if flag(3) { return .open }
        if flag(5) { return .close }
        return .none
    }

    /// The value the controller reports after an "open" or "close" press.
    public static let openPressed: [Double] = [1, 0, 0, 1, 0, 0, 0]
    public static let closePressed: [Double] = [1, 0, 0, 0, 0, 1, 0]
}

extension PoolState {
    /// Why the cover must not be moved, from the controller's own fault messages (safety concept, rule 1).
    public var coverFault: String? {
        if bool("KomFehlerRolloansteuerung") { return String(localized: "Störung der Rollladensteuerung", bundle: .module) }
        if bool("AbdeckungZeitueberschreitung") { return String(localized: "Zeitüberschreitung der Abdeckung", bundle: .module) }
        return nil
    }
}
