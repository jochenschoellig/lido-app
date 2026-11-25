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
    private static let refill = "Bitte Dosiermittel nachfüllen."
    private static let service = "Bitte den Kundendienst verständigen."

    /// All messages the CompactControl S web app knows, in display order.
    public static let catalog: [PoolMessage] = [
        // Faults
        .init(id: "AlarmLeckageErkannt", severity: .fault, title: "Leckage erkannt",
              advice: "Das Aqua-Stop-Ventil wurde geschlossen, weil trotz geschlossenem Frischwasserventil Durchfluss gemessen wurde. Bitte das System auf Leckagen prüfen."),
        .init(id: "AbschaltenWegenDurchflussmangel", severity: .fault, title: "Filterpumpe wegen Durchflussmangel abgeschaltet"),
        .init(id: "AlarmMaxFrischwasserNachspeisung", severity: .fault, title: "Maximale Frischwasser-Nachspeisung überschritten"),
        .init(id: "ErrTestAquaStop1", severity: .fault, title: "Aqua-Stop-Test 1 fehlgeschlagen"),
        .init(id: "ErrTestAquaStop2", severity: .fault, title: "Aqua-Stop-Test 2 fehlgeschlagen"),
        .init(id: "pHMinAlarmEin", severity: .fault, title: "pH-Wert zu niedrig", advice: "Korrosionsgefahr. pH-Wert sofort anheben und Dosierung prüfen."),
        .init(id: "pHMaxAlarmEin", severity: .fault, title: "pH-Wert zu hoch", advice: "Desinfektion schlecht. pH-Wert sofort senken und Dosierung prüfen."),
        .init(id: "RedoxMinAlarmEin", severity: .fault, title: "Redox-Wert zu niedrig", advice: "Chlordosierung sofort prüfen."),
        .init(id: "RedoxMaxAlarmEin", severity: .fault, title: "Redox-Wert zu hoch", advice: "Chlordosierung sofort prüfen."),
        .init(id: "ChlorMinAlarmEin", severity: .fault, title: "Chlorwert zu niedrig", advice: "Desinfektion schlecht. Chlordosierung sofort prüfen."),
        .init(id: "ChlorMaxAlarmEin", severity: .fault, title: "Chlorwert zu hoch", advice: "Chlorregelung prüfen."),
        .init(id: "DurchflussmangelMesswertgeber", severity: .fault, title: "Durchflussmangel am Messwertgeber", advice: "Regelung nicht möglich. Umwälzung prüfen."),
        .init(id: "DurchflussWaechter", severity: .fault, title: "Umwälzleistung zu gering", advice: "Die Regelung wird abgeschaltet."),
        .init(id: "FilterPpeStoerung", severity: .fault, title: "Störung Filterpumpe"),
        .init(id: "Trockenlaufschutz", severity: .fault, title: "Trockenlaufschutz ausgelöst"),
        .init(id: "SpuelstopExtern", severity: .fault, title: "Filterrückspülung abgebrochen"),
        .init(id: "AbdeckungZeitueberschreitung", severity: .fault, title: "Abdeckung: Zeitüberschreitung", advice: "Die Filterpumpe ist aus."),
        .init(id: "TemperaturSicherungChlozAlarm", severity: .fault, title: "Wasser zu kalt für BlueClear-Anlage", advice: "Die BlueClear-Anlage wird abgeschaltet."),
        .init(id: "ChlorozonAnlageStoerung1", severity: .fault, title: "Störung BlueClear-Anlage 1"),
        .init(id: "ChlorozonAnlageStoerung2", severity: .fault, title: "Störung BlueClear-Anlage 2"),
        .init(id: "ChlorozonAnlageStoerung3", severity: .fault, title: "Störung BlueClear-Anlage 3"),
        .init(id: "ChlorozonAnlageStoerung4", severity: .fault, title: "Störung BlueClear-Anlage 4"),
        .init(id: "KomFehlerChlorozonAnlage1", severity: .fault, title: "Kommunikationsfehler BlueClear-Anlage 1", advice: service),
        .init(id: "KomFehlerChlorozonAnlage2", severity: .fault, title: "Kommunikationsfehler BlueClear-Anlage 2", advice: service),
        .init(id: "KomFehlerChlorozonAnlage3", severity: .fault, title: "Kommunikationsfehler BlueClear-Anlage 3", advice: service),
        .init(id: "KomFehlerChlorozonAnlage4", severity: .fault, title: "Kommunikationsfehler BlueClear-Anlage 4", advice: service),
        .init(id: "KomFehlerAnalogmodul", severity: .fault, title: "Kommunikationsfehler Analogmodul", advice: service),
        .init(id: "KomFehlerFiltersteuerung", severity: .fault, title: "Kommunikationsfehler Filtersteuerung", advice: service),
        .init(id: "KomFehlerAquaStop", severity: .fault, title: "Kommunikationsfehler Aqua-Stop", advice: service),
        .init(id: "KomFehlerRolloansteuerung", severity: .fault, title: "Kommunikationsfehler Abdeckung", advice: service),
        .init(id: "KomFehlerCompactLichtModul", severity: .fault, title: "Kommunikationsfehler Lichtmodul", advice: service),
        // Warnings
        .init(id: "ChlorozonAnlageSalzmangel1", severity: .warning, title: "BlueClear-Anlage 1: Salz nachfüllen"),
        .init(id: "ChlorozonAnlageSalzmangel2", severity: .warning, title: "BlueClear-Anlage 2: Salz nachfüllen"),
        .init(id: "ChlorozonAnlageSalzmangel3", severity: .warning, title: "BlueClear-Anlage 3: Salz nachfüllen"),
        .init(id: "ChlorozonAnlageSalzmangel4", severity: .warning, title: "BlueClear-Anlage 4: Salz nachfüllen"),
        .init(id: "DosiermittelReservePhHeben", severity: .warning, title: "Reserve pH-Heber", advice: refill),
        .init(id: "DosiermittelReservePhSenken", severity: .warning, title: "Reserve pH-Senker", advice: refill),
        .init(id: "DosiermittelReserveChlor", severity: .warning, title: "Reserve Chlor", advice: refill),
        .init(id: "DosiermittelReserveFlockung", severity: .warning, title: "Reserve Flockungsmittel", advice: refill),
        .init(id: "DosiermittelLeerPhHeben", severity: .warning, title: "pH-Heber leer", advice: refill),
        .init(id: "DosiermittelLeerPhSenken", severity: .warning, title: "pH-Senker leer", advice: refill),
        .init(id: "DosiermittelLeerChlor", severity: .warning, title: "Chlor leer", advice: refill),
    ]
}
