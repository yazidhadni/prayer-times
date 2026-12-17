# Prayer Times

Native macOS menu bar app showing daily prayer times, computed offline.

- Menu bar: next prayer and countdown, e.g. `Asr 14:52 · −1h20`
- Dropdown: Gregorian and Hijri date, Fajr, Shuruq, Dhuhr, Asr, Maghrib, Isha (next highlighted)
- Notifications at prayer time and an optional reminder before (default 10 min)
- Location detected automatically (last known place remembered; Paris fallback), or set manually
- Recalculates at midnight, on wake, on time zone change and when you move
- Launch at login toggle
- Google Calendar sync (optional): a busy block around Friday prayer (Jumu'ah) so colleagues
  can't book meetings over it, and optionally other prayers, each busy or free with its own
  minutes before/after. Events are private: others only see "busy".

Calculation uses [adhan-swift](https://github.com/batoulapps/adhan-swift) with custom
angles. Defaults target the Grande Mosquée de Paris (Fajr 18°, Isha 18°, standard Asr);
angles, high-latitude rule and per-prayer minute offsets are adjustable in Settings.

## Download

**[Download PrayerTimes.dmg](https://github.com/yazidhadni/prayer-times/releases/latest/download/PrayerTimes.dmg)**:
macOS 13 or later, Apple silicon and Intel. No GitHub account or developer tools needed.

1. Open `PrayerTimes.dmg` and drag **PrayerTimes** onto the **Applications** folder.
   Install it there before opening it; launch at login needs it.
2. Open PrayerTimes from Applications. The app isn't notarized by Apple yet, so macOS blocks it the first
   time ("Apple could not verify…"). Click **Done**.
3. Open **System Settings → Privacy & Security**, scroll down to "PrayerTimes was blocked…", click
   **Open Anyway** and enter your Mac password. This is only needed once.
   (On macOS 13 and 14, right-click the app → **Open** also works.)
4. Allow **Location** (used only to compute prayer times, never leaves your Mac) and **Notifications**.

The app has no window and no Dock icon: it lives in the menu bar (Kaaba icon and countdown). On a MacBook
with a full menu bar it can hide behind the notch. Google Calendar sync isn't included in the download.

If step 3 doesn't show "Open Anyway", this Terminal command removes the download flag instead:
`xattr -dr com.apple.quarantine /Applications/PrayerTimes.app`

## Build from source

macOS 13+ and Command Line Tools (Xcode not needed). The Makefile calls `swiftc` directly, which sidesteps the SwiftPM bug in Command Line Tools 15.0.

```sh
make check     # run calculation checks
make app       # build build/PrayerTimes.app (ad-hoc signed)
make install   # build and copy to /Applications
make run       # install and launch
make dmg       # build build/PrayerTimes.dmg to share: universal, no Google OAuth client
```

### Troubleshooting

Command Line Tools 16 can fail on any Swift file, before the app's own code, with:

```
error: redefinition of module 'SwiftBridging'
error: failed to build module 'Foundation'; this SDK is not supported by the compiler
```

It's a bug in Apple's tools: they ship two files that define the same module. The SDK message is a side effect
of the first error. Reinstalling Command Line Tools doesn't fix it; renaming the duplicate does:

```sh
sudo mv /Library/Developer/CommandLineTools/usr/include/swift/module.modulemap \
        /Library/Developer/CommandLineTools/usr/include/swift/module.modulemap.bak
rm -rf build && make run
```

A Command Line Tools update may bring the file back. Or skip building and use the [download](#download).

## Releasing

```sh
make check && make dmg
gh release create vX.Y.Z build/PrayerTimes.dmg --title "Prayer Times X.Y.Z" --notes "…"
```

Bump `CFBundleShortVersionString` in `Resources/Info.plist` first. Keep the asset name `PrayerTimes.dmg`:
the download link above (`releases/latest/download/PrayerTimes.dmg`) always points to the newest release.

## Google Calendar setup

The app talks to the Google Calendar API directly and needs your own OAuth client:

1. [Google Cloud console](https://console.cloud.google.com/): create a project and enable the **Google Calendar API**.
2. **OAuth consent screen**: External, add the scope `.../auth/calendar.events`, add yourself as a test user,
   then **Publish app** (Production). In Testing mode Google expires the refresh token after 7 days and you'd
   have to reconnect every week. The app stays unverified: Google shows a warning at sign-in (fine for
   personal use, up to 100 users).
3. **Credentials → Create OAuth client ID → Desktop app**.
4. `cp Resources/GoogleOAuth.example.plist Resources/GoogleOAuth.plist` and fill in the client ID and secret
   (the file is gitignored), then `make run`.
5. Settings → Calendar → Connect, then enable "Block Friday prayer (Jumu'ah)".

How it behaves:

- Events go to your primary calendar: Jumu'ah blocks 8 weeks ahead, daily prayers 2 weeks ahead.
  Times follow location, angle and offset changes; sync runs on launch, at midnight, on wake and on settings change.
- Each event is marked with a private extended property, so the app only ever touches its own events.
- Deleting a generated event in Google gets it recreated at the next sync: turn the rule off instead.
- Disconnect removes upcoming generated events, then revokes access. The refresh token is stored in the Keychain.
- With the ad-hoc signature, macOS may ask again for Keychain access after a rebuild.

## Layout

- `Sources/PrayerCore`: platform-independent calculation and formatting (reusable for iOS)
- `Sources/PrayerTimesApp`: macOS menu bar app (SwiftUI `MenuBarExtra`)
- `Sources/PrayerCoreChecks`: check runner (XCTest isn't available without Xcode)
- `Resources`: `Info.plist` and app icon

## TODO

Cross-platform distribution (download page, Windows, Linux): see [docs/cross-platform.md](docs/cross-platform.md).

- [ ] Compare times with the official Grande Mosquée de Paris timetable and adjust the angles, high-latitude rule or per-prayer offsets (defaults are 18° / 18°, unconfirmed)
- [ ] Check midsummer Fajr/Isha (June) against the mosque's timetable: the high-latitude rule decides those times
- [ ] Check the Hijri date against the mosque's calendar (Umm al-Qura can differ by a day)
- [ ] Free disk space, update Command Line Tools (≥ 15.3), then build with SwiftPM (`swift build`) again and drop the `swiftc` workaround in the Makefile
- [ ] Real code signing (Apple developer ID) so macOS stops asking again for location/notification permission after each rebuild
- [ ] Public macOS download: Developer ID signing + notarization (Apple Developer Program, $99/yr) so a downloaded `.dmg` opens without Gatekeeper warnings; optional auto-update with Sparkle
- [ ] Landing page to download the app (e.g. GitHub Pages), linking to `https://github.com/yazidhadni/prayer-times/releases/latest/download/PrayerTimes.dmg`
- [ ] Google OAuth app verification (calendar is a sensitive scope): until verified, other users see an "unverified app" warning and are capped at 100. Or keep calendar sync opt-in
- [ ] Outlook / Microsoft 365 calendar (Microsoft Graph), reusing `CalendarPlan` from `PrayerCore`
- [ ] Calendar.app (iCloud, Exchange, any CalDAV account) via EventKit, reusing `CalendarPlan`
- [ ] iPhone app reusing `PrayerCore`
- [ ] Web version (covers Windows, Linux and phones): prayer times with `adhan-js`, the JavaScript port of adhan-swift. Browser notifications only fire reliably while the tab/PWA is open
- [ ] Windows/Linux tray app: wrap the web version with Tauri (tray icon + native notifications). Windows needs a code-signing certificate to avoid SmartScreen warnings; Linux as AppImage/Flatpak (GNOME hides tray icons without an extension)
