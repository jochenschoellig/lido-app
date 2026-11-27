# Ospa – iOS App

Native iOS-App zur Steuerung der privaten Ospa-Poolsteuerung des Nutzers (**Ospa-CompactControl® Web S**). Sie ersetzt die Ospa-Web-App, die nur im lokalen Netz per HTTP über eine IP-Adresse erreichbar ist (ohne HTTPS, deshalb warnen alle Browser).
Die App ist ausschließlich für den Anwendungsfall des Nutzers gebaut, nicht für andere Ospa-Kunden.
Kommunikation mit dem Nutzer auf **Deutsch**. Code, Bezeichner und Commit-Messages auf Englisch.

## Dokumentation
- `docs/SPEC.md`: Produktvision, Features, Nicht-Ziele, getroffene Entscheidungen
- `docs/api/ospa-compactcontrol-websocket-api.md`: **öffentliche, englische API-Referenz** der Steuerung (wird später in einem eigenen Projekt veröffentlicht, auch für die Home-Assistant-Integration). Sie enthält keine persönlichen Daten: keine echte IP- oder MAC-Adresse, keine Mitschnitte, Beispiel-IP `192.0.2.10`. Neue Erkenntnisse zur Schnittstelle zuerst hier eintragen.
- `docs/OSPA_API.md`: interne deutsche Notizen zu dieser Anlage (Adresse, Mitschnitte, Werkzeuge, Verlauf)

Bei neuen Erkenntnissen oder Entscheidungen diese Dateien aktuell halten.

## Status
Fragerunde abgeschlossen (2026-11-24), Anforderungen stehen in `docs/SPEC.md`. **M1**, **M2** und **M3** (Solltemperatur ändern, der erste Schreibbefehl) sind fertig. **M4** (Licht) läuft.
Schnittstelle gefunden: Die Steuerung spricht **JSON über einen WebSocket** (`ws://192.168.1.76:56525/user`) mit SHA1-Challenge-Response-Login. Details in `docs/OSPA_API.md`.

## Tech-Stack
- Swift 6, **SwiftUI**, Strict Concurrency
- **Multiplatform**: iOS/iPadOS 27 und natives macOS 27 (SwiftUI, kein Catalyst), ein gemeinsames App-Target. Adaptive Layouts für alle Größen inklusive iPhone Duo (Außendisplay und aufgeklappt), iPad und Mac. Nur private Nutzung.
- Kein eigenes Backend: Die App spricht direkt im lokalen Netz mit der Ospa-Steuerung, per WebSocket über `URLSessionWebSocketTask`
- Passwort der Steuerung in der Keychain speichern
- Auf dem Mac braucht die App-Sandbox `com.apple.security.network.client`
- Klartext-WebSocket bzw. -HTTP zu einer lokalen IP braucht eine App-Transport-Security-Ausnahme (`NSAllowsLocalNetworking`) und den Hinweis für die Berechtigung „Lokales Netzwerk“ (`NSLocalNetworkUsageDescription`)
- Tests: Swift Testing. Client- und Parser-Tests gegen gespeicherte Antworten der Steuerung (Fixtures)

