# Cross-platform plan

Notes on making Prayer Times downloadable by non-technical users on macOS, Windows and Linux.
Nothing here is built yet; the matching items are in the README TODO.

## Recommended path

1. **macOS**: keep the native SwiftUI app. Sign it with a Developer ID, notarize it, and offer a `.dmg`
   on a simple landing page.
2. **Web version**: build it with `adhan-js`. It covers Windows, Linux and phones right away, with no install.
3. **Windows/Linux tray app**: if users want a tray icon and reliable notifications, wrap the web version
   with Tauri. Most of the web code is reused.

## macOS distribution

- Today the app is ad-hoc signed. A downloaded copy is blocked by Gatekeeper ("can't be opened" /
  "app is damaged"); users would have to go through System Settings → Privacy & Security → Open Anyway.
- Fix: Apple Developer Program (about $99/yr), Developer ID signing and notarization. The app then opens normally.
- Optional auto-update with Sparkle.

## Why Windows and Linux need a new UI

The app uses SwiftUI `MenuBarExtra`, which exists only on macOS. Swift runs on Windows and Linux, so
`PrayerCore` could in theory be reused, but there is practically no Swift tooling there for tray apps.

## adhan-js

- JavaScript port of the same Adhan library the Mac app uses (adhan-swift), by Batoul Apps:
  GitHub `batoulapps/adhan-js`, npm package `adhan`. Other ports exist (Kotlin/Java, Dart, Python…).
- Same calculation methods, angles, Asr method, high-latitude rules and per-prayer adjustments, so the
  Grande Mosquée de Paris settings (Fajr 18°, Isha 18°) carry over and give the same times as the Mac app.
- Runs in the browser, Node, Tauri or Electron. Fully offline, no server or API. Small, no dependencies.
- Only the prayer math is reused. Formatting, settings and `CalendarPlan` from `PrayerCore` must be
  rewritten in TypeScript (small, since adhan does the hard part).

## Web version limits

- Works everywhere, no install or signing.
- Browser notifications only fire reliably while the tab or installed PWA is open. No tray or menu bar icon.

## Tauri

### Why Tauri

- Rust is just what Tauri is built on. The app itself would be TypeScript + HTML/CSS (prayer math with
  `adhan-js`, settings, UI, Google Calendar calls). Rust is limited to a small `main.rs` (tens of lines)
  that sets up the tray menu and loads plugins (tray, notifications, launch at login).
- Electron bundles Chromium + Node: about 100 MB download and 100–200 MB RAM even for a tiny app.
  Tauri uses the system web engine (WebKit on macOS, WebView2 on Windows, WebKitGTK on Linux):
  about 3–10 MB installer and roughly 30–50 MB RAM. That matters for a tray app running all day.

### It is a real desktop app

- Users download an installer and double-click it. The app lives in the tray / menu bar, can launch at login,
  shows native notifications and works offline (internet only needed for Google Calendar sync).
- No browser involved: the web engine only draws the UI inside the app window.

### Supported systems

- Windows 10 and 11 (WebView2 ships with Windows 11; the installer can add it on Windows 10).
- macOS 10.15 or newer.
- Linux: current distros (Ubuntu, Fedora, Debian, Mint…) via WebKitGTK; Flatpak bundles it.
- Not supported: Windows 7/8, and Chromebooks (except through ChromeOS's Linux mode).
- Tauri 2 can also build iOS and Android apps from the same code, but mobile support is newer and background
  notifications are harder. For iPhone, a native app reusing `PrayerCore` is probably still the better route.

### Downsides

- Needs the Rust toolchain to build (a few GB with build cache; disk space is tight on this Mac).
- Each OS has a different web engine, so small CSS differences, mostly on Linux.
- Must be built on each OS (or in CI) to produce the `.exe`, `.dmg` and AppImage.

### Alternatives

- Electron: JavaScript only, most mature, but heavy.
- Wails: same idea as Tauri, in Go.
- Neutralino: very light, smaller ecosystem.

## Before a public release

- **Windows**: an unsigned installer triggers a SmartScreen warning. Code-signing certificate about
  $100–400/yr, or Azure Trusted Signing about $10/month.
- **Linux**: ship as AppImage or Flatpak; no signing problem. GNOME hides tray icons unless the user
  installs an extension.
- **Google Calendar**: the calendar scope is "sensitive". Until Google verifies the OAuth app, other users see
  an "unverified app" warning and are capped at 100. Option: keep calendar sync opt-in / advanced.
- **Hosting**: the repo is private, so its release files can't be downloaded publicly. Make the repo public or
  host the files elsewhere (GitHub Pages site + public releases repo, Cloudflare R2…).
