# Ospa – Schnittstelle der Poolsteuerung (interne Notizen)

> **Die vollständige, öffentliche Referenz steht auf Englisch in [`docs/api/ospa-compactcontrol-websocket-api.md`](api/ospa-compactcontrol-websocket-api.md).** Sie ist ohne persönliche Daten geschrieben und für die Veröffentlichung in einem eigenen Projekt gedacht. Neue Erkenntnisse kommen zuerst dorthin. Diese Datei sammelt nur, was diese Anlage betrifft: Mitschnitte, Werkzeuge und den Verlauf der Untersuchung. Die Mitschnitte (`captures/…`) liegen nur lokal und sind seit 2026-11-30 nicht mehr im Repo (`.gitignore`).


Hier steht alles, was wir über die Schnittstelle der Ospa-Steuerung herausgefunden haben. Eine offizielle API-Doku ist nicht bekannt. Die Angaben stammen aus dem Reverse Engineering der Web-App (Stand 2026-11-24).

## Gerät
- Modell: **Ospa-CompactControl® Web S** (Angabe des Nutzers)
- Adresse im LAN: feste IP-Adresse im Heimnetz (steht in den Einstellungen der App, nicht im Repo). Mac und Steuerung liegen im selben Netz.
- HTTP-Server meldet sich als `Server: CPU482` und liefert die Dateien gzip-komprimiert aus (`Content-Encoding: gzip`, auch ohne `Accept-Encoding`, deshalb `curl --compressed`)
- Web-App „Ospa Webapp“ v2.0.0 („CCS“), Build vom 2023-03-08. Gebaut mit Quasar/Vue 3, Pinia und `vue-native-websocket-vue3`. Die Rechtsangaben in „Über“ nennen die Ospa Schwimmbadtechnik aus Mutlangen (Registergericht Ulm).

## Transport
- Der HTTP-Server liefert **nur die statische Web-App** aus (`/`, `/assets/*.js|css`, `/manifest.json`, `/icons/*`). Es gibt keine REST-API.
- Alle Daten und Befehle laufen über **einen WebSocket**: `ws://<IP der Steuerung>:56525/user` (Klartext, ohne TLS)
- Nachrichten sind JSON-Objekte in Textframes.
- Die Web-App sendet alle 10 s einen Heartbeat: `{"code":200,"msg":"heartbeat"}`
- Bei einem Verbindungsabbruch verbindet sich die Web-App alle 3 s neu, ohne Versuchslimit.

## Authentifizierung (Challenge-Response)
1. Nach dem Verbindungsaufbau schickt die Steuerung sofort `{"accessKey":"848873933"}`. Der Wert ist eine Zufallszahl als String, die sich pro Verbindung ändert.
2. Der Client antwortet mit `{"accessKeyBack": hex(SHA1(accessKey + passwort))}`. accessKey und Passwort werden dabei als Strings direkt aneinandergehängt (CryptoJS `SHA1(...).toString()`, also Hex in Kleinbuchstaben).
3. Die Steuerung antwortet mit `{"accessAllowed": true|false}`.
4. Danach kommen Zustandsdaten (siehe unten). Die Web-App speichert das Passwort auf Wunsch im Klartext unter `localStorage["ospawapppw"]`.

**Bei dieser Anlage ist kein Passwort gesetzt.** `SHA1(accessKey + "")` wird akzeptiert (`accessAllowed: true`, verifiziert am 2026-11-24). Ohne gespeichertes Passwort macht die Web-App beim Laden genau das, deshalb muss sich der Nutzer nie anmelden. Die App sollte trotzdem ein optionales Passwort unterstützen.

## Zustandsnachrichten (Steuerung → Client)
- Direkt nach `accessAllowed` schickt die Steuerung einen **Komplettzustand** in zwei Nachrichten (42 + 35 Felder, innerhalb von ca. 40 ms). Mitschnitt: `captures/2026-11-24_login_snapshot.json`. In den folgenden 30 s kam bei ruhender Anlage keine weitere Nachricht, danach kommen also offenbar nur Änderungen.
- JSON-Objekte, deren Schlüssel mit `m_` beginnen, z. B. `{"m_TempIst_1_2": 31.7}`. Die Web-App entfernt das Präfix (`key.substring(2)`) und schreibt den Wert in ihren Store. Vermutlich kommen nur Änderungen (Delta-Updates), das ist noch zu prüfen.
- `m_SysSprache` legt die Sprache fest: 0 de-DE, 1 en-US, 2 fr, 3 it, 4 es, 5 ru, 6 nl-NL, 7 tr, 8 nl-BE