## Projektstruktur
- `Ospa.xcodeproj`: von Hand angelegt, nutzt *File System Synchronized Groups*. Neue Dateien in `Ospa/` werden automatisch übernommen. Ein Multiplatform-Target `Ospa` (`SUPPORTED_PLATFORMS = iphoneos iphonesimulator macosx`, `SDKROOT = auto`, kein Catalyst), Default-Isolation `MainActor`. Auf dem Mac sind App-Sandbox und ausgehende Verbindungen per Build-Setting aktiviert.
- `Ospa/`: SwiftUI-App (Anzeigename „Ospa“, Bundle-ID `local.ospa.app`)
  - `Models/PoolStore.swift`: `@Observable`-Store für die UI mit den Modi `live(host:)` (liest über `OspaClient`) und `demo(scenario)` (im Menü „Filterpumpe aus“ = `winter`, echter Mitschnitt; „Filterpumpe läuft“ = `summer`; „Filterpumpe läuft mit Meldungen“ = `messages`). Die Verbindung läuft nur, solange die App aktiv ist (`scenePhase`). Demo per Einstellungen oder Launch-Argument `-demoScenario summer|messages|winter`.
  - `Models/Keychain.swift`: optionales Passwort der Steuerung in der Keychain (Service `local.ospa.app`). Ein leeres Passwort löscht den Eintrag. Ändert es sich in den Einstellungen, verbindet `PoolStore.restart()` neu.
  - Verbindungsabbruch: `PoolStore.isStale` wird nach 5 s ohne Verbindung (oder sofort bei „Zugriff verweigert“) true. Dann graut das Dashboard alles aus und zeigt oben `StaleBanner` („Keine Verbindung zur Steuerung · Stand …“).
  - Testen ohne echte Steuerung: Mit dem Launch-Argument `-controllerHost 127.0.0.1` verbindet sich die App mit einer lokalen Fake-Steuerung auf Port 56525 (z. B. ein kleines Python-Skript, das den Mitschnitt abspielt und dann stoppt).
  - `OspaApp.swift`: `AppSettings` (Host in `UserDefaults` unter `controllerHost`, Default `192.168.1.76`). Auf dem Mac öffnet das erste Fenster nach einem kompletten Neustart der App (⌘Q) immer in 449 × 780 pt (vom Nutzer gewählt, `LaunchWindowSize`). Die Fensterwiederherstellung von macOS bleibt aktiv. Fenster, die bei laufender App neu geöffnet werden, behalten ihre Größe.
  - `Config/Ospa-Info.plist` (außerhalb von `Ospa/`, sonst kopiert die synchronisierte Gruppe sie als Ressource): `NSAllowsLocalNetworking` für `ws://`. Wird mit der generierten Info.plist zusammengeführt.
  - `Views/DashboardView.swift`: Hauptansicht im Stil von Apple Home. Der erste Zustand nach dem Start wird nicht animiert (`showedFirstState`), sonst gleitet die Fußzeile „Verbunden“ beim Start hinein. Titel fest „Pool“ (nicht der Anlagenname der Steuerung), auf iOS per `.toolbarTitleDisplayMode(.inlineLarge)` auf Höhe des Einstellungs-Buttons. Oben Statuschips, die per `FlowLayout` linksbündig umbrechen statt horizontal zu scrollen (nur „Werte stabilisieren sich …“, „Nachspeisung“ und „Heizt“, wenn aktiv. „Filter läuft/aus“ und „Keine Meldungen“ hat der Nutzer bewusst entfernt, die Filterpumpe hat ihre eigene Kachel. Ohne aktiven Zustand entfällt die Zeile.), darunter das Meldungsbanner und **ein** gemeinsames Kachelraster (`LazyVGrid`, min. 160 pt) ohne Abschnittsüberschriften (Nutzerwunsch): erst Temperatur, pH, Chlor, Redox, dann Filterpumpe, Abdeckung, Licht (Reihenfolge laut Nutzer). **Alle Kacheln sind gleich hoch** (`OspaStyle.tileContentHeight`, Höhe der Steuerungskacheln). Nach einem Pumpenstart erscheint oben der Chip „Werte stabilisieren sich …“ (`SettlingTracker`). Das Dashboard setzt `.preferredColorScheme(.dark)`. Eine bloße `colorScheme`-Umgebung ließ die Statusleiste beim Scrollen die Farbe wechseln (Außendisplay des iPhone Duo). Nachspeisung und Heizung haben bewusst keine eigene Kachel, die Wassertemperatur erscheint bewusst nicht oben.
  - `Views/TargetTemperatureView.swift` (M3, Variante A des Nutzers): Antippen der Temperatur-Kachel bzw. im Winter der Karte „Keine Messung“ öffnet auf iOS eine kompakte Karte in der Bildschirmmitte (Größe nach Vorbild der Einstellungen in Things), auf dem Mac ein Popover. Öffnen und Schließen wie in Apple Home (`TileZoomOverlay`): Die Kachel wächst selbst aus ihrem Platz zur Karte. Eine Kopie der Kachel liegt anfangs deckungsgleich auf ihr, wächst mit der Glasfläche der Karte mit und blendet früh aus, der Inhalt der Karte wächst aus Kachelgröße und blendet ein. Beim Schließen wie in Apple Home (aus einer Bildschirmaufnahme des Nutzers Bild für Bild ausgemessen): Die Karte fliegt in ca. 0,25 s ohne Nachfedern **mit sichtbarem Inhalt** in die Kachel, der Inhalt füllt die Breite der schrumpfenden Glasfläche, wird an ihrem Rand beschnitten, unscharf und blendet aus. Die Glasfläche der Karte ist vor dem Landen ausgeblendet, die Kopie der Kachel blendet kurz vor dem Landen scharf ein, landet deckungsgleich auf der echten Kachel und wird dann in 0,12 s in die echte Kachel übergeblendet (ein harter Tausch flackert, weil Glas im Overlay nie exakt gleich aussieht). Die Karte ist im Kachelbereich zentriert (Rahmen der Scroll-Ansicht, der Titelleiste, sicheren Bereich und auf dem Duo-Außendisplay die rechte Spalte mit Uhr und Einstellungs-Button schon ausschließt), nicht auf dem ganzen Bildschirm. Solange sie offen ist (bis zum Ende der Schließen-Animation), ist dahinter nichts antippbar und der Einstellungs-Button deaktiviert. Die ganze Kachel ist antippbar (`contentShape`), nicht nur Text und Symbol. Eigene Zeitverläufe für Deckkraft/Unschärfe nur per `.animation(_:body:)` (scoped), sonst verzögert der Modifier auch Rahmen und Größe des Glases. Animiert werden nur Rahmen, Skalierung/Versatz und Deckkraft, nie das Layout. Die Karte ist leicht navy getönt (sonst scheinen helle Kacheln durch), der Bildschirm dahinter wird nur leicht abgedunkelt, nicht unscharf (Wunsch des Nutzers). Verworfen: der System-Zoom (`navigationTransition(.zoom)` mit `fullScreenCover`), weil er den ganzen Bildschirm aus der Kachel zoomt und abrupt schließt, und eine leere Glasfläche, die ohne Kachelinhalt aufwächst. Tippen neben die Karte schließt. Der Startwert kommt per `init`, damit beim Öffnen nichts animiert. Großer senkrechter Regler wie das Thermostat in Apple Home (relatives Ziehen, damit ein Antippen nichts verstellt; auch 3 °C zeigt noch 11 % Füllung, damit man sieht, wo man greifen kann) und − / + in Schritten von 0,2 °C, Bereich 3–38 °C wie in den Einstellungen der Web-App (Wunsch des Nutzers). Gesendet wird erst nach 1 s ohne Änderung bzw. beim Schließen, nie beim bloßen Öffnen. `PoolStore.setTargetTemperature` wartet bis zu 5 s darauf, dass die Steuerung den neuen Wert meldet („Wird übernommen …“), sonst erscheint ein Fehlerhinweis und die Anzeige springt auf den echten Wert zurück. Im Demo-Modus wird nur lokal geändert.
  - `Views/Tiles/TileView.swift`: `AccessoryTile` (aktiv = hell, inaktiv = Liquid Glass) und `MeasurementTile` (große Zahl und Sollwert). Ist `WasserwerteGueltig` false (Pumpe aus, z. B. den ganzen Winter), ersetzt **eine** Karte `WaterValuesPausedCard` die vier Kacheln („Keine Messung …“ und Solltemperatur). Das war Variante C von drei Entwürfen. Verworfen wurden Striche statt Zahlen (A) und ein Pausiert-Symbol in jeder Kachel (B).
  - SF Symbols (aus `CoreGlyphs.bundle/.../name_availability.plist` geprüft): Temperatur `thermometer.and.liquid.waves`, pH `testtube.2`, Chlor `bubbles.and.sparkles.fill`, Redox `bolt.fill`, Filterpumpe `fanblades.fill`, aus `fanblades.slash.fill` (im Status und in der Kachel), Nachspeisung `spigot.fill`, Heizen `flame.fill`, Abdeckung `window.shade.open/closed` (Wahl des Nutzers), Licht `lightbulb.fill` bzw. `lightbulb.max.fill`
  - Kacheltitel (`OspaStyle.tileTitleFont`, semibold, einzeilig mit `minimumScaleFactor(0.8)` als Sicherheit): **16 pt auf iPhone und iPad, 15 pt auf dem Mac**. Auf dem Mac nie größer als der Fenstertitel „Pool“, den macOS in der einheitlichen Toolbar mit 15 pt fett zeichnet (der klassische Titelbalken hat 13 pt). Auf dem iPhone hat der Nutzer nach dem Vergleich 16 pt gewählt. 20 pt schnitt „Temperatur“ auf dem Außendisplay des iPhone Duo ab. Das schmale Duo-Außendisplay ist der Maßstab für alle Textgrößen in Kacheln.
  - `Views/OspaStyle.swift`: Farben (`OspaNavy` `#17274F` aus dem Asset-Katalog), Hintergrundverlauf, Formatierung
  - Symbol-Übersicht im Kachelstil rendern: `swift tools/symbol_gallery.swift <ziel.png> <titel> "<label>|<symbol>|<aktiv 0/1>|<hex-farbe>" …`
  - App-Icon ist ein Platzhalter, erzeugt mit `swift tools/make_app_icon.swift <ziel.png>`
