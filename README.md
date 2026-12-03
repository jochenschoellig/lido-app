<div align="center">

<img src="docs/images/app-icon.png" width="128" alt="Lido app icon">

# Lido

**Pool control for Ospa pools, as a real app on iPhone, iPad and Mac.**

A native companion app for the **Ospa‑CompactControl® Web S** pool controller:
water values, messages, target temperature, filter pump, light and cover, without a browser.

![iOS 27](https://img.shields.io/badge/iOS-27-17274F?logo=apple&logoColor=white)
![iPadOS 27](https://img.shields.io/badge/iPadOS-27-17274F?logo=apple&logoColor=white)
![macOS 27](https://img.shields.io/badge/macOS-27-17274F?logo=apple&logoColor=white)
![Swift 6](https://img.shields.io/badge/Swift-6-F05138?logo=swift&logoColor=white)
![SwiftUI](https://img.shields.io/badge/UI-SwiftUI%20%2B%20Liquid%20Glass-1F7AB8)
![Languages](https://img.shields.io/badge/languages-26-1F7AB8)
![Status](https://img.shields.io/badge/status-pre--release-orange)
![License: MIT](https://img.shields.io/badge/license-MIT-17274F)

[Who it is for](#-who-it-is-for) •
[Why not the web app?](#-why-not-just-use-the-web-app) •
[Screenshots](#-screenshots) •
[Getting started](#-getting-started) •
[How it works](#-how-it-works) •
[Roadmap](#-roadmap) •
[License](#-license)

</div>

> [!IMPORTANT]
> **Lido is an unofficial app.** It is not made, endorsed or supported by Ospa Schwimmbadtechnik.
> It talks to your controller the same way Ospa's own web app does, on your local network.
> Ospa and CompactControl are trademarks of their respective owners.

<br>

<p align="center">
  <img src="docs/images/iphone.png" width="760" alt="Six iPhone screens: the dashboard with water values and a message, the target temperature card, the light card with scenes, the color editor, the cover card while closing, and the filter pump card">
</p>

## 🏊 Who it is for

You have a pool with an **Ospa‑CompactControl® Web S**, the controller with a small web app that you open in a browser
on your home network. You want to check the water and switch things **quickly, from the couch or the pool side**,
on the devices you already use.

Lido gives you exactly that, as an app that feels like it was made by Apple:

| | |
|---|---|
| 💧 **Water values** | Temperature, pH, chlorine and redox with their targets, live. |
| 🚨 **Messages** | Faults and warnings in plain words, with what to do. |
| 🌡️ **Target temperature** | A big slider like the thermostat in Apple Home, 0.2 °C steps. |
| 🌀 **Filter pump** | Running until when, or when it starts next. Switch it on or off. |
| 💡 **Light** | Tap to switch, pick a scene, edit colors and color change speed. |
| 🪟 **Cover** | Open, close and stop, with a safety concept built in. |

## ✨ Why not just use the web app?

The controller's web app works, but it is a web page on a local IP address. Lido turns it into an app.

| | Ospa web app (browser) | Lido |
|---|---|---|
| **Opening it** | Type or bookmark an IP address; browsers warn that the page is “not secure”[^http] | Tap the app icon. It connects by itself. |
| **Devices** | A browser tab | Native app for iPhone, iPad and Mac |
| **Overview** | A web page, controls open in dialogs | One screen of tiles, like Apple Home |
| **Filter pump** | Buttons for temporarily on and off | The timer program right in the tile: “until 8:00 PM”, “Starts 12:00 PM” |
| **Cover** | Warning and confirmation, then a single click | Warning, then **press and hold for 2 seconds**; a stop that really stops |
| **Light scenes** | A dialog with a color wheel | Tap a color circle; press and hold it to edit with big sliders |

### 📱 Native, not a browser tab

- **No certificate warnings, no IP address to remember.** The app keeps the address for you and connects as soon as you open it.
- **Live values.** The controller pushes every change at once; the app shows it without reloading.
- **Made for every screen.** iPhone, iPad and a true Mac app (not an iPad app on the Mac), down to the narrow outer display of the iPhone Duo.
- **Liquid Glass and haptics**, like the rest of your system.

### 👀 Everything at a glance

- **Tiles like Apple Home**: water values first, then filter pump, cover and light.
- **The timer program in the filter pump tile**: when it runs until, or when it starts next.
- **Honest water values.** The controller only measures while the pump runs. When it is off, the app says **“No Measurement”** instead of showing old numbers. After a pump start it shows **“Values are settling …”** until the readings are stable.
- **Messages you can understand**, such as “pH too high” with the advice “Poor disinfection. Lower the pH immediately and check the dosing.”
- **Connection status you can trust.** If the connection drops, everything turns grey with the time of the last update.

### 🛡️ A safer cover

Operating a pool cover can be dangerous when people are in the water. The app adds safety on top of the web app:

- The warning is always visible right above the buttons.
- **Open** and **Close** must be **held for 2 seconds**, like the skip button on Netflix. A tap does nothing.
- **Stop** works with one tap and really stops the cover. (The web app's stop button does not stop the cover on the tested installation; pressing the same direction again does, and that is what the app sends.)
- While it moves, the app shows **“Closing … about 144 s left”**, and afterwards **Open**, **Closed** or **Partly open**.
- The cover is locked without a connection or when the controller reports a cover fault.

### 💡 Simpler light

- **Tap the light tile** to switch it on or off. **Press and hold** to open the colors.
- **Scenes as color circles.** Picking one does not switch the light on, so you can prepare the color for later.
- **Edit a scene's color** with a hue and a white slider, or its **color change speed**, and see it in the pool while you drag.

## 📸 Screenshots

All screenshots use the built‑in demo data.

<details open>
<summary><b>iPad</b>: the same tiles with more room, cards open in place</summary>
<br>
<p align="center">
  <img src="docs/images/ipad.png" width="760" alt="Two iPad screens: the dashboard with a message, and the light card opened above the tiles">
</p>
</details>

<details open>
<summary><b>iPhone Duo</b>: unfolded, and even on the narrow outer display</summary>
<br>
<p align="center">
  <img src="docs/images/duo-inner.png" width="760" alt="Two screens on the unfolded iPhone Duo: the dashboard with a message, and the cover card while closing">
</p>
<p align="center">
  <img src="docs/images/duo.png" width="760" alt="Three screens on the outer display of the iPhone Duo: the dashboard, the cover card and the target temperature card">
</p>
</details>

<details open>
<summary><b>Mac</b>: a real Mac app, controls open as popovers</summary>
<br>
<p align="center">
  <img src="docs/images/mac.png" width="760" alt="Three Mac windows: the dashboard with a message, the cover popover while closing, and the light popover with scenes">
</p>
</details>

## 🚀 Getting started

### Requirements

- An **Ospa‑CompactControl® Web S** on your home network. Lido finds it; you only need its IP address if the search does not.
- iPhone or iPad with **iOS / iPadOS 27**, or a Mac with **macOS 27**
- The controller's password, only if one is set

### Install

**[Join the beta on TestFlight](https://testflight.apple.com/join/v3J7WR2r)** for iPhone, iPad and Mac. Open the link on your device; it installs
[TestFlight](https://apps.apple.com/app/testflight/id899247664) first if needed. The App Store release follows.

<details>
<summary><b>Build from source</b></summary>
<br>

1. Install **Xcode 27.2** or later.
2. Copy `Config/Local.xcconfig.example` to `Config/Local.xcconfig` and enter your Apple Developer team ID.
   The file is ignored by git.
3. Open `Lido.xcodeproj` and choose the **Lido** scheme.
4. Pick your iPhone, iPad or **My Mac** and press **Run**.

The controller logic lives in the Swift package `OspaKit`, which you can test on its own:

```sh
cd OspaKit && swift test
```

</details>

### First launch

1. On the welcome screen, choose **Set Up Controller**.
2. Lido searches your local network for the controller. It only checks which device answers like an Ospa controller and sends
   nothing to it. Pick your controller, or enter its **IP address** by hand. Add the **password** only if one is set;
   it is stored in the keychain.
3. Done. The dashboard fills with your pool's values.

> [!TIP]
> No controller at hand? Choose **View Demo** on the welcome screen, or turn on **Show Demo Data** in Settings, to try everything with three scenarios:
> pump off, pump running, and pump running with messages. Nothing is sent to a controller in demo mode.

## 🔒 Safety

> [!WARNING]
> **Only operate the cover when you can see the pool.** There is danger to life if people are in the water.
> The cover will never be available from widgets, Siri, Shortcuts or the Action button, because none of them can show
> the warning or require holding the button.

- The controller does not report where the cover is. The app works out **Open**, **Closed** and **Partly open** from the
  presses it saw and the measured travel time. If someone uses a remote control the controller does not report, the
  state shown can be wrong.
- Every command is confirmed by the controller. If it does not confirm within 5 seconds, the app shows an error and the
  real value again.

## 🛠 How it works

```mermaid
flowchart LR
    subgraph home["🏠 Your home network"]
        app["📱 Lido<br/>iPhone · iPad · Mac"]
        ctl["🎛️ Ospa-CompactControl® Web S"]
        app <-- "WebSocket · JSON<br/>live updates and commands" --> ctl
    end
    ctl --- equipment["🌀 Filter pump · 💡 Light<br/>🪟 Cover · 🔥 Heating"]
```

- **Local only.** The app talks directly to your controller on your home network, just like the web app.
  There is no cloud, no account and no server in between, and no data leaves your network.
- **Live.** The controller pushes every change over the connection. The app sends a heartbeat every 10 seconds and
  reconnects on its own.
- **A closed list of commands.** The app can only send the commands it was built for: target temperature, light,
  light scenes, filter pump and cover.
- **Documented.** The controller's interface is described in [its own repository](https://github.com/jochenschoellig/ospa-compactcontrol-api).
- **Native.** SwiftUI with Liquid Glass, one code base for iPhone, iPad and Mac, Swift 6 with strict concurrency.

<details>
<summary><b>Project structure</b></summary>
<br>

| Path | What it is |
|---|---|
| `Lido/` | The SwiftUI app for iPhone, iPad and Mac |
| `OspaKit/` | Swift package with the controller protocol, state model and commands, no UI |
| `LidoUITests/` | UI tests with the demo data |
| `docs/` | Specification and notes on the controller's interface |
| `tools/` | Helper scripts, e.g. `simulator.sh`, which starts the [API repository's](https://github.com/jochenschoellig/ospa-compactcontrol-api) simulated controller for testing commands without touching a real pool |

</details>

## 🌍 Languages

The app follows your device's language. It speaks German, English, French, Spanish, Catalan, Italian, Portuguese,
Dutch, Swedish, Danish, Norwegian, Finnish, Polish, Czech, Slovak, Hungarian, Romanian, Croatian, Slovenian, Bulgarian,
Ukrainian, Russian, Estonian, Latvian, Lithuanian and Greek.

> [!NOTE]
> Apart from German and English, the translations have not yet been reviewed by native speakers. Corrections are welcome.

## 🔗 Related projects

| Project | What it is | Status |
|---|---|---|
| [**Ospa-CompactControl Web S – Local API**](https://github.com/jochenschoellig/ospa-compactcontrol-api) | Documentation of the controller's local WebSocket API, with a spec, a Python client and a simulator, so others can build on it | Available |
| **Ospa for Home Assistant** | An integration that brings the controller into Home Assistant | *Coming soon* |

## 🗺 Roadmap

**Done**

- [x] Pool state with water values, timer program and connection status
- [x] Faults and warnings in plain words
- [x] Target temperature
- [x] Light: switch, scenes, edit colors and speed
- [x] Filter pump on and off
- [x] Cover with warning, press and hold, and a working stop
- [x] 26 languages

**Next**

- [x] Public beta on TestFlight
- [ ] App Store release
- [ ] Widgets for the Home Screen and Lock Screen
- [ ] Control Center, Siri and Shortcuts, Action button (never for the cover)
- [ ] Access from outside the home network, for example over a VPN, with the cover locked while away
- [ ] More settings, such as the pH and chlorine or redox targets

## 📄 License

Lido is released under the [MIT License](LICENSE.md). The license covers the code; it grants no rights to the names
Ospa or CompactControl.

[^http]: The controller serves its web app over plain HTTP on your local network. Browsers mark such pages as not secure.