### Felder im Komplettzustand, die im Default-State der Web-App fehlen
| Feld | Wert am 2026-11-24 | Vermutung |
|---|---|---|
| `SbEin` | false | Schwimmbad bzw. Badebetrieb an |
| `FilteranlageBetrieb` | false | Filteranlage läuft |
| `FilterBetriebsart` | 2 | Filtermodus (Enum, noch zu klären) |
| `FilterLaufzeiten` | `[43200,57600,254,46800,86400,0,0,0,0,2]` | **Filter-Zeitprogramm**: drei Fenster aus je `[Start, Ende, Wochentags-Bitmaske]` in Sekunden seit Mitternacht, dazu ein letzter Wert (Bedeutung offen, immer 2). Hier Fenster 1 von 12:00 bis 16:00 mit Maske 254 (Bits 1–7, alle Tage). Fenster 2 (13:00–24:00) hat Maske 0 und ist damit inaktiv. **Vom Nutzer am Display bestätigt** (2026-11-25): Die Pumpe läuft täglich von 12:00 bis 16:00. Welches Bit welcher Wochentag ist, ist noch offen. Die Web-App zeigt das Zeitprogramm nicht an. |
| `HeizungEin` | false | Heizung aktiv |

Zustand am 2026-11-24 (Winterbetrieb?): Wasser 20,2 °C, Soll **5,0 °C**, `WasserwerteGueltig=false`, Filter aus, Licht aus (Dimmer 100), Abdeckung `[1,0,0,0,0,1,0]`, Anlagenname „Schwimmbad“.

### Bekannte Felder (aus dem Default-State der Web-App)
| Feld | Bedeutung (vermutet) | Beispiel |
|---|---|---|
| `TempIst_1_2` | Wassertemperatur Ist in °C | 31.7 |
| `TempSoll_1`, `TempSoll_2` | Solltemperaturen | 32, 35 |
| `RaumTempIst` | Raumtemperatur | 28.8 |
| `pHIst`, `pHSoll` | pH-Wert | 7.17 |
| `RedoxIst`, `RedoxSoll` | Redox in mV | 704 |
| `ChlorIst`, `ChlorSoll` | Chlor in mg/l | 0.3 |
| `WasserwerteGueltig` | Messwerte gültig. Bei `false` zeigt die Web-App „-----“ | |
| `Redoxregelung` | Redoxregelung aktiv | |
| `Halblast`, `MvFrischwasser` | Halblastbetrieb, Frischwasserventil offen | |
| `FilterpumpeVoruebergehendSchalten` | Filterpumpe vorübergehend schalten (Modus) | |
| `LichtVorhanden`, `LichtDimmbar`, `Uws1SchwimmbeckenEin`, `Uws1SchwimmbeckenDimmer` | Unterwasserscheinwerfer: vorhanden, dimmbar, an/aus, Dimmwert 0–100 | |
| `DmxLichtsteuerungVorhanden`, `AppLichtSzene`, `AppLichtBtnFarben`, `LichtSzene` | DMX-Lichtszenen | |
| `AbdeckungVorhanden`, `WebAbdeckungSichtbar`, `AppAbdeckung` | Abdeckung (Rollladen). `AppAbdeckung` meldet nur den zuletzt gedrückten Knopf: `[3]` = Öffnen, `[5]` = Schließen (Mitschnitt 2026-11-28) | |
| `MitWasserspeicher`, `RinneEin` | Wasserspeicher bzw. Rinnenreinigung | |
| `Anlagenname` | Name der Anlage im Header | |
| `Sammelstoerung`, `SammelWarnung` | Sammelmeldung für Störung bzw. Warnung | |

Meldungen (boolesche Felder, `true` = aktiv):
- **Warnungen**: `ChlorozonAnlageSalzmangel1–4`, `DosiermittelReservePhHeben/PhSenken/Chlor/Flockung`, `DosiermittelLeerPhHeben/PhSenken/Chlor`
- **Störungen**: `AbschaltenWegenDurchflussmangel`, `AlarmMaxFrischwasserNachspeisung`, `AlarmLeckageErkannt`, `ErrTestAquaStop1/2`, `pHMin/MaxAlarmEin`, `RedoxMin/MaxAlarmEin`, `ChlorMin/MaxAlarmEin`, `DurchflussmangelMesswertgeber`, `ChlorozonAnlageStoerung1–4`, `KomFehler…` (Chlorozon 1–4, Analogmodul, Filtersteuerung, AquaStop, Rolloansteuerung, CompactLichtModul), `AbdeckungZeitueberschreitung`, `Trockenlaufschutz`, `SpuelstopExtern`, `DurchflussWaechter`, `FilterPpeStoerung`, `TemperaturSicherungChlozAlarm`

