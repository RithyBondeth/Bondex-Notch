<div align="center">

# Bondex Notch

**A free, open-source macOS utility that turns the display notch into a live Liquid Glass & Floating Island surface, plus the interactive website that distributes it.**

[![Release](https://img.shields.io/github/v/release/RithyBondeth/Bondex-Notch?style=for-the-badge&color=3CC1F6&label=Release)](https://github.com/RithyBondeth/Bondex-Notch/releases/latest)
[![License: MIT](https://img.shields.io/badge/License-MIT-6FE3B0?style=for-the-badge)](LICENSE)
![Swift 6](https://img.shields.io/badge/Swift_6-F05138?style=for-the-badge&logo=swift&logoColor=white)
![SwiftUI](https://img.shields.io/badge/SwiftUI-0D96F6?style=for-the-badge&logo=swift&logoColor=white)
![macOS 14+](https://img.shields.io/badge/macOS_14+-000000?style=for-the-badge&logo=apple&logoColor=white)
![Next.js 16](https://img.shields.io/badge/Next.js_16-000000?style=for-the-badge&logo=nextdotjs&logoColor=white)

[Website](https://bondex-notch.bondeth.site) · [Download Latest (.dmg)](https://github.com/RithyBondeth/Bondex-Notch/releases/latest/download/Bondex.Notch.dmg) · [Release Notes](https://github.com/RithyBondeth/Bondex-Notch/releases/latest) · [Install via Homebrew](#install-with-homebrew)

</div>

---

<!-- product-images:start -->

## Product preview

<p align="center">
  <img src="docs/product-images/hero.png" alt="Bondex Notch v1.3 — Liquid Glass notch & Floating Island for 7 AI agents, music, hardware controls, and daily tools." width="100%">
</p>

<table>
<tr>
  <td width="33%"><img src="docs/product-images/feature-01.png" alt="Know what’s happening. — Live AI agents, music playback, focus timers, and an inline compact notch switcher in one view." width="100%"></td>
  <td width="33%"><img src="docs/product-images/feature-02.png" alt="Every agent, one glance. — Follow 7 AI coding agents with live session clocks, rate limits, and 100% local spend tracking." width="100%"></td>
  <td width="33%"><img src="docs/product-images/feature-03.png" alt="System controls. Zero switching. — Sparklines, Bluetooth, Focus DND, audio & mic routing, display brightness, and device batteries." width="100%"></td>
</tr>
</table>

<!-- product-images:end -->

## Overview

Bondex Notch turns your MacBook's display notch — or a detached **Floating Island** capsule on external monitors — into a calm, Liquid Glass control surface for what your Mac is doing: AI coding agents, music playback, hardware controls, downloads, meetings, camera mirror, wellness nudges, and a drag-and-drop shelf. It runs as a lightweight menu-bar agent (`LSUIElement`) with no Dock icon, never steals focus, and passes clicks straight through to the apps underneath.

This repository contains the native app, its Homebrew Cask tap, and its interactive marketing site:

| Directory                               | Contents                                                                                                 |
| --------------------------------------- | -------------------------------------------------------------------------------------------------------- |
| [`bondex-notch-app`](bondex-notch-app/) | Native macOS app: Swift 6 (strict concurrency), SwiftUI, AppKit, and Sparkle EdDSA-signed updates        |
| [`bondex-notch-web`](bondex-notch-web/) | Interactive website & download hub: Next.js 16, React 19, TypeScript, WebGL Liquid Silk wallpaper, Vercel |
| [`Casks`](Casks/)                       | Homebrew Cask tap (`Casks/bondex-notch.rb`) for one-command installation and upgrades via `brew`         |
| [`docs`](docs/)                         | Product artwork kit (`docs/product-images/`) and original project proposal                               |

## Features

- **14 Full-Notch Theme Styles & Pixel Collection:** Transform the entire notch — backdrop art, recessed tab tray, card borders, buttons, camera bezel, and matching Wellness Buddy skins — across Minimal & Pro (**Classic Dark** bezel match, Titanium Silver, Champagne Editorial), **Pixel & 8-Bit** (Pixel Arcade, Pixel Dungeon, Pixel Pastel, Pixel Matrix), Hero & Sci-Fi, Royal & Aesthetic, and Cozy & Nature collections.
- **Liquid Glass & Floating Island:** Four live panel styles (Liquid Glass with behind-window vibrancy, Soft Gradient, Accent Tint, and Pure Black) drawn with continuous G2 cubic Bézier `NotchShape` geometry — attached seamlessly to a MacBook hardware bezel or detached as a Floating Island capsule on external displays.
- **Redesigned notch UI & Inline Live Notch Switcher:** Full-width recessed dark-glass tab tray with hover-expanding labels, live status badges, and an inline bottom switcher to toggle directly between Playing, Agents, Focus, Buddy, and Live peeks without leaving the notch.
- **7 AI coding agents & local usage dashboard:** Live multi-session tracking with official brand logos, overlapping multi-agent compact peek stacks (`3 active`), click-to-focus terminal/IDE jumping, **"Needs you"** alerts, auto-synced hooks, and 100% on-device rate-limit & API-value spend analytics for **Claude Code**, **Codex**, and **Antigravity** (plus live presence & hooks for **Cursor**, **Gemini CLI**, **OpenCode**, and **Ollama**).
- **Interactive hardware controls & Dynamic-Island HUDs:** Event-driven HUD readouts beside the notch for volume, mute, display brightness, keyboard backlight, battery/charging, Bluetooth, Focus DND, Caps Lock, Keep Awake, and microphone mute — plus full inline sliders, **audio output & microphone input switchers**, a **Bluetooth device drawer**, and live CPU/Memory/Battery/Network sparklines + connected accessory batteries in System.
- **Pre-meeting Camera Mirror:** Toggle a quick live camera check directly inside the notch before joining calls.
- **Now Playing & zero-setup browser media:** Interactive timeline scrubbing, artwork-tinted ambient glow, and inline volume/output routing for Apple Music, Spotify, and browser audio tabs — with automatic zero-setup CoreAudio detection plus an optional bundled **Companion Browser Extension** (Native Messaging) for Dia, Chrome, Arc, Brave, Edge, and Firefox.
- **Drag-and-drop Shelf, Clipboard History & Quick Capture:** Persistent file shelf with **Quick Look**, direct **AirDrop**, Share Sheet, and Copy Path; memory-only privacy-first clipboard history with UTM stripping; and keyboard-first Quick Capture (`⌃⌥ C`) with optional on-device Apple Intelligence tagging and action items.
- **Focus timers, Calendar meetings & Wellness Buddy:** Restart-safe focus timer with CLI/Shortcut control, opt-in upcoming meeting alerts with one-click Join links across major providers, Keep Awake presets, and a gentle posture/hydration/break companion.
- **Command Palette, Shortcuts & Smart Profiles:** Global permission-free shortcuts (`⌃⌥ Space`, `⌃⌥ C`, `⌃⌥ P`), customizable quick actions, Apple Shortcuts App Intents, and automatic display/app/focus profiles.
- **Privacy indicators & signed automatic updates:** Event-driven camera/microphone indicators (zero camera/mic permissions required), Sparkle EdDSA-verified auto-updates, and a universal Apple Silicon + Intel build.

## Tech Stack

| Area           | Technology                                                        |
| -------------- | ----------------------------------------------------------------- |
| App            | Swift 6, SwiftUI, AppKit, CoreAudio, IOKit, Swift Package Manager |
| Updates        | Sparkle (EdDSA-signed appcast and update enclosures)              |
| Distribution   | GitHub Releases (`.dmg`), Homebrew Cask tap (`Casks/`)            |
| Website        | Next.js 16, React 19, TypeScript, WebGL shader, Playwright        |
| Testing & CI   | XCTest (`swift test`), Playwright E2E, GitHub Actions, Vercel     |

## Getting Started

### Prerequisites

- macOS 14 Sonoma or later (Apple Silicon or Intel)
- Xcode 16 or later (for building the app from source)
- Node.js and npm (for running the website)

### Install with Homebrew

```bash
brew tap rithybondeth/bondex-notch https://github.com/RithyBondeth/Bondex-Notch
brew install --cask rithybondeth/bondex-notch/bondex-notch
```

To upgrade an existing Homebrew install to the latest release:

```bash
brew upgrade --cask bondex-notch
```

### Manual Download

Download **`Bondex.Notch.dmg`** directly from the [latest GitHub Release](https://github.com/RithyBondeth/Bondex-Notch/releases/latest/download/Bondex.Notch.dmg) (or via [bondex-notch.bondeth.site/download](https://bondex-notch.bondeth.site/download/)), open it, and drag **Bondex Notch** into **Applications**.

### Build the App from Source

```bash
git clone https://github.com/RithyBondeth/Bondex-Notch.git
cd Bondex-Notch/bondex-notch-app
./scripts/build-app.sh release --universal
open "build/Bondex Notch.app"
```

| Command                                           | Description                                                  |
| ------------------------------------------------- | ------------------------------------------------------------ |
| `./scripts/build-app.sh debug`                    | Faster build for the current Mac architecture only           |
| `./scripts/build-dmg.sh`                          | Package a universal `.dmg` installer                         |
| `swift test`                                      | Run the Swift 6 unit test suite                              |
| `./scripts/release.sh <version> --notes notes.md` | Test, sign, tag, generate Homebrew Cask, and publish release |

### Run the Website

```bash
cd bondex-notch-web
cp .env.example .env.local
npm install
npm run dev
```

Open [http://localhost:4173](http://localhost:4173).

## Good to Know

- **Media is read from the playing app itself,** because macOS has no public system-wide Now Playing API. For browsers, Bondex automatically detects playing tabs with zero setup (via CoreAudio output detection + JS-free tab titles), and includes an optional one-time **Companion Browser Extension** (Native Messaging) in Settings › Widgets › Media for permanent artwork, scrubbing, and playback controls across Dia, Chrome, Arc, Brave, Edge, and Firefox without launch flags.
- **The Activity widget** is a feed of events Bondex observes itself. No Mac app can read other applications' notifications.
- **First install** of a build signed with the local release certificate (not yet Apple-notarized) needs **Open Anyway** once in **System Settings → Privacy & Security** (or `xattr -dr com.apple.quarantine "/Applications/Bondex Notch.app"`).

See the [app README](bondex-notch-app/README.md) for architecture details, release signing, and update internals, or the [web README](bondex-notch-web/README.md) for the interactive landing page and WebGL wallpaper.

## Project Structure

```text
Bondex-Notch/
├── .github/workflows/       # App CI (macOS Swift 6) and Web CI (Next.js + Playwright)
├── Casks/                   # Homebrew Cask formula (bondex-notch.rb)
├── bondex-notch-app/
│   ├── Sources/BondexNotch/
│   │   ├── App/             # Entry point, delegate, composition root, CLI hooks, menu bar
│   │   ├── Window/          # NSPanel, geometry, gesture interpreter, panel state machine
│   │   ├── Model/           # Preferences, events, wellness buddy, agent usage, state
│   │   ├── Services/        # Now playing, audio routing, Bluetooth, camera mirror, metrics, agents
│   │   ├── Views/           # NotchShape, Liquid Glass & Floating Island, 12 widgets, settings, palette
│   │   └── Support/         # Theme, motion, haptics, logo store, logging, preview renderer
│   ├── Resources/           # Info.plist, entitlements, Sparkle keys, AgentLogos, BrowserExtension, icon
│   └── scripts/             # Build, DMG, Cask generator, signing setup, and release scripts
├── bondex-notch-web/        # Interactive Next.js 16 website, live notch simulator & download page
└── docs/                    # Product preview artwork kit (docs/product-images/) & project proposal
```

## Author

**Rithy Bondeth** — Full Stack Developer & AI Engineer

[![Portfolio](https://img.shields.io/badge/Portfolio-0A0A0A?style=for-the-badge&logo=vercel&logoColor=white)](https://bondeth.dev)
[![GitHub](https://img.shields.io/badge/GitHub-181717?style=for-the-badge&logo=github&logoColor=white)](https://github.com/RithyBondeth)
[![LinkedIn](https://img.shields.io/badge/LinkedIn-0A66C2?style=for-the-badge&logo=linkedin&logoColor=white)](https://www.linkedin.com/in/rithy-bondeth-484073282/)

## License

Distributed under the MIT License. See [`LICENSE`](LICENSE) for details.