- `OspaUITests/`: UI-Tests (XCTest) mit Demodaten, derzeit für die Solltemperatur (Kachel bzw. Winterkarte öffnet die Ansicht, + / −, Regler, Schließen sendet sofort, dahinter ist nichts antippbar)
- `OspaKit/`: lokales Swift Package ohne UI-Abhängigkeiten, testbar per `swift test` auf dem Mac
  - `PoolState`: speichert alle Datenpunkte (ohne `m_`-Präfix) als `DatapointValue` und übernimmt Nachrichten per `apply`, sowohl den Komplettzustand als auch Deltas. Typisierte Accessoren für Temperatur, pH, Redox, Chlor, Filter, Nachspeisung, Licht und Abdeckung (`CoverStatus`).
  - `OspaProtocol`: Protokolllogik ohne Netzwerk (Challenge-Antwort `SHA1(accessKey + Passwort)`, Zustand zusammenführen, Heartbeat-Text). Antwortet von sich aus nie mit `m_`-Befehlen.
  - `OspaCommand`: **abschließende Liste** der Befehle, die die App senden darf, derzeit nur `setTargetTemperature` (`{"m_TempSoll_1":28.2}`, Zahl wie `JSON.stringify` der Web-App, auf 0,2 °C gerundet und auf 3–38 °C begrenzt). Die Abdeckung kommt erst mit M5 und dem Sicherheitskonzept dazu.
  - `OspaClient`: liefert einen `AsyncStream` mit Events (verbinden, verbunden, Zustand, Zugriff verweigert, getrennt). Heartbeat alle 10 s, Neuverbindung nach 3 s, nicht nach „Zugriff verweigert“. Transport über das Protokoll `WebSocketConnector` (Standard `URLSessionWebSocketTask`, in Tests ein Skript-Mock). `send(_ command: OspaCommand)` schreibt nur über eine eingeloggte Verbindung, sonst `SendError.notConnected`.
  - `SettlingTracker`: erkennt nach einem beobachteten Pumpenstart (ungültig → gültig), ob sich die Wasserwerte noch einpendeln. Eingeschwungen, sobald jeder Wert in den letzten 30 s nur innerhalb eines Korridors schwankt (Temperatur 0,1 °C, pH 0,02, Chlor 0,03 mg/l, Redox 3 mV). Das Ergebnis rastet ein, bis die Pumpe wieder stoppt. Ist die Pumpe beim App-Start schon an, gilt der Wert als eingeschwungen. Getestet mit dem echten Pumpenstart vom 2026-11-26 (`Fixtures/pump_start.jsonl`, Hinweis verschwindet nach ca. 4:45 min).
  - `FilterSchedule`: deutet `FilterLaufzeiten` (3 Fenster aus Start, Ende und Wochentagsmaske) und liefert „läuft bis“ bzw. „nächster Start“
  - `PoolMessage.catalog`: alle Warnungen und Störungen mit deutschem Titel und Hinweis
  - `PoolState+Samples`: Demozustände für UI und Previews
  - `Tests/OspaKitTests/Fixtures/login_snapshot.json`: echter Mitschnitt vom 2026-11-24
