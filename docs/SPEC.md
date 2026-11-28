# Ospa – Spezifikation

Status: in Klärung (Fragerunde läuft, Stand 2026-11-24).

## Produktvision
Native iOS-App für die private Ospa-Poolsteuerung des Nutzers, als Ersatz für die Ospa-Web-App im Browser (HTTP über lokale IP, Zertifikatswarnungen).

## Features (nach Priorität des Nutzers)
1. **Poolzustand**: Läuft die Filterpumpe (`FilteranlageBetrieb`)? Messwerte Temperatur, Chlor, pH, Redox (`TempIst_1_2`, `ChlorIst`, `pHIst`, `RedoxIst`). Die Werte stimmen **nur bei laufender Pumpe**, das entspricht `WasserwerteGueltig`. Nach einem Pumpenstart brauchen sie einige Minuten, bis sie stimmen. Die App zeigt sie dann trotzdem an, aber mit dem Hinweis „Werte stabilisieren sich …“, bis sich alle Werte nur noch in einem kleinen Korridor bewegen (Wunsch des Nutzers vom 2026-11-26). Sonst zeigt die App sie als ungültig bzw. veraltet an. Wird Frischwasser nachgefüllt (`MvFrischwasser`)?
   - **Zeitprogramm der Filterpumpe** anzeigen (aus `FilterLaufzeiten`, Idee des Nutzers vom 2026-11-25): welches Programm gerade läuft bzw. wann die Pumpe als Nächstes startet. **Anzeige im Status der Filterpumpen-Kachel**, z. B. „Läuft bis 16:00“ bzw. „Aus · Start 12:00“. Eine Detailansicht ist nicht nötig (Entscheidung des Nutzers).
2. **Warn- und Störmeldungen** (`Sammelstoerung`, `SammelWarnung` und die einzelnen Meldungsfelder). **Nur anzeigen, nicht quittieren** (Entscheidung vom 2026-11-26): Meldungen bleiben oben sichtbar, bis sie von selbst verschwinden oder am Display bzw. in der Web-App quittiert werden.
3. **Abdeckung steuern** (öffnen/schließen/anhalten). ⚠️ Sicherheitskritisch, wird nie live getestet.
4. **Licht steuern** (an/aus, Dimmer, DMX-Szenen). Das Licht kann RGBW-Farben und einen Farbwechselmodus. Das Menü der Web-App dafür findet der Nutzer kompliziert, die App soll das einfacher lösen (Hinweis vom 2026-11-26).
5. **Einstellungen** wie Sollwerte (Temperatur, pH, Chlor/Redox usw.)

