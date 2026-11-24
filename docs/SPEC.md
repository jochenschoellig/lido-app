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

## Nicht-Ziele
- Keine App für andere Ospa-Kunden oder den App Store
- Vorerst kein Zugriff aus dem Internet und keine Push-Benachrichtigungen über einen Server

## Entscheidungen
- **Nur lokales Netz** (2026-11-24): Die App verbindet sich direkt mit der Steuerung im WLAN. Für unterwegs plant der Nutzer später ein VPN. Die App braucht dafür keinen eigenen Cloud-Dienst, die Adresse der Steuerung muss aber einstellbar sein (Default `192.168.1.76`).
- Kein Passwort nötig (die Steuerung akzeptiert ein leeres Passwort). Ein optionales Passwort wird trotzdem unterstützt und in der Keychain gespeichert.
- Steuerbefehle werden nicht live getestet. Die Abdeckung ist sicherheitskritisch, Licht nur nach Freigabe (siehe `CLAUDE.md`).

## Konzept: Absicherung der Abdeckung (vom Nutzer bestätigt am 2026-11-24)
Ersetzt die Lösung der Web-App (Warnung und „Ja, ich sehe das Schwimmbecken“ als zweiter Klick).
1. **Freigabe nur bei sicherem Zustand**: Die Tasten sind gesperrt, wenn keine Verbindung besteht, der Zustand veraltet ist oder `KomFehlerRolloansteuerung` bzw. `AbdeckungZeitueberschreitung` aktiv ist. Der Grund wird an der Taste angezeigt.
2. **Warnung**: Ein Tipp auf Öffnen/Schließen öffnet ein Sheet mit dem Hinweis „Abdeckung nur betätigen, wenn Sie das Schwimmbecken sehen. Lebensgefahr, wenn sich Personen im Wasser befinden.“ und der Aussage „Ich sehe das Becken, niemand ist im Wasser“.
3. **Hold-to-Confirm**: Die Taste muss ca. 2 s gedrückt gehalten werden. Ein Fortschrittsring füllt sich, die Haptik steigert sich, und wer früher loslässt, bricht ab (es wird nichts gesendet). Für VoiceOver gibt es einen gleichwertigen Weg.
4. **Stopp**: Während der Bewegung ist eine große Stopp-Taste sichtbar. Sie wirkt mit einem Tipp, ohne Rückfrage.
- Bewusst **nicht** umgesetzt: Hold-to-run (die Steuerung fährt nach dem Befehl selbstständig weiter, und ein Stopp beim Loslassen kann bei Netzabbruch verloren gehen, das wäre trügerische Sicherheit) und Face ID (das Risiko ist fehlende Sicht auf das Becken, nicht die Identität).