- `tools/`: Hilfsskripte. `ws_record.py` schneidet lange passiv mit (JSON Lines, verbindet neu), `ws_login_listen.py` und `ws_listen.py` für kurze Mitschnitte. Alle Skripte verweigern das Senden von `m_`-Befehlen. `fake_controller.py` ist eine nachgebaute Steuerung auf `127.0.0.1:56525` (spielt den Mitschnitt ab, protokolliert empfangene Befehle, bestätigt Schreibbefehle, mit `--ignore-writes` nicht). Damit testet man Schreibbefehle, ohne die echte Anlage anzusprechen: App mit dem Launch-Argument `-controllerHost 127.0.0.1` starten.

## Befehle
- Package-Tests: `cd OspaKit && swift test`
- UI-Tests (mit Demodaten): `xcodebuild test -project Ospa.xcodeproj -scheme Ospa -destination "id=E21B0FB2-D293-43C1-9DFB-DD20B91DEE96" -derivedDataPath build/DerivedData.noindex -only-testing:OspaUITests`. Auf dem zugeklappten Außendisplay des Duo-Simulators kann XCUITest nicht zuverlässig bedienen, deshalb das iPhone 18 Pro.
- iPhone-Simulator: `xcodebuild -project Ospa.xcodeproj -scheme Ospa -destination "id=E21B0FB2-D293-43C1-9DFB-DD20B91DEE96" -derivedDataPath build/DerivedData.noindex build`, danach `xcrun simctl install <UDID> build/DerivedData.noindex/Build/Products/Debug-iphonesimulator/Ospa.app` und `xcrun simctl launch <UDID> local.ospa.app -demoScenario summer`
- Mac: **`sh tools/install_mac_app.sh`** baut die App und installiert sie nach `/Applications/Ospa.app` (über Spotlight auffindbar). Läuft sie gerade, wird sie beendet und neu gestartet. Nach jeder Änderung an der App so installieren, damit dort immer die aktuelle Version liegt.
- Build-Ordner ist `build/DerivedData.noindex`: Die Endung `.noindex` hält Spotlight davon ab, die Build-Kopien zusätzlich als „Ospa“ anzuzeigen.
- Screenshot eines Mac-Fensters: Fenster-ID per `CGWindowListCopyWindowInfo` ermitteln, dann `screencapture -x -o -l <ID> datei.png`
- Animationen prüfen: Bildschirm aufnehmen (`xcrun simctl io <UDID> recordVideo --codec h264 --force rec.mov`, Ende mit `kill -INT`) und mit `swift tools/video_frames.swift rec.mov bilder.png <start> <ende> 0.05 [spalten] [x,y,b,h]` Bild für Bild als Übersicht rendern (optionaler Ausschnitt in Anteilen des Bildes, z. B. `0,0.08,0.7,0.32` für die obersten Kacheln). Vorbild-Animationen anderer Apps per Bildschirmaufnahme vom Nutzer ausmessen (iCloud Drive: `~/Library/Mobile Documents/com~apple~CloudDocs/`). Für Screenshots, wo XCUITest nicht tippen kann (Duo-Außendisplay), öffnet das Launch-Argument `-openTargetTemperature` (nur Debug) die Temperaturkarte nach dem Start. So wurden Flackern beim Schließen und das Hineingleiten der Fußzeile beim Start gefunden.
- Duo-Simulator zugeklappt: Screenshot mit `--display=1` (Außendisplay). Auf `--display=3` (Innendisplay) ist er dann schwarz.