## Befehle (Client → Steuerung) ⚠️ schalten echte Geräte
Nur nach Rücksprache mit dem Nutzer senden. Alle Befehle stammen aus dem Code der Web-App und sind noch **ungetestet**.
| Aktion | Nachricht |
|---|---|
| Licht an/aus | `{"m_Uws1SchwimmbeckenEin": true/false}` |
| Licht dimmen | `{"m_Uws1SchwimmbeckenDimmer": 0–100}` |
| Abdeckung öffnen | `{"m_AppAbdeckung":[1,2,1,0,0,0,15684]}` |
| Abdeckung schließen | `{"m_AppAbdeckung":[1,2,0,0,1,0,23547861]}` |
| Abdeckung stoppen | `{"m_AppAbdeckung":[1,1,0,0,0,0,0]}`, **wirkt nicht** (nur die Knöpfe ändern sich). Anhalten = dieselbe Richtung noch einmal senden |
| Filterpumpe vorübergehend schalten | `{"m_FilterpumpeVoruebergehendSchalten": n}`. Sendet man den aktuell aktiven Wert noch einmal, schickt die Web-App 0 (Umschalter). |
| Rinnenreinigung | `{"m_RinneEin": value}` |
| Lichtszene: abrufen / wählen / setzen / speichern / abbrechen | `{"m_AppLichtSzene":[szene, op, …6 Werte]}` mit op 0 = abrufen, 1 = wählen, 2 = setzen, 3 = speichern, 4 = abbrechen |

| Solltemperatur setzen | `{"m_TempSoll_1": 28.0}`. Schrittweite 0,2 °C, Bereich 3–38 °C (Einstellungen) bzw. 8–38 °C (Wasserwerte-Kachel). Der Dialog (`SettingsDialog`) sendet erst bei „OK“ per `JSON.stringify`, also `28` statt `28.0`; „Abbrechen“ sendet den alten Wert noch einmal. Die Web-App addiert die Schritte als Gleitkommazahl und kann daher Werte wie `28.200000000000003` senden. Die App rundet auf eine Nachkommastelle. **Live geprüft am 2026-11-26** (Freigabe des Nutzers, Pumpe aus): `{"m_TempSoll_1":5.2}` und zurück `{"m_TempSoll_1":5}` wurden nach 0,2–0,3 s als Delta `{"m_TempSoll_1":5.2}` bzw. `5.0` zurückgemeldet. Auch eine Ganzzahl wird angenommen und als Gleitkommazahl gemeldet. |
| Filterpumpe vorübergehend EIN / AUS | `{"m_FilterpumpeVoruebergehendSchalten": 1}` bzw. `2`, zurück auf Automatik mit `0`. Nur aktiv, wenn `FilterBetriebsart == 2`, sonst zeigt die Web-App „Uhr nötig“. |
| Rinnenreinigung starten | `{"m_RinneEin": 1}` (nur wenn `MitWasserspeicher`) |
| Alarme quittieren | `{"m_AlarmLeckageErkannt":0}`, `{"m_ErrTestAquaStop1":0}`, `{"m_ErrTestAquaStop2":0}`, `{"m_AlarmMaxFrischwasserNachspeisung":0}`, `{"m_AbschaltenWegenDurchflussmangel":0}` (Dialog „NewMessage“) |

### Generisches Schreibprinzip
`SettingsDialog` baut die Nachricht allgemein als `{"m_" + datapoint: wert}`. Lesen und Schreiben nutzen also dieselben Datenpunktnamen. Die Web-App schreibt aber nur die oben genannten. **Ob die Steuerung Schreibzugriffe auf andere Datenpunkte annimmt** (z. B. `pHSoll`, `RedoxSoll`, `ChlorSoll`, `FilterBetriebsart`, `FilterLaufzeiten`, `HeizungEin`, `SbEin`), ist unbekannt und lässt sich nur durch Ausprobieren klären. Das ist ohne ausdrückliche Freigabe des Nutzers verboten. Mögliche Folgen: Der Wert wird ignoriert, zurückgesetzt oder tatsächlich übernommen, was die Wasserchemie bzw. den Filterbetrieb beeinflussen kann.

