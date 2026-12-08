import Foundation

extension PoolState {
    /// The real snapshot captured on 2026-11-24 (winter mode, pump off).
    public static let sampleWinter: PoolState = {
        var state = PoolState()
        state.apply([
            "m_Anlagenname": .string("Schwimmbad"),
            "m_TempIst_1_2": .number(20.2), "m_TempSoll_1": .number(5.0),
            "m_pHIst": .number(6.91), "m_pHSoll": .number(7.1),
            "m_RedoxIst": .number(722), "m_RedoxSoll": .number(750),
            "m_ChlorIst": .number(0.04), "m_ChlorSoll": .number(0.5),
            "m_WasserwerteGueltig": .bool(false), "m_Redoxregelung": .bool(false),
            "m_FilteranlageBetrieb": .bool(false), "m_FilterBetriebsart": .number(2),
            "m_FilterpumpeVoruebergehendSchalten": .number(0),
            // The real program: daily 12:00-16:00, a second window without weekdays.
            "m_FilterLaufzeiten": .array([43200, 57600, 254, 46800, 86400, 0, 0, 0, 0, 2]),
            "m_HeizungEin": .bool(false), "m_MvFrischwasser": .bool(false), "m_Halblast": .bool(false),
            "m_LichtVorhanden": .bool(true), "m_LichtDimmbar": .bool(true),
            "m_Uws1SchwimmbeckenEin": .bool(false), "m_Uws1SchwimmbeckenDimmer": .number(100),
            "m_DmxLichtsteuerungVorhanden": .bool(true), "m_LichtSzene": .number(0),
            "m_AppLichtSzene": .array([0, 0, 0, 51, 255, 255, 0, 0]),
            "m_AppLichtBtnFarben": .array([255, 1, 235, 235, 255, 235, 0, 0, 228, 228, 255, 228, 0, 0, 255, 255, 0, 0,
                                           0, 0, 230, 230, 255, 230, 0, 0, 36, 255, 80, 0, 0, 0, 238, 223, 255, 223,
                                           177, 1]),
            "m_AbdeckungVorhanden": .bool(true), "m_WebAbdeckungSichtbar": .bool(true),
            "m_AppAbdeckung": .array([1, 0, 0, 0, 0, 1, 0]),
            "m_Sammelstoerung": .bool(false), "m_SammelWarnung": .bool(false),
        ])
        return state
    }()

    /// Fictional summer state with the pump running and valid water values.
    public static let sampleSummer: PoolState = {
        var state = sampleWinter
        state.apply([
            "m_TempIst_1_2": .number(28.4), "m_TempSoll_1": .number(29.0),
            "m_pHIst": .number(7.12), "m_RedoxIst": .number(745), "m_ChlorIst": .number(0.48),
            "m_WasserwerteGueltig": .bool(true), "m_FilteranlageBetrieb": .bool(true),
            "m_HeizungEin": .bool(true), "m_MvFrischwasser": .bool(true),
            "m_Uws1SchwimmbeckenEin": .bool(true),
            "m_AppAbdeckung": .array([1, 0, 0, 1, 0, 0, 0]),
            // Fictional, so the running pump always has an end time: 0-8, 8-20 and 20-24 every day.
            "m_FilterLaufzeiten": .array([0, 28800, 254, 28800, 72000, 254, 72000, 86400, 254, 2]),
        ])
        return state
    }()

    /// Filter mode "Ein" set on the controller's display: the pump runs regardless of the timer program
    /// (`FilterBetriebsart` 0, recorded on 2026-12-08). Winter values otherwise.
    public static let sampleContinuous: PoolState = {
        var state = sampleWinter
        state.apply([
            "m_FilterBetriebsart": .number(0), "m_FilteranlageBetrieb": .bool(true), "m_SbEin": .bool(true),
            "m_WasserwerteGueltig": .bool(true), "m_TempIst_1_2": .number(4.4), "m_pHIst": .number(7.21),
            "m_RedoxIst": .number(725), "m_ChlorIst": .number(0.69),
        ])
        return state
    }()

    /// Filter mode "Aus" set on the controller's display: the timer program does not start the pump
    /// (`FilterBetriebsart` 1, recorded on 2026-12-08).
    public static let sampleOffAtDisplay: PoolState = {
        var state = sampleWinter
        state.apply(["m_FilterBetriebsart": .number(1)])
        return state
    }()

    /// Fictional state with one fault and one warning.
    public static let sampleWithMessages: PoolState = {
        var state = sampleSummer
        state.apply([
            "m_Sammelstoerung": .bool(true), "m_SammelWarnung": .bool(true),
            "m_pHMaxAlarmEin": .bool(true), "m_DosiermittelReserveChlor": .bool(true),
        ])
        return state
    }()
}