## Reverse Engineering
- Der Mac erreicht die Steuerung direkt (`curl`, Python). Schlägt ein Aufruf mit „No route to host“ fehl, einfach noch einmal versuchen: Beim ersten Versuch kam dieser Fehler, kurz danach ging es.
- Dateien der Steuerung sind gzip-komprimiert, deshalb `curl --compressed`.
- Zuerst prüfen, ob Ospa eine offizielle HTTP-API dokumentiert. Falls nicht, die Web-App analysieren: HTML und JavaScript der Steuerung, Netzwerkverkehr im Browser (DevTools), Antworten per `curl`.
- **Keine Steuer- oder Testbefehle an die Steuerung senden** (Abdeckung, Licht, Pumpe, Rinne, Sollwerte usw.). Erlaubt sind nur Verbinden, Login-Handshake, Heartbeat und Mitlesen. Die **Poolabdeckung ist besonders kritisch** und wird nie live getestet. Licht darf eventuell später getestet werden, aber nur nach ausdrücklicher Freigabe durch den Nutzer für genau diesen Befehl. Schreibende Funktionen werden gegen einen Mock bzw. mit Fixtures getestet.
- Alle Erkenntnisse sofort in `docs/OSPA_API.md` festhalten, echte Antworten als Fixtures speichern.
- Zugangsdaten der Steuerung nie ins Repo committen.

