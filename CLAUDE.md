# Ospa – iOS App

Native iOS-App zur Steuerung der privaten Ospa-Poolsteuerung des Nutzers (**Ospa-CompactControl® Web S**). Sie ersetzt die Ospa-Web-App, die nur im lokalen Netz per HTTP über eine IP-Adresse erreichbar ist (ohne HTTPS, deshalb warnen alle Browser).
Die App ist ausschließlich für den Anwendungsfall des Nutzers gebaut, nicht für andere Ospa-Kunden.
Kommunikation mit dem Nutzer auf **Deutsch**. Code, Bezeichner und Commit-Messages auf Englisch.

## Dokumentation
- `docs/SPEC.md`: Produktvision, Features, Nicht-Ziele, getroffene Entscheidungen
- `docs/OSPA_API.md`: Schnittstelle der Ospa-Steuerung (offizielle Doku, falls vorhanden, sonst Ergebnisse des Reverse Engineerings: Endpunkte, Datenformate, Authentifizierung)

Bei neuen Erkenntnissen oder Entscheidungen diese Dateien aktuell halten.

## Status
Fragerunde abgeschlossen (2026-11-24), Anforderungen stehen in `docs/SPEC.md`. Noch kein App-Code, als Nächstes kommt **M1**.
Schnittstelle gefunden: Die Steuerung spricht **JSON über einen WebSocket** (`ws://192.168.1.76:56525/user`) mit SHA1-Challenge-Response-Login. Details in `docs/OSPA_API.md`.

## Tech-Stack (geplant, noch zu bestätigen)
- Swift 6, **SwiftUI**, Strict Concurrency
- **Multiplatform**: iOS/iPadOS 27 und natives macOS 27 (SwiftUI, kein Catalyst), ein gemeinsames App-Target. Adaptive Layouts für alle Größen inklusive iPhone Duo (Außendisplay und aufgeklappt), iPad und Mac. Nur private Nutzung.
- Kein eigenes Backend: Die App spricht direkt im lokalen Netz mit der Ospa-Steuerung, per WebSocket über `URLSessionWebSocketTask`
- Passwort der Steuerung in der Keychain speichern
- Auf dem Mac braucht die App-Sandbox `com.apple.security.network.client`
- Klartext-WebSocket bzw. -HTTP zu einer lokalen IP braucht eine App-Transport-Security-Ausnahme (`NSAllowsLocalNetworking`) und den Hinweis für die Berechtigung „Lokales Netzwerk“ (`NSLocalNetworkUsageDescription`)
- Tests: Swift Testing. Client- und Parser-Tests gegen gespeicherte Antworten der Steuerung (Fixtures)

## Projektstruktur (geplant, analog zur Asket-App)
- `Ospa.xcodeproj`: App-Projekt mit *File System Synchronized Groups*
- `Ospa/`: SwiftUI-App (Target `Ospa`, Anzeigename „Ospa“, Bundle-ID `local.ospa.app`, analog zu Asket)
- `OspaKit/`: lokales Swift Package ohne UI-Abhängigkeiten mit API-Client, Modellen und Parsern, testbar per `swift test` auf dem Mac
- `tools/`: Hilfsskripte für das Reverse Engineering (z. B. Mitschnitte, Abfragen per `curl`)

## Reverse Engineering
- Der Mac erreicht die Steuerung direkt (`curl`, Python). Schlägt ein Aufruf mit „No route to host“ fehl, einfach noch einmal versuchen: Beim ersten Versuch kam dieser Fehler, kurz danach ging es.
- Dateien der Steuerung sind gzip-komprimiert, deshalb `curl --compressed`.
- Zuerst prüfen, ob Ospa eine offizielle HTTP-API dokumentiert. Falls nicht, die Web-App analysieren: HTML und JavaScript der Steuerung, Netzwerkverkehr im Browser (DevTools), Antworten per `curl`.
- **Keine Steuer- oder Testbefehle an die Steuerung senden** (Abdeckung, Licht, Pumpe, Rinne, Sollwerte usw.). Erlaubt sind nur Verbinden, Login-Handshake, Heartbeat und Mitlesen. Die **Poolabdeckung ist besonders kritisch** und wird nie live getestet. Licht darf eventuell später getestet werden, aber nur nach ausdrücklicher Freigabe durch den Nutzer für genau diesen Befehl. Schreibende Funktionen werden gegen einen Mock bzw. mit Fixtures getestet.
- Alle Erkenntnisse sofort in `docs/OSPA_API.md` festhalten, echte Antworten als Fixtures speichern.
- Zugangsdaten der Steuerung nie ins Repo committen.

## Roadmap
- [ ] **M1** Grundgerüst und Poolzustand (nur lesen): `OspaKit` mit WebSocket-Client, Login, Zustandsmodell und Fixture-Tests. Kacheln für Wasserwerte (ungültig/veraltet, wenn die Pumpe aus ist), Filterpumpe und Nachspeisung auf iPhone, iPad und Mac.
- [ ] **M2** Meldungen deutlich anzeigen, Verbindungsstatus, Einstellungen (Adresse, optionales Passwort in der Keychain)
- [ ] **M3** Frei anordenbare Kacheln (Bearbeitungsmodus wie auf dem Homescreen), Stil wie Apple Home bzw. HomeView, Ospa-Farbe `#17274F`
- [ ] **M4** Solltemperatur ändern (erster Schreibbefehl, Live-Test nur nach Freigabe)
- [ ] **M5** Licht: an/aus, Dimmer, ggf. Szenen (Live-Test nur nach Freigabe)
- [ ] **M6** Abdeckung mit dem Sicherheitskonzept aus `docs/SPEC.md`, getestet nur gegen einen Mock
- [ ] **M7** Widgets für Home- und Sperrbildschirm, danach Kontrollzentrum, App Intents und Action-Button (nie für die Abdeckung)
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
