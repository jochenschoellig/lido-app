# Changelog

All notable changes to Lido are listed here.
The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and the app uses
[Semantic Versioning](https://semver.org/spec/v2.0.0.html). Versions before 1.0.0 are previews.

## [Unreleased]

## [0.12.0] - 2026-12-30

### Added
- When the filter pump is set to **Ein** (continuous) or **Aus** on the controller's display, the card offers
  **Back to Timer Program** instead of a locked button. Hold it like the other switches; afterwards the pump
  follows the timer program again and can be switched temporarily as before. Also in the demo.

### Changed
- With **Aus** set on the display, the filter pump says "Permanently off" instead of "Switched off at the display",
  because the mode no longer has to come from the display.

## [0.11.0] - 2026-12-14

### Added
- A chip shows a running filter backwash. The controller does not report it; Lido recognizes it from the water
  values turning invalid while the filter pump keeps running. Instead of “No measurement … only while the filter
  pump runs”, the card then says that the controller does not measure during the backwash, and the values that
  follow no longer count as settling.
- Two demo scenarios in Settings: the filter pump in continuous operation, and switched off at the display.

### Fixed
- The filter pump shows the mode set on the controller's display. With **Ein** it says "Continuous", with **Aus**
  "Switched off at the display", instead of times from the timer program that does not apply then. The card also
  names the mode as the reason why the pump cannot be switched.

## [0.10.1] - 2026-12-03

### Fixed
- Filter timer windows that apply only on some weekdays are shown on the right days. Lido read the controller's
  weekday bits in the wrong order, so a Monday-only window appeared on Sunday. Programs that run every day were
  not affected.

## [0.10.0] - 2026-12-01

### Added
- The cover's travel time can be set in Settings, in seconds (default 150 s). Lido uses it to show whether the
  cover is probably still moving.

## [0.9.0] - 2026-12-01

### Added
- A welcome screen on first launch. **Set Up Controller** searches your local network for the controller, or you enter its IP address;
  **View Demo** shows the app without a controller.
- Settings link to the support page, the privacy policy and the source code.

### Changed
- The app no longer starts with a preset controller address.
- On iPhone and iPad, the setup page and the address and password fields look like on the Mac.

## [0.8.0] - 2026-11-30

### Changed
- The app icon adapts to dark, clear and tinted home screens on iPhone, iPad and Mac.

## [0.7.0] - 2026-11-30

### Added
- The cover shows where it probably is: **Opening**, **Closing**, **Open**, **Closed** or **Partly open**, worked out
  from the presses the app saw and the measured travel time of 2 min 30 s. The app remembers it on each device.
- The cover can be operated on a real installation, with the warning and press and hold.
- A README with screenshots for iPhone, iPad, iPhone Duo and Mac.
- Settings show the version with its build number and the commit, e.g. “0.7.0 (20)”.

### Changed
- The app is now called **Lido**.
- Presses from other devices count like the app's own: pressing the same direction again while the cover moves stops it.
- The dashboard keeps its layout while a card or popover is open and updates it after closing.

### Fixed
- On the Mac, the filter pump popover jumped when the pump was switched.
- Settings no longer say that the app sends no commands.

## [0.6.0] - 2026-11-30

### Added
- The app speaks 26 languages: German, English, French, Spanish, Catalan, Italian, Portuguese, Dutch, Swedish,
  Danish, Norwegian, Finnish, Polish, Czech, Slovak, Hungarian, Romanian, Croatian, Slovenian, Bulgarian, Ukrainian,
  Russian, Estonian, Latvian, Lithuanian and Greek, including the controller's messages.

### Changed
- Numbers, times and dates follow the device's region.

## [0.5.0] - 2026-11-29

### Added
- **Cover card**: warning, **Close** and **Open** that must be held for 2 seconds, and a **Stop** that sends the same
  direction again (the web app's stop does not stop the cover). Operating the real cover is still locked.
- **Filter pump card**: switch the pump temporarily on or off by pressing and holding.
- All cards share one layout: header with a detail line for messages, a large control and the same button row.

### Changed
- The connection footer is only shown when the app is not connected.
- Card buttons are bright like the settings button. Tiles behind an open card no longer react to touches.

### Fixed
- After the pump stopped, the target temperature card grew out of the wrong place.
- The stopped fan symbol kept turning.

## [0.4.0] - 2026-11-27

### Added
- **Light**: tap the tile to switch it, press and hold to open the colors.
- DMX scenes as color circles; picking one does not switch the light on.
- Edit a scene's color and white, or its color change speed, with a live preview in the pool.
- A dimmer for lights without DMX control.

### Changed
- Tiles no longer show “On” or “Off”; their brightness shows that.

## [0.3.0] - 2026-11-27

### Added
- **Target temperature**: a card that grows out of the tile, with a large slider and − / + in 0.2 °C steps
  (3–38 °C). The change is sent after a short pause and confirmed by the controller.

## [0.2.0] - 2026-11-26

### Added
- Faults and warnings in plain words, with advice, as a banner and a list.
- Settings for the controller address and an optional password, stored in the keychain.
- Demo data with three scenarios.

### Changed
- When the connection is lost, the dashboard turns grey and shows the time of the last update.
- On the Mac, the window opens in a fixed size.

## [0.1.0] - 2026-11-26

### Added
- Reads the Ospa-CompactControl Web S over its local WebSocket: login, heartbeat and reconnect.
- Dashboard with tiles for temperature, pH, chlorine and redox, filter pump with its timer program, cover and light,
  on iPhone, iPad and Mac.
- “No Measurement” while the pump is off, and “Values are settling …” after it starts.

[Unreleased]: https://github.com/jochenschoellig/lido-app/compare/v0.12.0...HEAD
[0.12.0]: https://github.com/jochenschoellig/lido-app/compare/v0.11.0...v0.12.0
[0.11.0]: https://github.com/jochenschoellig/lido-app/compare/v0.10.1...v0.11.0
[0.10.1]: https://github.com/jochenschoellig/lido-app/compare/v0.10.0...v0.10.1
[0.10.0]: https://github.com/jochenschoellig/lido-app/compare/v0.9.0...v0.10.0
[0.9.0]: https://github.com/jochenschoellig/lido-app/compare/v0.8.0...v0.9.0
[0.8.0]: https://github.com/jochenschoellig/lido-app/compare/v0.7.0...v0.8.0
[0.7.0]: https://github.com/jochenschoellig/lido-app/compare/v0.6.0...v0.7.0
[0.6.0]: https://github.com/jochenschoellig/lido-app/compare/v0.5.0...v0.6.0
[0.5.0]: https://github.com/jochenschoellig/lido-app/compare/v0.4.0...v0.5.0
[0.4.0]: https://github.com/jochenschoellig/lido-app/compare/v0.3.0...v0.4.0
[0.3.0]: https://github.com/jochenschoellig/lido-app/compare/v0.2.0...v0.3.0
[0.2.0]: https://github.com/jochenschoellig/lido-app/compare/v0.1.0...v0.2.0
[0.1.0]: https://github.com/jochenschoellig/lido-app/releases/tag/v0.1.0