## Roadmap
- [x] **M1** Grundgerüst und Poolzustand (nur lesen): `OspaKit` mit WebSocket-Client, Login, Zustandsmodell und Fixture-Tests. Kacheln für Wasserwerte (ungültig/veraltet, wenn die Pumpe aus ist), Filterpumpe und Nachspeisung auf iPhone, iPad und Mac.
- [x] **M2** Meldungen deutlich anzeigen, Verbindungsstatus, Einstellungen (Adresse, optionales Passwort in der Keychain)
- [x] **M3** Solltemperatur ändern (erster Schreibbefehl, Live-Test nur nach Freigabe)
- [ ] **M4** Licht: an/aus, Dimmer, ggf. Szenen (Live-Test nur nach Freigabe)
- [ ] **M5** Abdeckung mit dem Sicherheitskonzept aus `docs/SPEC.md`, getestet nur gegen einen Mock
- [ ] **M6** Widgets für Home- und Sperrbildschirm, danach Kontrollzentrum, App Intents und Action-Button (nie für die Abdeckung)
- Später, als separates Projekt: Home-Assistant-Integration

## Arbeitsweise
- Dem Nutzer immer nur **eine Frage pro Nachricht** stellen, auch keine zusammengesetzten Fragen. Die nächste Frage erst nach der Antwort.
- In kleinen, lauffähigen Schritten (Milestones) vorgehen. Nach jedem Schritt bauen und testen.
- Den Ospa-Client isoliert halten (eigenes Package), weil sich die Schnittstelle mit Firmware-Updates ändern kann.

## Umgebung (vom Asket-Projekt übernommen, gleicher Mac)
- Xcode 27.2 (Swift 6.4.2). Falls `xcodebuild` meldet, dass nur die Command Line Tools aktiv sind: mit `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer` ausführen.
- Simulatoren: iPhone 18 Pro `E21B0FB2-D293-43C1-9DFB-DD20B91DEE96`, iPhone Duo `CDABB50C-61E0-497E-B409-564D49D5B89C`. Die Simulator-Oberfläche öffnet man mit `open -a /Applications/Xcode.app/Contents/Applications/DeviceHub.app`.
- Gerät des Nutzers: iPhone Duo, UDID `00008160-0001758A36C00036`. Signing über das Personal Team, das kostenlose Signing läuft nach 7 Tagen ab.

## Git-Branches
- Git-Repo mit Remote `origin` = `git@github.com:jochenschoellig/ospa-app.git` (privat), Branch `main`. Die Git-Identität ist nur lokal im Repo gesetzt. Mitschnitte der Steuerung (`captures/`) dürfen nur ins Repo, solange es privat ist.
- Pull Requests legt Claude mit `gh pr create` an (`gh` ist als `jochenschoellig` angemeldet).
- Ein Branch **pro Feature bzw. Aufgabe**, nicht pro Session. Name: `<typ>/<kurze-beschreibung>` (`feature/`, `fix/`, `refactor/`, `docs/`, `chore/`), kleingeschrieben, ohne Meilenstein-Nummern.
- `main` bleibt immer lauffähig. Neue Arbeit kommt per Pull Request zurück (Squash-Merge), danach wird der Branch gelöscht.
- Laufen zwei Sessions gleichzeitig, bekommt jede ihren eigenen Branch und Git-Worktree.
