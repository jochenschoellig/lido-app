import Foundation

/// A warning or fault the controller reports as a boolean datapoint.
public struct PoolMessage: Sendable, Hashable, Identifiable {
    public enum Severity: Sendable, Hashable, Comparable {
        case warning
        case fault
    }

    /// Datapoint name without the `m_` prefix, e.g. `AlarmLeckageErkannt`.
    public let id: String
    public let severity: Severity
    public let title: String
    public let advice: String?

    public init(id: String, severity: Severity, title: String, advice: String? = nil) {
        self.id = id
        self.severity = severity
        self.title = title
        self.advice = advice
    }
}

extension PoolMessage {
    private static let refill = String(localized: "Bitte Dosiermittel nachfüllen.", bundle: .module)
    private static let service = String(localized: "Bitte den Kundendienst verständigen.", bundle: .module)

    /// All messages the CompactControl S web app knows, in display order. Titles and advice are localized
    /// (`Localizable.xcstrings` in this package, German source).
    public static let catalog: [PoolMessage] = [
        // Faults
        .init(id: "AlarmLeckageErkannt", severity: .fault, title: String(localized: "Leckage erkannt", bundle: .module),
              advice: String(localized: "Das Aqua-Stop-Ventil wurde geschlossen, weil trotz geschlossenem Frischwasserventil Durchfluss gemessen wurde. Bitte das System auf Leckagen prüfen.", bundle: .module)),
        .init(id: "AbschaltenWegenDurchflussmangel", severity: .fault, title: String(localized: "Filterpumpe wegen Durchflussmangel abgeschaltet", bundle: .module)),
        .init(id: "AlarmMaxFrischwasserNachspeisung", severity: .fault, title: String(localized: "Maximale Frischwasser-Nachspeisung überschritten", bundle: .module)),
        .init(id: "ErrTestAquaStop1", severity: .fault, title: String(localized: "Aqua-Stop-Test 1 fehlgeschlagen", bundle: .module)),
        .init(id: "ErrTestAquaStop2", severity: .fault, title: String(localized: "Aqua-Stop-Test 2 fehlgeschlagen", bundle: .module)),
        .init(id: "pHMinAlarmEin", severity: .fault, title: String(localized: "pH-Wert zu niedrig", bundle: .module), advice: String(localized: "Korrosionsgefahr. pH-Wert sofort anheben und Dosierung prüfen.", bundle: .module)),
        .init(id: "pHMaxAlarmEin", severity: .fault, title: String(localized: "pH-Wert zu hoch", bundle: .module), advice: String(localized: "Desinfektion schlecht. pH-Wert sofort senken und Dosierung prüfen.", bundle: .module)),
        .init(id: "RedoxMinAlarmEin", severity: .fault, title: String(localized: "Redox-Wert zu niedrig", bundle: .module), advice: String(localized: "Chlordosierung sofort prüfen.", bundle: .module)),
        .init(id: "RedoxMaxAlarmEin", severity: .fault, title: String(localized: "Redox-Wert zu hoch", bundle: .module), advice: String(localized: "Chlordosierung sofort prüfen.", bundle: .module)),
        .init(id: "ChlorMinAlarmEin", severity: .fault, title: String(localized: "Chlorwert zu niedrig", bundle: .module), advice: String(localized: "Desinfektion schlecht. Chlordosierung sofort prüfen.", bundle: .module)),
        .init(id: "ChlorMaxAlarmEin", severity: .fault, title: String(localized: "Chlorwert zu hoch", bundle: .module), advice: String(localized: "Chlorregelung prüfen.", bundle: .module)),
        .init(id: "DurchflussmangelMesswertgeber", severity: .fault, title: String(localized: "Durchflussmangel am Messwertgeber", bundle: .module), advice: String(localized: "Regelung nicht möglich. Umwälzung prüfen.", bundle: .module)),
        .init(id: "DurchflussWaechter", severity: .fault, title: String(localized: "Umwälzleistung zu gering", bundle: .module), advice: String(localized: "Die Regelung wird abgeschaltet.", bundle: .module)),
        .init(id: "FilterPpeStoerung", severity: .fault, title: String(localized: "Störung Filterpumpe", bundle: .module)),
        .init(id: "Trockenlaufschutz", severity: .fault, title: String(localized: "Trockenlaufschutz ausgelöst", bundle: .module)),
        .init(id: "SpuelstopExtern", severity: .fault, title: String(localized: "Filterrückspülung abgebrochen", bundle: .module)),
        .init(id: "AbdeckungZeitueberschreitung", severity: .fault, title: String(localized: "Abdeckung: Zeitüberschreitung", bundle: .module), advice: String(localized: "Die Filterpumpe ist aus.", bundle: .module)),
        .init(id: "TemperaturSicherungChlozAlarm", severity: .fault, title: String(localized: "Wasser zu kalt für BlueClear-Anlage", bundle: .module), advice: String(localized: "Die BlueClear-Anlage wird abgeschaltet.", bundle: .module)),
        .init(id: "ChlorozonAnlageStoerung1", severity: .fault, title: String(localized: "Störung BlueClear-Anlage 1", bundle: .module)),
        .init(id: "ChlorozonAnlageStoerung2", severity: .fault, title: String(localized: "Störung BlueClear-Anlage 2", bundle: .module)),
        .init(id: "ChlorozonAnlageStoerung3", severity: .fault, title: String(localized: "Störung BlueClear-Anlage 3", bundle: .module)),
        .init(id: "ChlorozonAnlageStoerung4", severity: .fault, title: String(localized: "Störung BlueClear-Anlage 4", bundle: .module)),
        .init(id: "KomFehlerChlorozonAnlage1", severity: .fault, title: String(localized: "Kommunikationsfehler BlueClear-Anlage 1", bundle: .module), advice: service),
        .init(id: "KomFehlerChlorozonAnlage2", severity: .fault, title: String(localized: "Kommunikationsfehler BlueClear-Anlage 2", bundle: .module), advice: service),
        .init(id: "KomFehlerChlorozonAnlage3", severity: .fault, title: String(localized: "Kommunikationsfehler BlueClear-Anlage 3", bundle: .module), advice: service),
        .init(id: "KomFehlerChlorozonAnlage4", severity: .fault, title: String(localized: "Kommunikationsfehler BlueClear-Anlage 4", bundle: .module), advice: service),
        .init(id: "KomFehlerAnalogmodul", severity: .fault, title: String(localized: "Kommunikationsfehler Analogmodul", bundle: .module), advice: service),
        .init(id: "KomFehlerFiltersteuerung", severity: .fault, title: String(localized: "Kommunikationsfehler Filtersteuerung", bundle: .module), advice: service),
        .init(id: "KomFehlerAquaStop", severity: .fault, title: String(localized: "Kommunikationsfehler Aqua-Stop", bundle: .module), advice: service),
        .init(id: "KomFehlerRolloansteuerung", severity: .fault, title: String(localized: "Kommunikationsfehler Abdeckung", bundle: .module), advice: service),
        .init(id: "KomFehlerCompactLichtModul", severity: .fault, title: String(localized: "Kommunikationsfehler Lichtmodul", bundle: .module), advice: service),
        // Warnings
        .init(id: "ChlorozonAnlageSalzmangel1", severity: .warning, title: String(localized: "BlueClear-Anlage 1: Salz nachfüllen", bundle: .module)),
        .init(id: "ChlorozonAnlageSalzmangel2", severity: .warning, title: String(localized: "BlueClear-Anlage 2: Salz nachfüllen", bundle: .module)),
        .init(id: "ChlorozonAnlageSalzmangel3", severity: .warning, title: String(localized: "BlueClear-Anlage 3: Salz nachfüllen", bundle: .module)),
        .init(id: "ChlorozonAnlageSalzmangel4", severity: .warning, title: String(localized: "BlueClear-Anlage 4: Salz nachfüllen", bundle: .module)),
        .init(id: "DosiermittelReservePhHeben", severity: .warning, title: String(localized: "Reserve pH-Heber", bundle: .module), advice: refill),
        .init(id: "DosiermittelReservePhSenken", severity: .warning, title: String(localized: "Reserve pH-Senker", bundle: .module), advice: refill),
        .init(id: "DosiermittelReserveChlor", severity: .warning, title: String(localized: "Reserve Chlor", bundle: .module), advice: refill),
        .init(id: "DosiermittelReserveFlockung", severity: .warning, title: String(localized: "Reserve Flockungsmittel", bundle: .module), advice: refill),
        .init(id: "DosiermittelLeerPhHeben", severity: .warning, title: String(localized: "pH-Heber leer", bundle: .module), advice: refill),
        .init(id: "DosiermittelLeerPhSenken", severity: .warning, title: String(localized: "pH-Senker leer", bundle: .module), advice: refill),
        .init(id: "DosiermittelLeerChlor", severity: .warning, title: String(localized: "Chlor leer", bundle: .module), advice: refill),
    ]
}
