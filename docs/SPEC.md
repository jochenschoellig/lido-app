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