## Design (Wunsch des Nutzers, 2026-11-24)
- Die App soll sich **absolut nativ** anfühlen. Das Designsystem orientiert sich an **Apple Home** und an der UX/UI von **Apple HomeView**. HomeView dient **nur als Designvorbild**: Das Gerät ist in Deutschland nicht erhältlich, und die App bzw. ihre Widgets sollen **nicht** auf HomeView laufen. Übernehmenswert sind z. B. große, auf einen Blick lesbare Werte, das modulare Layout, Liquid Glass und Details, die sich je nach Kontext einblenden.
- **Apple HomeView** (https://www.apple.com/apple-homeview/): Apples neues Smart-Home-Display, recherchiert am 2026-11-24. 7-Zoll-Display, A18, als Standgerät oder für die Wand, Software „HomeView 27.2“. Statt eines Kachelrasters gibt es „Faces“: Photos, Snoopy, Calendar, Weather, Flow und „Home Modular“. Manche Faces zeigen mehr Details, je näher man kommt. Die Helligkeit reicht von 0,3 bis 500 nits. Bedienung per Tippen oder Siri, Gesichts- und Stimmerkennung für bis zu sechs Personen. Laut Produktseite laufen von Drittanbietern nur Audio- und Video-Apps vom iPhone, **eine eigene HomeView-App ist also nicht vorgesehen**.
- **Entwicklerressourcen** (HIG „Widgets“, Abschnitt „Apple HomeView“, ergänzt am 2026-10-13):
  - Widgets lassen sich auf dem **Modular Face** (bis zu 4 Widgets, eines pro Haushalt, auch von iPhones verschiedener Haushaltsmitglieder) und auf dem **Home Screen** (pro Haushaltsmitglied personalisiert) platzieren.
  - Es gibt nur die Familie **`systemSmall`**. Die Widgets sehen aus wie auf dem iPhone und kommen vom verbundenen iPhone oder iPad.
  - Darstellungsvarianten: light, dark, clear (entsättigt, mit Liquid Glass) und tinted. Auf dem Modular Face erscheinen Widgets vergrößert und ohne Hintergrund, bei wenig Umgebungslicht monochrom rot (wie StandBy).
  - **Folge für uns:** Unsere Widgets sollen **nicht** auf HomeView erscheinen. Beim Bau der Widgets prüfen, ob sich HomeView per `disfavoredLocations` o. Ä. ausschließen lässt. Ohne die nötige Berechtigung erscheinen sie dort ohnehin nicht. Laut Sekundärquellen (MacObserver, Entwicklervereinbarung 6.4) ist dafür eventuell ein CarPlay-Entitlement in einer von Apple festgelegten Kategorie nötig. Das ist **nicht verifiziert**, ebenso wie die Frage, ob das mit dem kostenlosen Personal Team funktioniert.
  - Markenfarben sparsam einsetzen (HIG): Wiedererkennung ja, aber nicht auf Kosten der Information.
- **Ospa-Farben** als Akzent für den Wiedererkennungswert. Aus dem CSS der Web-App: Primärfarbe `#17274F` (dunkles Marineblau, Ospa-spezifisch). Die übrigen Farben dort (`#26A69A`, `#9C27B0` usw.) sind Quasar-Defaults und keine Markenfarben.
- **Widget-artige Kacheln** (z. B. Wasserwerte, Filterpumpe, Nachspeisung, Meldungen, Licht, Abdeckung, Temperatur) in einer festen Reihenfolge.
- **Solltemperatur ändern** (Entscheidung vom 2026-11-26, Variante A von drei Entwürfen): Antippen der Temperatur-Kachel (im Winter der Karte „Keine Messung“) öffnet eine Detailansicht wie das Thermostat in Apple Home, auf iPhone und iPad als kompakte Karte in der Bildschirmmitte (Vorbild: Einstellungen in Things, Wunsch des Nutzers), auf dem Mac als Popover. Der Regler zeigt auch beim Minimum noch eine sichtbare Füllung. Großer senkrechter Regler plus − / + in 0,2-°C-Schritten, Bereich **3–38 °C** wie in den Einstellungen der Web-App. Gesendet wird nach 1 s ohne Änderung, die App zeigt „Wird übernommen …“ bis zur Bestätigung durch die Steuerung und sonst einen Fehler. Verworfen: − / + direkt auf der Kachel (B, zu klein auf dem Duo-Außendisplay, Gefahr versehentlicher Änderungen) und ein Kontextmenü (C).

## Später (vom Nutzer gewünscht, nicht im ersten Schritt)
- iOS-Systemintegration: Widgets (Home- und Sperrbildschirm), Steuerelemente im Kontrollzentrum, Action-Button, App Intents/Kurzbefehle/Siri, ggf. Live Activity
  - Abgeleitet aus dem Abdeckungs-Konzept: Die **Abdeckung wird nie über Widget, Kurzbefehl, Siri oder Action-Button ausgelöst**, weil dort weder Warnung noch Hold-to-Confirm möglich ist. Erlaubt ist dort höchstens das Öffnen der Abdeckungsansicht in der App.
- **Home-Assistant-Integration** als separates Projekt. Deshalb `docs/OSPA_API.md` so vollständig und sprachunabhängig halten, dass sie als Grundlage dafür dient.

## Nicht-Ziele
- Keine App für andere Ospa-Kunden oder den App Store
- Vorerst kein Zugriff aus dem Internet und keine Push-Benachrichtigungen über einen Server

## Entscheidungen
- **Schnittstellen-Doku auf Englisch** (2026-11-25): Die API-Dokumentation wird vollständig auf Englisch geschrieben, damit sie für das spätere Home-Assistant-Projekt und für andere Entwickler nutzbar ist. Die übrige Projektdoku bleibt Deutsch.
- **Veröffentlichung**: Die API-Doku wird später in einem **eigenen öffentlichen Projekt** veröffentlicht. Deshalb ist sie eigenständig geschrieben (ohne Bezug auf diese App) und enthält **keine persönlichen Daten**: keine echte IP- oder MAC-Adresse, keine Mitschnitte des Nutzers, nur neutrale Beispielwerte.
- **Benachrichtigungen** (2026-11-24): Meldungen werden **beim Öffnen der App sehr deutlich** angezeigt. Darüber hinaus fragen nur die **Widgets** (Home- und Sperrbildschirm) im Rahmen ihres Timeline-Budgets im Hintergrund ab: verbinden, Komplettzustand lesen, trennen. Kein Background-App-Refresh, keine lokalen Push-Mitteilungen, keine Menüleisten-App. Verlässliche Benachrichtigungen kommen später über die **Home-Assistant-Integration** (HA läuft beim Nutzer bereits).
- **Verbindungsabbruch deutlich anzeigen** (2026-11-26): Ist die App länger als 5 s nicht verbunden, werden alle Kacheln ausgegraut und oben erscheint „Keine Verbindung zur Steuerung · Stand <Uhrzeit>“.
- **Mac-App**: eine normale Fenster-App, keine Menüleisten- oder Hintergrund-App.
- **App-Name: „Ospa“** (Anzeigename unter dem Icon).
- **Nur lokales Netz** (2026-11-24): Die App verbindet sich direkt mit der Steuerung im WLAN. Für unterwegs plant der Nutzer später ein VPN. Die App braucht dafür keinen eigenen Cloud-Dienst, die Adresse der Steuerung muss aber einstellbar sein (Default `192.168.1.76`).
- **Plattformen** (2026-11-24): so universell wie möglich, aber nativ. Ein SwiftUI-Multiplatform-Target für iPhone, iPad und **Mac (natives macOS, kein Catalyst)**. Adaptive Layouts für alle Bildschirmgrößen, ausdrücklich auch das iPhone Duo (Außendisplay und aufgeklappt). Apple Watch kommt später infrage.
- Kein Passwort nötig (die Steuerung akzeptiert ein leeres Passwort). Ein **optionales Passwortfeld** kommt trotzdem in die Einstellungen, falls später eines gesetzt wird (bestätigt 2026-11-26). Gespeichert wird es in der Keychain.
- **Licht** (2026-11-27, Variante A des Nutzers): Ein kurzer Tipp auf die ganze Kachel schaltet an/aus, langes Drücken öffnet eine Karte wie in Apple Home (anders als Home, wo der Name die Steuerung öffnet). In der Karte ein großer senkrechter Schalter in der Farbe der Szene und darunter die sechs Szenen als Farbkreise. Einen Helligkeitsregler gibt es nur ohne DMX, wie in der Web-App: Mit DMX (diese Anlage) setzt die Steuerung den Dimmer selbst. Eine Szene zu wählen oder zu bearbeiten schaltet das Licht nicht ein (Wunsch des Nutzers). Szenenfarben bearbeitet man per langem Druck auf einen Farbkreis (Farbe und Weiß bzw. Tempo, Entwurf im Claude-Design-Artefakt).
- Steuerbefehle werden nicht live getestet. Die Abdeckung ist sicherheitskritisch, Licht nur nach Freigabe (siehe `CLAUDE.md`).

## Konzept: Absicherung der Abdeckung (vom Nutzer bestätigt am 2026-11-24)
Ersetzt die Lösung der Web-App (Warnung und „Ja, ich sehe das Schwimmbecken“ als zweiter Klick).
1. **Freigabe nur bei sicherem Zustand**: Die Tasten sind gesperrt, wenn keine Verbindung besteht, der Zustand veraltet ist oder `KomFehlerRolloansteuerung` bzw. `AbdeckungZeitueberschreitung` aktiv ist. Der Grund wird an der Taste angezeigt.
2. **Warnung**: Ein Tipp auf Öffnen/Schließen öffnet ein Sheet mit dem Hinweis „Abdeckung nur betätigen, wenn Sie das Schwimmbecken sehen. Lebensgefahr, wenn sich Personen im Wasser befinden.“ und der Aussage „Ich sehe das Becken, niemand ist im Wasser“.
3. **Hold-to-Confirm**: Die Taste muss ca. 2 s gedrückt gehalten werden. Ein Fortschrittsring füllt sich, die Haptik steigert sich, und wer früher loslässt, bricht ab (es wird nichts gesendet). Für VoiceOver gibt es einen gleichwertigen Weg.
4. **Anhalten**: Solange die eigene Bewegung vermutlich läuft (geschätzte Fahrzeit nach einem Befehl aus dieser App), ist eine große Taste „Anhalten“ sichtbar. Sie wirkt mit einem Tipp, ohne Rückfrage, und sendet dieselbe Richtung noch einmal (Mitschnitt 2026-11-28: der Stopp-Befehl der Web-App wirkt nicht, ein zweites Öffnen/Schließen hält an). Meldet die Steuerung einen Tastendruck von einem anderen Gerät, verschwindet die Taste, weil sie die Abdeckung sonst wieder starten könnte.
- **Anzeige (Entwurf A des Nutzers, 2026-11-28)**: Die Steuerung meldet nur den zuletzt gedrückten Knopf, keine Bewegung und keine Position. Die Karte zeigt deshalb „Öffnen gedrückt“/„Schließen gedrückt“ mit Uhrzeit und „in dieser App“ bzw. „an einem anderen Gerät“, sofern die App den Druck selbst gesehen hat, sonst „Zeitpunkt unbekannt“. Nach einem eigenen Befehl „Öffnet …“ mit „vermutlich, noch ca. … s“ und einem Ring um das Bild. Öffnen und Schließen bleiben immer bedienbar.
5. **Nur im heimischen WLAN** (vorgesehen für später, wenn das VPN kommt): Per VPN bzw. von unterwegs bleibt die Abdeckung gesperrt, weil man das Becken dann nicht sieht. Licht und alles andere bleiben bedienbar. Wie die App das erkennt, ist offen: Die WLAN-SSID auszulesen braucht das Entitlement „Access WiFi Information“ und eine Standortfreigabe. Alternativ lässt sich ein VPN-Interface (`utun`/`ipsec`) über `NWPathMonitor` erkennen.
- Bewusst **nicht** umgesetzt: Hold-to-run (die Steuerung fährt nach dem Befehl selbstständig weiter, und ein Stopp beim Loslassen kann bei Netzabbruch verloren gehen, das wäre trügerische Sicherheit) und Face ID (das Risiko ist fehlende Sicht auf das Becken, nicht die Identität).

