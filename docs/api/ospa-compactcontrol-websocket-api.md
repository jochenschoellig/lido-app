# Ospa CompactControl Web S – Local WebSocket API

Unofficial documentation of the local network interface of the **Ospa-CompactControl® Web S** swimming pool controller, written to let you build your own clients (apps, Home Assistant integrations, scripts).

> **Disclaimer.** Ospa does not publish an API for this controller. Everything here was reverse engineered from the controller's built-in web app (version 2.0.0, build target `CCS`, March 2023) and from passively observing the traffic of one installation. It may be incomplete, may differ between firmware versions, and may break with updates. This project is not affiliated with Ospa Schwimmbadtechnik.

> **Safety.** The controller switches real equipment: the filter pump, heating, lights and the **motorized pool cover**. A wrong or unexpected command can damage equipment or endanger people. Operating the cover can be life-threatening when people are in the water; the original web app requires confirming that you can see the pool. Treat every write as dangerous, test reads first, and never automate the cover without being able to see the pool.

## Contents

1. [Overview](#1-overview)
2. [Discovery and transport](#2-discovery-and-transport)
3. [Session flow](#3-session-flow)
4. [Authentication](#4-authentication)
5. [Heartbeat](#5-heartbeat)
6. [State messages](#6-state-messages)
7. [Datapoint reference](#7-datapoint-reference)
8. [Writing datapoints (commands)](#8-writing-datapoints-commands)
9. [Behavior and timing](#9-behavior-and-timing)
10. [Client implementation checklist](#10-client-implementation-checklist)
11. [Examples](#11-examples)
12. [Open questions](#12-open-questions)
13. [How this was found](#13-how-this-was-found)

## 1. Overview

| Item | Value |
|---|---|
| Device | Ospa-CompactControl Web S (web app build target `CCS`) |
| Web app | `http://<controller-ip>/` (static files only, no REST API) |
| API | **WebSocket**, `ws://<controller-ip>:56525/user` |
| Encryption | None (plain `ws://`, plain `http://`) |
| Message format | One JSON object per text frame |
| Authentication | Challenge-response with SHA-1, password may be empty |
| Model | Read: the controller pushes datapoints. Write: the client sends a datapoint with a new value |

All datapoints use German names from the controller firmware (e.g. `TempIst_1_2` = "actual temperature"). This document keeps the original names and explains them.

## 2. Discovery and transport

- The controller is reached by IP address on the local network. No discovery protocol (mDNS/SSDP) was observed; configure the IP address manually or use a DHCP reservation.
- A client can still find it without the address: try a TCP connection to port 56525 on every host of the local subnet, and on open ports open the WebSocket and wait a few seconds for the first frame. Only a controller sends the login challenge `{"accessKey": …}` right away, so this identifies it without sending anything; close the connection without answering. On a /24 network this takes a few seconds with about 50 parallel attempts.
- **Port 80 (HTTP)** serves the static web app (`/`, `/assets/*.js`, `/assets/*.css`, `/manifest.json`, `/icons/*`). The server identifies as `Server: CPU482` and sends files gzip-compressed even when the client did not ask for it (use `curl --compressed`).
- **Port 56525 (WebSocket)** carries all data. Path: `/user`. A standard RFC 6455 handshake works; the web app sends `Origin: http://<controller-ip>`.
- Other ports checked on one installation (closed): 443 (HTTPS), 502 (Modbus TCP), 1883 (MQTT). A Modbus TCP interface reportedly exists only with a separate Ospa gateway.

Because the connection is unencrypted, platforms with transport security policies need an exception for local networking (e.g. `NSAllowsLocalNetworking` on Apple platforms).

## 3. Session flow

```
Client                                   Controller
  |---- WebSocket handshake (/user) ------->|
  |<--- {"accessKey":"848873933"} ----------|   challenge
  |---- {"accessKeyBack":"<sha1 hex>"} ---->|   response
  |<--- {"accessAllowed":true} -------------|   result
  |<--- {"m_TempIst_1_2":20.2, ... 42 keys}-|   full state, part 1
  |<--- {"m_ChlorozonAnlageStoerung2":...}--|   full state, part 2 (35 keys)
  |                                         |
  |---- {"code":200,"msg":"heartbeat"} ---->|   every 10 s
  |<--- {"m_TempIst_1_2":20.3} -------------|   changes only (deltas)
  |                 ...                     |
```

1. Open the WebSocket.
2. The controller immediately sends a challenge `{"accessKey": "<digits>"}`.
3. Answer with `{"accessKeyBack": "<hex>"}` (see [Authentication](#4-authentication)).
4. The controller answers `{"accessAllowed": true}` or `{"accessAllowed": false}`.
5. After a successful login it sends the **complete state** as two messages (77 datapoints in total on the observed firmware), within about 40 ms.
6. From then on it sends **only changed datapoints**, each message containing one or more keys.

## 4. Authentication

```
accessKeyBack = lowercase_hex( SHA1( accessKey + password ) )
```

- `accessKey` is the string received from the controller, `password` the controller password. Both are concatenated as UTF-8 strings without separator.
- If **no password is configured** on the controller, use an empty password: `SHA1(accessKey)`. The web app does exactly this on page load when it has no stored password, which is why many installations never ask for a login.
- Wrong password: `{"accessAllowed": false}`. Do not retry in a loop; ask the user.
- The web app sends the answer twice (200 ms apart) when the user logs in manually; once is sufficient.

Test vectors:

| accessKey | password | accessKeyBack |
|---|---|---|
| `848873933` | *(empty)* | `c4b96d3875475a4d957d1e25e5fb870ed3f6d739` |
| `848873933` | `secret` | `de59e196f6c9511eeaa186aede1b0108688d5bcd` |

**Security notes.** The `accessKey` is not random: it increased monotonically over days (about one per second), so it looks like a counter or clock value. SHA-1 over a predictable challenge and an unencrypted channel offer little protection. Keep the controller on a trusted network and do not expose ports 80 or 56525 to the internet; use a VPN for remote access.

## 5. Heartbeat

The web app sends every 10 seconds:

```json
{"code":200,"msg":"heartbeat"}
```

The controller does not answer it. Clients should send it to keep the connection alive. (It is unknown whether the controller closes idle connections without it.)

## 6. State messages

- Every message is a flat JSON object.
- **Datapoint keys start with `m_`**, e.g. `"m_TempIst_1_2": 20.2`. Strip the prefix to get the datapoint name (the web app does `key.substring(2)`).
- Keys without the prefix are protocol messages: `accessKey`, `accessAllowed`.
- Value types: boolean, number (integer or decimal), string, array of numbers, or `null`.
- Keep a dictionary of all datapoints and **merge** every message into it. Never replace the dictionary with a single message.
- The full state can arrive again at any time (see [Behavior](#9-behavior-and-timing)).

## 7. Datapoint reference

Types: `bool`, `int`, `float`, `string`, `int[]` (JSON array). "Observed" values are examples. Meanings marked *(inferred)* come from the web app code or observation, not from documentation.

### 7.1 Water values

The probes only measure correctly while water circulates. When the filter pump is off, `WasserwerteGueltig` is `false` and the values are meaningless (the web app then shows `-----`): they reflect the water standing at the probes in the equipment room. On one installation the temperature read about 20 °C with the pump off, while the pool was at about 6 °C. The controller still sends changes of these values. Right after a pump start the values need a few minutes to settle (see [§9](#9-behavior-and-timing)).

| Datapoint | Type | Unit | Meaning |
|---|---|---|---|
| `WasserwerteGueltig` | bool | | Water values valid. Show values only when `true` |
| `TempIst_1_2` | float | °C | Actual water temperature (one decimal) |
| `TempSoll_1` | float | °C | Target water temperature. Writable, see [§8](#8-writing-datapoints-commands) |
| `pHIst` | float | pH | Actual pH (two decimals) |
| `pHSoll` | float | pH | Target pH |
| `RedoxIst` | int | mV | Actual redox potential (ORP) |
| `RedoxSoll` | int | mV | Target redox potential |
| `Redoxregelung` | bool | | Redox control active. The web app only shows `RedoxSoll` when `true` |
| `ChlorIst` | float | mg/l | Actual free chlorine (two decimals) |
| `ChlorSoll` | float | mg/l | Target free chlorine |

### 7.2 Filter, heating, water supply

| Datapoint | Type | Meaning |
|---|---|---|
| `FilteranlageBetrieb` | bool | Filter pump running |
| `FilterBetriebsart` | int | Filter operating mode. `2` = timer program (observed). Temporary on/off ([§8](#8-writing-datapoints-commands)) is only allowed in mode `2`; otherwise the web app shows "Betrieb über Uhr erforderlich" (timer operation required). Other values unknown |
| `FilterLaufzeiten` | int[10] | Filter timer program, see [§7.3](#73-filter-timer-program-filterlaufzeiten) |
| `FilterpumpeVoruebergehendSchalten` | int | Temporary manual override: `0` none (follow program), `1` temporarily on, `2` temporarily off. The controller resets it to `0` at the next program start (see [§9](#9-behavior-and-timing)) |
| `Halblast` | bool | Half-load operation (reduced pump speed) *(inferred)* |
| `HeizungEin` | bool | Heating active |
| `MvFrischwasser` | bool | Fresh water solenoid valve open, i.e. the pool is being refilled |
| `SbEin` | bool | Pool ("Schwimmbad") operation on. Switched to `true` together with `FilteranlageBetrieb` when the pump started *(inferred)* |
| `MitWasserspeicher` | bool | Installation has a surge tank; enables the gutter cleaning feature |
| `RinneEin` | bool | Gutter cleaning running |

### 7.3 Filter timer program (`FilterLaufzeiten`)

Ten integers: three time windows of `[start, end, weekdayMask]`, followed by one trailing value.

```
[ start1, end1, mask1,  start2, end2, mask2,  start3, end3, mask3,  trailing ]
```

- `start`, `end`: seconds since local midnight (`43200` = 12:00, `86400` = 24:00).
- `mask`: weekday bit mask. `254` (`0b11111110`, bits 1–7) means every day. `0` disables the window. Bit 0 is unused.
- `trailing`: always `2` so far, meaning unknown.

Example confirmed against the controller display: `[43200, 57600, 254, 46800, 86400, 0, 0, 0, 0, 2]` = pump runs **daily 12:00–16:00**; window 2 (13:00–24:00) is disabled by mask `0`; window 3 is empty. The web app's default is `[25200, 64800, 254, 0, 0, 0, 0, 0, 0, 2]` (daily 07:00–18:00).

**Unconfirmed:** which bit is which weekday. Bit 1 = Monday … bit 7 = Sunday is a plausible guess.

### 7.4 Lighting

| Datapoint | Type | Meaning |
|---|---|---|
| `LichtVorhanden` | bool | Underwater light installed |
| `LichtDimmbar` | bool | Light is dimmable |
| `Uws1SchwimmbeckenEin` | bool | Underwater light ("Unterwasserscheinwerfer 1") in the pool on. Independent of the selected scene |
| `Uws1SchwimmbeckenDimmer` | int | Dimmer level, 0–100 %. Observed `100` with scene 0 and `0` with any other scene, so it seems to apply only to scene 0 |
| `DmxLichtsteuerungVorhanden` | bool | DMX light control installed (RGBW color scenes) |
| `LichtSzene` | int | Active light scene number. `0` is the default scene |
| `AppLichtSzene` | int[8] | Current scene: `[scene, operation, red, green, blue, white, speed, mode]`, see [§7.4.1](#741-light-scenes) |
| `AppLichtBtnFarben` | int[38] | Display colors for the scene buttons of the web app, see [§7.4.1](#741-light-scenes) |

#### 7.4.1 Light scenes

Installations with DMX control have RGBW color scenes, including a color change mode. The scene can be changed while the light is off; switching on and off (`Uws1SchwimmbeckenEin`) is independent of it.

`AppLichtSzene` layout, confirmed by selecting scenes in the web app and comparing the colors at the pool:

| Index | Meaning |
|---|---|
| 0 | Scene number |
| 1 | Operation. Always `0` in state messages; in commands see [§8](#8-writing-datapoints-commands) |
| 2 | Red, 0–255 |
| 3 | Green, 0–255 |
| 4 | Blue, 0–255 |
| 5 | White, 0–255 |
| 6 | Color change speed *(inferred)* |
| 7 | Mode: `0` static color, `1` color change *(inferred)* |

Observed scenes on one installation:

| Scene | `AppLichtSzene` | Color at the pool |
|---|---|---|
| 0 | `[0, 0, 0, 51, 255, 255, 0, 0]` | Blue with white (default scene, dimmer 100) |
| 2 | `[2, 0, 255, 255, 0, 0, 0, 0]` | Yellow |
| 4 | `[4, 0, 36, 255, 80, 0, 0, 0]` | Green |
| 5 | `[5, 0, 238, 0, 255, 255, 177, 1]` | Color change |

When a scene is selected, the controller sends `LichtSzene`, `AppLichtSzene` and `Uws1SchwimmbeckenDimmer` together in one message. While a user browses scenes in the web app, `AppLichtSzene` is repeated about once per second (answers to the web app's "get scene" requests).

`AppLichtBtnFarben` starts with two values (`255, 1`, meaning unknown) followed by six values per scene in the same order as `AppLichtSzene[2…7]`: red, green, blue, white, speed, mode. They resemble the scene colors but are not identical (e.g. scene 5: `238, 223, 255, 223, 177, 1` vs. `238, 0, 255, 255, 177, 1`), so they are display colors for the buttons rather than the DMX values. The web app colors each scene button with the first three values and shows a rainbow instead when the mode value is non-zero.

**How the web app's light dialog works** (from its code): with `DmxLichtsteuerungVorhanden` it shows an on/off button and six scene buttons (scenes 0–5) and **no dimmer**; the dimmer slider (`Uws1SchwimmbeckenDimmer`) appears only for `LichtDimmbar` installations without DMX. Tapping a scene button sends *select* (operation 1). Holding a scene button for 300 ms sends *get* (operation 0) repeatedly until `AppLichtSzene` reports that scene, then opens a color editor (color wheel for red/green/blue, a slider for white, speed and mode) that previews with *set* (2) and ends with *save* (3) or *cancel* (4). The web app also reads scene names from configuration variables `s_NameLichtszene1` … `s_NameLichtszene9`, which suggests up to nine scenes; where the controller provides them is unknown.

### 7.5 Cover

| Datapoint | Type | Meaning |
|---|---|---|
| `AbdeckungVorhanden` | bool | Motorized cover installed |
| `WebAbdeckungSichtbar` | bool | Cover control enabled for the web app |
| `AppAbdeckung` | int[7] | Cover state and command array |

`AppAbdeckung` in state messages:

| Index | Meaning |
|---|---|
| 0 | Cover number (always `1` on single-cover installations) |
| 1 | Operation (in commands: `1` stop, `2` move); `0` in state messages |
| 2 | Read by the web app as "opening"; **never set** in a recorded open/close cycle |
| 3 | Last button pressed was "open" |
| 4 | Read by the web app as "closing"; **never set** in a recorded open/close cycle |
| 5 | Last button pressed was "close" |
| 6 | Opaque value used in commands; `0` in state messages |

Observed on a real installation while opening, stopping and closing the cover from the web app:

- **Only the last button pressed is reported**, immediately: `[1,0,0,1,0,0,0]` after "open", `[1,0,0,0,0,1,0]` after "close", `[1,0,0,0,0,0,0]` after "stop". Nothing is reported while the cover moves or when it reaches an end position. There is no position.
- **Every press is broadcast as a message of its own**, even when the value does not change (pressing the same button twice). The full state that the controller broadcasts to all clients whenever a client logs in also contains `AppAbdeckung`, together with `AbdeckungVorhanden`, so the two can be told apart.
- **The stop command does not stop the cover.** It only changes the reported buttons. Sending the **same direction again** while the cover moves stops it.
- The controller does not report which client sent a command.

### 7.6 Messages (warnings and faults)

Boolean datapoints; `true` means active. `Sammelstoerung` (collective fault) and `SammelWarnung` (collective warning) summarize them.

**Faults** (the web app shows a red alert):

| Datapoint | Meaning |
|---|---|
| `AlarmLeckageErkannt` | Leak detected: the Aqua Stop valve was closed because the water meter registered flow although the fresh water valve was closed |
| `AbschaltenWegenDurchflussmangel` | Filter pump switched off due to insufficient flow |
| `AlarmMaxFrischwasserNachspeisung` | Maximum fresh water refill amount exceeded |
| `ErrTestAquaStop1`, `ErrTestAquaStop2` | Aqua Stop self-test 1/2 failed |
| `pHMinAlarmEin`, `pHMaxAlarmEin` | pH too low (corrosion hazard) / too high (poor disinfection) |
| `RedoxMinAlarmEin`, `RedoxMaxAlarmEin` | Redox too low / too high |
| `ChlorMinAlarmEin`, `ChlorMaxAlarmEin` | Chlorine too low / too high |
| `DurchflussmangelMesswertgeber` | Insufficient flow at the measuring cell; control not possible |
| `DurchflussWaechter` | Circulation too low (flow switch); control is switched off |
| `FilterPpeStoerung` | Filter pump fault |
| `Trockenlaufschutz` | Dry-run protection triggered |
| `SpuelstopExtern` | Filter backwash aborted (external stop) |
| `AbdeckungZeitueberschreitung` | Cover timeout; filter pump off |
| `TemperaturSicherungChlozAlarm` | Water too cold for the BlueClear (salt electrolysis) unit; unit switched off |
| `ChlorozonAnlageStoerung1`…`4` | Fault of BlueClear unit 1–4 |
| `KomFehlerChlorozonAnlage1`…`4` | Communication error with BlueClear unit 1–4 |
| `KomFehlerAnalogmodul` | Communication error with the analog module |
| `KomFehlerFiltersteuerung` | Communication error with the filter control |
| `KomFehlerAquaStop` | Communication error with Aqua Stop |
| `KomFehlerRolloansteuerung` | Communication error with the cover control |
| `KomFehlerCompactLichtModul` | Communication error with the light module |

**Warnings** (the web app shows an information icon):

| Datapoint | Meaning |
|---|---|
| `ChlorozonAnlageSalzmangel1`…`4` | BlueClear unit 1–4: refill salt |
| `DosiermittelReservePhHeben` | pH increaser running low |
| `DosiermittelReservePhSenken` | pH reducer running low |
| `DosiermittelReserveChlor` | Chlorine running low |
| `DosiermittelReserveFlockung` | Flocculant running low |
| `DosiermittelLeerPhHeben` | pH increaser empty |
| `DosiermittelLeerPhSenken` | pH reducer empty |
| `DosiermittelLeerChlor` | Chlorine empty |

### 7.7 System

| Datapoint | Type | Meaning |
|---|---|---|
| `Anlagenname` | string | Installation name, e.g. `"Schwimmbad"` |
| `SysSprache` | int | Display language: `0` de-DE, `1` en-US, `2` fr, `3` it, `4` es, `5` ru, `6` nl-NL, `7` tr, `8` nl-BE |

## 8. Writing datapoints (commands)

> ⚠️ **Except for the target temperature and switching the light, none of the commands below has been verified by the author against a real controller.** They are taken from the web app code. Read the [safety note](#ospa-compactcontrol-web-s--local-websocket-api) first.

Writing uses the same format as reading: send the datapoint with the `m_` prefix and the new value. The web app's generic settings dialog builds commands as `{"m_" + datapoint: value}`.

| Action | Message | Notes |
|---|---|---|
| Set target temperature | `{"m_TempSoll_1": 28.0}` | Step 0.2 °C, range 3–38 °C in the web app's settings (8–38 °C in another dialog). The web app sends the value with `JSON.stringify` when the user confirms (`28`, `28.2`); cancelling sends the previous value again. It adds the steps as floating point numbers, so values like `28.200000000000003` can occur; rounding to one decimal is recommended. **Verified on a real controller:** the controller acknowledges the write within about 0.3 s by sending the new value as a normal delta (`{"m_TempSoll_1":5.2}`); an integer such as `5` is accepted and reported back as `5.0`. |
| Light on / off | `{"m_Uws1SchwimmbeckenEin": true}` / `false` | **Verified on a real controller:** acknowledged within about 0.2 s with the same value as a delta (`{"m_Uws1SchwimmbeckenEin":true}`). |
| Dim light | `{"m_Uws1SchwimmbeckenDimmer": 70}` | 0–100 |
| Filter pump temporarily on | `{"m_FilterpumpeVoruebergehendSchalten": 1}` | Only in `FilterBetriebsart == 2` |
| Filter pump temporarily off | `{"m_FilterpumpeVoruebergehendSchalten": 2}` | |
| Back to timer program | `{"m_FilterpumpeVoruebergehendSchalten": 0}` | The web app sends `0` when the active button is pressed again |
| Start gutter cleaning | `{"m_RinneEin": 1}` | Only with `MitWasserspeicher` |
| Acknowledge alarm | `{"m_AlarmLeckageErkannt": 0}`, `{"m_ErrTestAquaStop1": 0}`, `{"m_ErrTestAquaStop2": 0}`, `{"m_AlarmMaxFrischwasserNachspeisung": 0}`, `{"m_AbschaltenWegenDurchflussmangel": 0}` | |
| **Open cover** ⚠️ | `{"m_AppAbdeckung": [1, 2, 1, 0, 0, 0, 15684]}` | Danger to life if people are in the water |
| **Close cover** ⚠️ | `{"m_AppAbdeckung": [1, 2, 0, 0, 1, 0, 23547861]}` | Danger to life if people are in the water |
| Stop cover | `{"m_AppAbdeckung": [1, 1, 0, 0, 0, 0, 0]}` | Sent by the web app, but **does not stop the cover**; send the same direction again instead ([§7.5](#75-cover)) |
| Light scene: get | `{"m_AppLichtSzene": [scene, 0, 0, 0, 0, 0, 0, 0]}` | |
| Light scene: select | `{"m_AppLichtSzene": [scene, 1, 0, 0, 0, 0, 0, 0]}` | |
| Light scene: set (preview) | `{"m_AppLichtSzene": [scene, 2, r, g, b, w, speed, mode]}` | Value layout as in [§7.4.1](#741-light-scenes) |
| Light scene: save | `{"m_AppLichtSzene": [scene, 3, r, g, b, w, speed, mode]}` | |
| Light scene: cancel | `{"m_AppLichtSzene": [scene, 4, 0, 0, 0, 0, 0, 0]}` | |

Observed for *get*, *set* and *cancel* (the light was off): *get* is answered within about 0.2 s with `AppLichtSzene` holding the scene's stored values (operation `0`); *set* is echoed with the sent values (operation `0`); *cancel* reports the stored values again together with `Uws1SchwimmbeckenDimmer`. The active scene (`LichtSzene`) and the light's on/off state did not change. The stored values can differ a lot from the button color in `AppLichtBtnFarben` (a scene shown as yellow button stored green). After *save* the controller updates `AppLichtBtnFarben` itself: the button color is the light color brightened by the white channel (each channel at least about 0.875 × white; white 255 gives 223), e.g. stored `234, 255, 0, W 255` → button `234, 255, 223, 223`.

The first element of `AppAbdeckung` is the cover number; installations with several covers use `1…n`.

**Other datapoints.** Because writing is generic, the controller might also accept writes to datapoints the web app never writes (e.g. `pHSoll`, `RedoxSoll`, `ChlorSoll`, `FilterLaufzeiten`, `FilterBetriebsart`). This is untested. Such writes could change water chemistry or the filter program; the web app deliberately leaves them to the controller's own display.

## 9. Behavior and timing

Observed on one installation:

- **Several clients can be connected at the same time.** A second client logged in while the first stayed connected.
- **Every login triggers a full state for all clients.** When any client logs in, *all* connected clients receive the complete state (both messages) again. Clients must handle full states at any time. Confirmed again when a user opened the web app while another client was connected.
- **Changes made elsewhere are pushed to all clients.** Switching the light or selecting scenes in the web app produced state messages on a second, passive client within the same second.
- **Deltas** contain only changed datapoints. With the pump off, the water temperature changed by 0.1 °C roughly every 15 minutes and pH by 0.01 occasionally, even though `WasserwerteGueltig` was `false`.
- **Pump start sequence** (filter pump switched on temporarily from the web app, winter, cold pool):

  | Time | Message |
  |---|---|
  | +0 s | `{"m_FilterpumpeVoruebergehendSchalten": 1}` |
  | +2 s | `{"m_SbEin": true, "m_FilteranlageBetrieb": true}` |
  | +3 s | `{"m_TempIst_1_2": 21.0, "m_RedoxIst": 711, "m_pHIst": 6.84, "m_ChlorIst": 0.04, "m_WasserwerteGueltig": true}` |
  | then | Water values about once per second |

- **Pump stop sequence** (filter pump switched off temporarily from the web app):

  | Time | Message |
  |---|---|
  | +0 s | `{"m_FilterpumpeVoruebergehendSchalten": 2}` |
  | +2 s | `{"m_ChlorIst": 0.71, "m_SbEin": false, "m_FilteranlageBetrieb": false}` |
  | +3 s | `{"m_TempIst_1_2": 5.5, …, "m_WasserwerteGueltig": false}` |
  | then | The values keep changing (e.g. chlorine falling quickly), although they are no longer valid |

- **Temporary overrides last until the next program start.** After "temporarily on" (`1`) the value stayed `1` for about 30 minutes until the user chose "temporarily off" (`2`); switching from on to off goes directly from `1` to `2`, not via `0`. At the next start of the timer program the controller reset the override and started the pump:

  | Time | Message |
  |---|---|
  | 12:00:20 | `{"m_FilterpumpeVoruebergehendSchalten": 0}` |
  | 12:00:22 | `{"m_SbEin": true, "m_FilteranlageBetrieb": true}` |
  | 12:00:23 | `{"m_TempIst_1_2": 17.0, …, "m_WasserwerteGueltig": true}` |

  So "temporarily off" means "off until the next program window starts". Clients can show the next program start while the override is active.
- **Fresh water refill** was observed as `{"m_MvFrischwasser": true}` followed 23 seconds later by `{"m_MvFrischwasser": false}`, about 35 minutes after the pump started.
- **Values settle slowly after the pump starts.** `WasserwerteGueltig` became `true` three seconds after the pump started, but the probes still showed the water standing in the pipes and the equipment room. The temperature fell from 21.0 °C to about 6 °C over roughly three minutes (the actual pool temperature in winter), pH rose from 6.80 to over 7.2, and chlorine peaked at 0.49 mg/l before falling. Clients should treat values in the first minutes after a pump start as provisional.
- **While the pump runs, values update often:** roughly every 1–3 seconds per value during settling, each message carrying only the values that changed.
- The web app reconnects every 3 seconds after a connection loss, without limit.
- The controller does not reply to the heartbeat.

## 10. Client implementation checklist

- [ ] Connect to `ws://<ip>:56525/user`.
- [ ] Answer `accessKey` with `SHA1(accessKey + password)` as lowercase hex; support an empty password.
- [ ] Stop and report on `accessAllowed: false`; do not retry automatically.
- [ ] Keep a datapoint dictionary and merge each message; strip the `m_` prefix.
- [ ] Accept full states at any time (another client logging in).
- [ ] Send `{"code":200,"msg":"heartbeat"}` every 10 seconds.
- [ ] Reconnect after errors with a delay (e.g. 3 seconds).
- [ ] Hide or mark water values while `WasserwerteGueltig` is `false`.
- [ ] Treat unknown datapoints and value types gracefully (firmware differences).
- [ ] Guard every write; require explicit confirmation for the cover.

## 11. Examples

### Python (read-only, standard library + `websockets`)

```python
import asyncio, hashlib, json
import websockets  # pip install websockets

async def main(host: str, password: str = ""):
    state = {}
    async with websockets.connect(f"ws://{host}:56525/user", origin=f"http://{host}") as ws:
        async def heartbeat():
            while True:
                await asyncio.sleep(10)
                await ws.send(json.dumps({"code": 200, "msg": "heartbeat"}))
        hb = asyncio.create_task(heartbeat())
        try:
            async for raw in ws:
                msg = json.loads(raw)
                if "accessKey" in msg:
                    digest = hashlib.sha1((msg["accessKey"] + password).encode()).hexdigest()
                    await ws.send(json.dumps({"accessKeyBack": digest}))
                elif "accessAllowed" in msg:
                    if not msg["accessAllowed"]:
                        raise SystemExit("wrong password")
                else:
                    state.update({k[2:]: v for k, v in msg.items() if k.startswith("m_")})
                    valid = state.get("WasserwerteGueltig")
                    print(f'pump={state.get("FilteranlageBetrieb")} '
                          f'temp={state.get("TempIst_1_2") if valid else "-"}')
        finally:
            hb.cancel()

asyncio.run(main("192.0.2.10"))
```

### Command line (`websocat`)

```sh
websocat ws://192.0.2.10:56525/user
# receive {"accessKey":"..."}, then type (for an empty password):
# {"accessKeyBack":"<sha1 of the accessKey>"}
```

## 12. Open questions

- Weekday bit order in `FilterLaufzeiten` and the meaning of its last element.
- Values of `FilterBetriebsart` other than `2`.
- Exact semantics of `AppAbdeckung`: the large numbers in open/close commands, whether indices 2 and 4 are ever set, and whether a key switch at the pool is reported.
- Confirmation of the light scene speed/mode values, the first two values of `AppLichtBtnFarben`, and the number and names of the scenes.
- Whether the controller accepts writes to datapoints the web app never writes.
- Whether idle connections without heartbeat are closed, and after how long.
- Differences between firmware versions and the related `CPR` and `BC` controller models, whose web app variants expose more datapoints (attractions, counter-current systems, climate control, pool robots).

## 13. How this was found

- The web app is a Quasar/Vue 3 single-page app. Its JavaScript bundles (served from `/assets/`) contain the WebSocket URL, the login logic (CryptoJS SHA-1), the device store with all datapoint names and the commands.
- The same web app source supports three controller models (`CCS`, `CPR`, `BC`), selected at build time. The CompactControl Web S uses `CCS`; its controller sent exactly the 77 datapoints of that model.
- Traffic was observed passively by connecting a script that logs in like the web app, sends heartbeats and records messages. No commands were sent while writing this document.
