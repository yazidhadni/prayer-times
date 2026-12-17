# Prayer Times

Personal native macOS menu bar app (SwiftUI `MenuBarExtra`) showing prayer times computed offline
with adhan-swift, plus optional Google Calendar blocks around prayers. See README.md for features,
Google OAuth setup and the TODO list. iPhone and web versions are planned later.

## Build and verify

- Toolchain is Command Line Tools 15.0 only (no Xcode, little free disk). **Do not use `swift build` /
  `swift run`**: SwiftPM fails with `xcrun: unable to lookup item 'PlatformPath'`. The Makefile compiles
  with `swiftc` directly; `Package.swift` is kept only for a future toolchain/Xcode.
- `make check`: runs `Sources/PrayerCoreChecks` (plain executable; XCTest is not available).
  Add a check there for every PrayerCore change. Must print `N passed, 0 failed`.
- `make app`: builds `build/PrayerTimes.app`, ad-hoc signed, with a timestamp `CFBundleVersion`. `make run` installs
  to /Applications and launches. Install also re-registers the app with LaunchServices (unregisters the `build/`
  copy) and restarts Notification Center, which otherwise keeps showing a stale cached icon.
- `make dmg`: builds `build/PrayerTimes.dmg` for sharing: universal (arm64 + x86_64 via `lipo`), never includes
  `GoogleOAuth.plist`, drag-to-Applications layout. Released as a GitHub Release asset that must stay named
  `PrayerTimes.dmg` (the README and future landing page link to `releases/latest/download/PrayerTimes.dmg`).
  Release steps are in the README. Recipients shouldn't build from source: CLT 16 breaks on a duplicate
  `SwiftBridging` module map.
- `make icon`: regenerates `Resources/AppIcon.icns` from `scripts/AppIcon.swift` (vector drawing). The .icns is committed.
- adhan-swift 1.5.0 is cloned into `.deps/` by the Makefile. Its `CalculationParameters` angle initializers
  are internal: start from `CalculationMethod.other.params` and set the public fields.
- A new source file is picked up automatically (Makefile wildcards per target directory).
- Ad-hoc signing changes on each rebuild, so macOS may ask again for location, notification and Keychain access.
- UI can't be checked automatically here. Never request accessibility (System Events) access to inspect
  the menu bar; ask the user to look. Their menu bar is crowded, so the item may hide behind the notch.

## Layout

- `Sources/PrayerCore`: platform-independent logic (calculation, formatting, settings, `CalendarPlan`).
  No AppKit/SwiftUI/CoreLocation here; it must stay reusable for the iOS app.
- `Sources/PrayerTimesApp`: macOS app. `AppState` (@MainActor) owns settings and services and recomputes
  each minute, at midnight, on wake, time zone/clock change, location move and settings change.
  Services: `LocationService`, `NotificationService`, `CalendarSyncService` + `GoogleAuth` + `GoogleCalendarClient`.
- `Resources`: `Info.plist` (LSUIElement, location usage strings), icon, `GoogleOAuth.example.plist`.

## Rules

- Settings are JSON in UserDefaults. Every settings struct decodes with `decodeIfPresent` + defaults, so
  adding a field never wipes saved settings. Keep that pattern for new fields.
- Defaults target the Grande Mosquée de Paris: Fajr 18°, Isha 18°, standard Asr, unconfirmed against the
  official timetable. Don't change defaults without a source; users adjust via angles/offsets.
- Shuruq is displayed but is not a prayer: no notification, never the "next prayer" or "now", no calendar block.
- Menu bar label has two styles (`MenuBarStyle`, Settings → General). Default `compact`: Kaaba template icon
  (`KaabaIcon`, drawn in code) + `1h20` / `45m`. `detailed`: text only, `Asr 14:52 · −1h20`. Both show `now`
  for 20 min after a prayer starts. Keep compact minimal: no prayer name or clock time there.
- Calendar sync only ever touches its own events, found via the private extended property `prayertimes=1`
  plus a stable `key` (e.g. `jumuah-2026-12-11`). Events are `visibility: private`. Keep it that way.
- Secrets: `Resources/GoogleOAuth.plist` is gitignored, never commit it. Refresh token lives in the
  Keychain only; access tokens only in memory.
- `UNUserNotificationCenter` crashes outside an .app bundle; `NotificationService` guards on bundle id.

## Git

- Personal project: repo `yazidhadni/prayer-times` (public). The repo-local git identity and credential
  helper push as the personal `yazidhadni` account. Never use a work account/identity here and don't
  change the global gh active account.
- Commit or push only when asked.
- Work on a branch for changes the user may want to revert.
- Always rebase, never create merge commits: rebase the branch onto `main`, then fast-forward
  (`git merge --ff-only`). Repo config enforces it (`pull.rebase=true`, `merge.ff=only`).