### Gerätevarianten im Web-App-Code
Die Web-App enthält drei Gerätemodelle und wird per Build-Konstante auf eines festgelegt: `CCS` (CompactControl S, **unser Gerät**, aktiv in diesem Build), `CPR` und `BC` (vermutlich BlueControl, eine größere Anlage mit Attraktionen, PowerSwim-Trainingsprogrammen, Klima/Raumfeuchte, Bodensauger, zweitem Scheinwerfer, Wärmepumpe). Die Felder der anderen Varianten liefert unsere Steuerung **nicht**: Der Komplettzustand enthält genau die 77 Felder des CCS-Modells. Versteckte Zusatzfunktionen dieser Varianten sind bei uns also nicht zu erwarten.

## Andere Zugänge (Recherche 2026-11-24)
- Offene Ports der Steuerung (nur Verbindungstest): 80 (Web-App) und 56525 (WebSocket). Geschlossen sind 443, 502 (Modbus TCP) und 1883 (MQTT).
- Im Home-Assistant-Forum gibt es den Thread „OSPA Pool Water Condition Monitor“ (https://community.home-assistant.io/t/ospa-pool-water-condition-monitor/884000). Ein Nutzer liest dort den WebSocket per Skript aus und schickt die Werte an MQTT. Ein anderer nutzt Modbus TCP über ein separates **OSPA-Gateway**, das wir nicht haben (Port 502 geschlossen).
- Eine offizielle Home-Assistant-Integration für Ospa gibt es nicht.

## Werkzeuge
- `tools/ws_listen.py`: passiver WebSocket-Mitschnitt ohne Login, sendet keine Anwendungsdaten
- `tools/ws_login_listen.py`: Login wie die Web-App (Passwort optional über `OSPA_PW`), dazu Heartbeat und Mitschnitt. Das Skript verweigert das Senden von `m_…`-Befehlen.
  Aufruf: `python3 -I tools/ws_login_listen.py <IP der Steuerung> 56525 /user <sekunden> <ausgabe.json>`

## Beobachtungen vom 2026-11-25
- **Mehrere Clients gleichzeitig** funktionieren: Ein zweiter Client konnte sich parallel anmelden, der erste blieb verbunden.
- **Komplettzustand an alle**: Meldet sich ein weiterer Client an, bekommen **alle** verbundenen Clients den Komplettzustand (beide Nachrichten) erneut. Clients müssen also jederzeit mit vollständigen Zuständen rechnen, nicht nur mit Deltas.
- **`accessKey` ist nicht zufällig**, sondern steigt monoton: 848873933 (24.11.), 848874177 (24.11., ca. 4 min später), 848958386 (25.11. 21:46). Die Differenz von 84453 in etwa 23,5 h passt zu einem Sekundenzähler (Laufzeit oder Uhrzeit). Für die Sicherheit heißt das: Die Challenge ist vorhersagbar. Bei dieser Anlage ohne Passwort spielt das keine Rolle.
- Langzeit-Mitschnitt vom 2026-11-25 21:46 bis 2026-11-26 14:04: `captures/2026-11-25_long_recording.jsonl` (Werkzeug `tools/ws_record.py`, JSON Lines, verbindet bei Abbruch neu).

## Licht-Test vom 2026-11-26 (Nutzer bedient die Web-App, wir lesen mit)
- 07:50:19 Komplettzustand (Login der Web-App), 07:50:22 Licht an, 07:50:33 aus, danach Szenen 2 (Gelb), 5 (Farbwechsel), 0, 4 (Grün), 0, 07:51:06 an, Szenen 2, 4, 0, 07:51:22 aus
- Der Nutzer hat die Farben bestätigt. Ergebnis in der englischen Doku, Abschnitt 7.4.1: `AppLichtSzene` = `[Szene, Operation, R, G, B, W, Geschwindigkeit, Modus]`.
- Das Licht ist RGBW-fähig und hat einen Farbwechselmodus. Das Menü der Web-App dafür findet der Nutzer kompliziert (wichtig für M4).

## Pumpentest vom 2026-11-26 (Nutzer schaltet in der Web-App „Vorübergehend einschalten“)
- 08:52:02 `FilterpumpeVoruebergehendSchalten: 1`, 08:52:04 `SbEin` und `FilteranlageBetrieb` true, 08:52:05 `WasserwerteGueltig` true und alle Werte
- Wassertemperatur 21,0 °C (Wasser im Technikraum) fällt in etwa 3 Minuten auf rund 6 °C (echte Beckentemperatur im Winter). pH steigt von 6,80 auf über 7,2, Chlor steigt kurz auf 0,49 mg/l und fällt dann wieder.
- Werte kommen etwa im Sekundentakt. Komplettzustände um 08:32:01, 08:51:48, 08:52:18 und 08:52:29 sind Logins anderer Clients (Web-App bzw. Ospa-App).

## Pumpe wieder aus, 2026-11-26 09:21 (Web-App „Vorübergehend ausschalten“)
- 09:21:02 `FilterpumpeVoruebergehendSchalten: 2`, 09:21:04 `SbEin` und `FilteranlageBetrieb` false, 09:21:05 `WasserwerteGueltig` false
- Der Override bleibt auf 2 stehen, **bis das Zeitprogramm startet**: Um 12:00:20 setzt die Steuerung ihn auf 0, um 12:00:22 läuft die Pumpe (vom Nutzer bestätigt). Die Anzeige „Vorübergehend aus · Start 12:00“ in der App stimmt also.
- 12:34:42 bis 12:35:05 Nachspeisung (`MvFrischwasser`) für 23 s
- Mitschnitt am 2026-11-26 um 14:04 auf Wunsch des Nutzers beendet (776 Zeilen): `captures/2026-11-25_long_recording.jsonl`

## Offene Punkte
- Delta-Updates bei laufender Anlage mitschneiden (Takt, Rundung)
- Bedeutung von `AppAbdeckung[0..6]` (aus `CoverControl` bekannt: `[2]` = Öffnen aktiv/läuft, `[3]` = Auf-Taste hervorgehoben, `[4]` = Schließen aktiv/läuft, `[5]` = Zu-Taste hervorgehoben. Am 2026-11-24 war der Wert `[1,0,0,0,0,1,0]`, die Abdeckung also vermutlich zu. Die Web-App löst Auf/Zu/Stopp mit einem einfachen Tipp aus, ohne Bestätigung und ohne Gedrückthalten.), `FilterBetriebsart`, `FilterLaufzeiten` klären
- Restliche Chunks auswerten (Sollwerte, Filtermodus, Zeitprogramme)
- Was passiert bei mehreren gleichzeitigen Clients (Web-App und iOS-App)?

## Licht-Dialog der Web-App (Code gelesen am 2026-11-27)
- Quelle: `assets/LightControl.*.js` (nur per HTTP GET geladen, nichts gesendet). Ergebnis in der englischen Doku, Abschnitt 7.4.1.
- Mit DMX (unsere Anlage) zeigt die Web-App **keinen Dimmer**, nur an/aus und 6 Szenenknöpfe (Szenen 0–5). Kurz tippen wählt die Szene (`[n,1,0,0,0,0,0,0]`), 300 ms halten öffnet den Farbeditor.
- Unsere Szenenknöpfe laut `AppLichtBtnFarben`: 0 und 1 und 3 fast weiß, 2 Gelb, 4 Grün, 5 Farbwechsel.
- Die App (M4) sendet genau `{"m_Uws1SchwimmbeckenEin":true/false}` und `{"m_AppLichtSzene":[n,1,0,0,0,0,0,0]}`, gegen `tools/fake_controller.py` geprüft.
- **Live geprüft am 2026-11-27** (Freigabe des Nutzers für an und wieder aus): Licht war aus (Szene 0). `{"m_Uws1SchwimmbeckenEin":true}` wurde nach 0,19 s als Delta `{"m_Uws1SchwimmbeckenEin": true}` bestätigt, `false` nach 0,22 s. Danach wieder aus. Die Szenenwahl ist live noch nicht geprüft.


## Szenen bearbeiten (M4, 2026-11-27)
- Die App sendet wie die Web-App `get_scene` `[n,0,0,0,0,0,0,0]`, `set_scene` `[n,2,r,g,b,w,tempo,modus]` (Vorschau), `save_scene` `[n,3,…]` und `cancel_scene` `[n,4,0,0,0,0,0,0]`. Die Web-App liest danach die Werte aus `AppLichtSzene` (Weiß aus Index 5, Tempo 6, Modus 7). Das Tempo ist ein Regler 0–255 ohne Einheit mit Tacho-Symbol, `reverse` gesetzt, ob höher schneller bedeutet, ist offen.
- Die Web-App schaltet beim Bearbeiten oder Sichern das Licht nicht selbst ein. Die App macht es genauso: Sichern schaltet das Licht nicht ein und wählt die Szene nicht (Wunsch des Nutzers).
- Gegen `tools/fake_controller.py` geprüft (Laden bestätigt).
- **Live geprüft am 2026-11-27** (Freigabe: Szene laden, kurz Vorschau, abbrechen, nichts sichern). Licht war aus, aktive Szene 2:
  - Laden `[2,0,0,0,0,0,0,0]` → nach 0,19 s `AppLichtSzene [2,0,13,255,0,0,0,0]` (die echten Werte von Szene 2 sind Grün 13/255/0, nicht das Gelb der Knopffarbe).
  - Vorschau `[2,2,255,0,160,0,0,0]` → nach 0,2 s Echo `[2,0,255,0,160,0,0,0]`.
  - Abbrechen `[2,4,…]` → nach 0,3 s `AppLichtSzene [2,0,13,255,0,0,0,0]` und `Uws1SchwimmbeckenDimmer 0`. Danach unverändert: Szene 2, Licht aus.
  - Das entspricht genau den Annahmen der App (`isConfirmed`). Offen blieb das Sichern.
- **Sichern vom Nutzer in der App ausprobiert (2026-11-27)**, danach passiv mitgelesen: Szene 2 ist jetzt `AppLichtSzene [2,0,234,255,0,255,0,0]`, und die Steuerung hat `AppLichtBtnFarben` selbst angepasst: Szene 2 → `234,255,223,223,0,0`, Szene 3 → `115,0,255,0,0,0`. Die Knopffarbe ist offenbar die Lichtfarbe, aufgehellt um den Weißanteil (jeder Kanal mindestens etwa 0,875 × Weiß, Weiß 255 → 223), so auch bei Szene 5 (`238,0,255,W255` → `238,223,255,223`). Die App nimmt beim Sichern ein Echo von `AppLichtSzene` als Bestätigung, das passt. Offen bleibt nur die Richtung des Tempos.

## Mitschnitt Abdeckung (2026-11-28)

`captures/2026-11-28_cover_movement.jsonl`, 11:19–12:04, nur mitgelesen. Der Nutzer hat die Abdeckung über die Web-App geöffnet, gestoppt und geschlossen:

| Uhrzeit | `AppAbdeckung` | Aktion |
|---|---|---|
| bis 11:34 | `[1,0,0,0,0,1,0]` | (zu) |
| 11:34:39 | `[1,0,0,1,0,0,0]` | Öffnen gedrückt, danach 13 min keine Meldung |
| 11:47:37 | `[1,0,0,0,0,1,0]` | Schließen |
| 11:47:50, 11:47:55 | `[1,0,0,0,0,0,0]` | Stopp, wirkt laut Nutzer nicht |
| 11:48:04 | `[1,0,0,0,0,1,0]` | Schließen |
| 11:48:16, 11:48:22 | `[1,0,0,1,0,0,0]` | Öffnen, zweimal |
| 11:48:29 | `[1,0,0,0,0,1,0]` | Schließen |

- `[2]`/`[4]` (Bewegung) waren nie gesetzt, eine Endlage oder Position wird nicht gemeldet. Die Werte kommen sofort beim Drücken.
- Jeder Druck kommt als eigene Nachricht, auch wenn sich der Wert nicht ändert. Bei jeder Anmeldung eines Geräts (hier 11:20, 11:30, 11:34, 11:47, die Web-App) schickt die Steuerung allen den kompletten Zustand, darin auch `AppAbdeckung`, aber zusammen mit `AbdeckungVorhanden`.
- Laut Nutzer hält ein zweites Drücken derselben Richtung die Abdeckung an. Der Stopp-Befehl der Web-App ändert nur die Knöpfe.
- Fehlerwerte blieben `false`. Kein anderer Datenpunkt hängt mit der Abdeckung zusammen.
- Fahrzeit vom Nutzer am 2026-11-30 gemessen: ganz auf und ganz zu dauern je 2 min 30 s (in der App `coverTravel` = 150 s). Der Mitschnitt `captures/2026-11-30_cover_travel.jsonl` (12:14–12:59) enthält keinen Druck auf die Abdeckung, gemessen wurde erst danach.
- Offen: ob die Fernbedienung oder ein Schlüsselschalter am Becken gemeldet wird.
