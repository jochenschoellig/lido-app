# Ospa – Spezifikation

Status: in Klärung (Fragerunde läuft, Stand 2026-11-24).

## Produktvision
Native iOS-App für die private Ospa-Poolsteuerung des Nutzers, als Ersatz für die Ospa-Web-App im Browser (HTTP über lokale IP, Zertifikatswarnungen).

## Features (nach Priorität des Nutzers)
1. **Poolzustand**: Läuft die Filterpumpe (`FilteranlageBetrieb`)? Messwerte Temperatur, Chlor, pH, Redox (`TempIst_1_2`, `ChlorIst`, `pHIst`, `RedoxIst`). Die Werte stimmen **nur bei laufender Pumpe**, das entspricht `WasserwerteGueltig`. Sonst zeigt die App sie als ungültig bzw. veraltet an. Wird Frischwasser nachgefüllt (`MvFrischwasser`)?
2. **Warn- und Störmeldungen** (`Sammelstoerung`, `SammelWarnung` und die einzelnen Meldungsfelder)
3. **Abdeckung steuern** (öffnen/schließen/stoppen). ⚠️ Sicherheitskritisch, wird nie live getestet.
4. **Licht steuern** (an/aus, Dimmer, ggf. DMX-Szenen)
5. **Einstellungen** wie Sollwerte (Temperatur, pH, Chlor/Redox usw.)

## Design (Wunsch des Nutzers, 2026-11-24)
- Die App soll sich **absolut nativ** anfühlen. Das Designsystem orientiert sich an **Apple Home** (und „Apple HomeView“, Begriff noch mit dem Nutzer zu klären).
- **Ospa-Farben** als Akzent für den Wiedererkennungswert. Aus dem CSS der Web-App: Primärfarbe `#17274F` (dunkles Marineblau, Ospa-spezifisch). Die übrigen Farben dort (`#26A69A`, `#9C27B0` usw.) sind Quasar-Defaults und keine Markenfarben.
- **Widget-artige Kacheln** (z. B. Wasserwerte, Filterpumpe, Nachspeisung, Meldungen, Licht, Abdeckung, Temperatur), die der Nutzer wie Apps und Widgets auf dem iOS-Homescreen **frei anordnen** kann (Bearbeitungsmodus, Drag & Drop, ggf. verschiedene Kachelgrößen). Die Anordnung bleibt lokal gespeichert.

## Später (vom Nutzer gewünscht, nicht im ersten Schritt)
- iOS-Systemintegration: Widgets (Home- und Sperrbildschirm), Steuerelemente im Kontrollzentrum, Action-Button, App Intents/Kurzbefehle/Siri, ggf. Live Activity
  - Abgeleitet aus dem Abdeckungs-Konzept: Die **Abdeckung wird nie über Widget, Kurzbefehl, Siri oder Action-Button ausgelöst**, weil dort weder Warnung noch Hold-to-Confirm möglich ist. Erlaubt ist dort höchstens das Öffnen der Abdeckungsansicht in der App.
- **Home-Assistant-Integration** als separates Projekt. Deshalb `docs/OSPA_API.md` so vollständig und sprachunabhängig halten, dass sie als Grundlage dafür dient.

## Nicht-Ziele
- Keine App für andere Ospa-Kunden oder den App Store
- Vorerst kein Zugriff aus dem Internet und keine Push-Benachrichtigungen über einen Server

## Entscheidungen
- **Nur lokales Netz** (2026-11-24): Die App verbindet sich direkt mit der Steuerung im WLAN. Für unterwegs plant der Nutzer später ein VPN. Die App braucht dafür keinen eigenen Cloud-Dienst, die Adresse der Steuerung muss aber einstellbar sein (Default `192.168.1.76`).
- **Plattformen** (2026-11-24): so universell wie möglich, aber nativ. Ein SwiftUI-Multiplatform-Target für iPhone, iPad und **Mac (natives macOS, kein Catalyst)**. Adaptive Layouts für alle Bildschirmgrößen, ausdrücklich auch das iPhone Duo (Außendisplay und aufgeklappt). Apple Watch kommt später infrage.
- Kein Passwort nötig (die Steuerung akzeptiert ein leeres Passwort). Ein optionales Passwort wird trotzdem unterstützt und in der Keychain gespeichert.
- Steuerbefehle werden nicht live getestet. Die Abdeckung ist sicherheitskritisch, Licht nur nach Freigabe (siehe `CLAUDE.md`).

## Konzept: Absicherung der Abdeckung (vom Nutzer bestätigt am 2026-11-24)
Ersetzt die Lösung der Web-App (Warnung und „Ja, ich sehe das Schwimmbecken“ als zweiter Klick).
1. **Freigabe nur bei sicherem Zustand**: Die Tasten sind gesperrt, wenn keine Verbindung besteht, der Zustand veraltet ist oder `KomFehlerRolloansteuerung` bzw. `AbdeckungZeitueberschreitung` aktiv ist. Der Grund wird an der Taste angezeigt.
2. **Warnung**: Ein Tipp auf Öffnen/Schließen öffnet ein Sheet mit dem Hinweis „Abdeckung nur betätigen, wenn Sie das Schwimmbecken sehen. Lebensgefahr, wenn sich Personen im Wasser befinden.“ und der Aussage „Ich sehe das Becken, niemand ist im Wasser“.
3. **Hold-to-Confirm**: Die Taste muss ca. 2 s gedrückt gehalten werden. Ein Fortschrittsring füllt sich, die Haptik steigert sich, und wer früher loslässt, bricht ab (es wird nichts gesendet). Für VoiceOver gibt es einen gleichwertigen Weg.
4. **Stopp**: Während der Bewegung ist eine große Stopp-Taste sichtbar. Sie wirkt mit einem Tipp, ohne Rückfrage.
5. **Nur im heimischen WLAN** (vorgesehen für später, wenn das VPN kommt): Per VPN bzw. von unterwegs bleibt die Abdeckung gesperrt, weil man das Becken dann nicht sieht. Licht und alles andere bleiben bedienbar. Wie die App das erkennt, ist offen: Die WLAN-SSID auszulesen braucht das Entitlement „Access WiFi Information“ und eine Standortfreigabe. Alternativ lässt sich ein VPN-Interface (`utun`/`ipsec`) über `NWPathMonitor` erkennen.
- Bewusst **nicht** umgesetzt: Hold-to-run (die Steuerung fährt nach dem Befehl selbstständig weiter, und ein Stopp beim Loslassen kann bei Netzabbruch verloren gehen, das wäre trügerische Sicherheit) und Face ID (das Risiko ist fehlende Sicht auf das Becken, nicht die Identität).

