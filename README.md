# Prayer Times

Native macOS menu bar app showing daily prayer times, computed offline.

- Menu bar: next prayer and countdown, e.g. `Asr 14:52 · −1h20`
- Dropdown: Gregorian and Hijri date, Fajr, Shuruq, Dhuhr, Asr, Maghrib, Isha (next highlighted)
- Notifications at prayer time and an optional reminder before (default 10 min)
- Location detected automatically (last known place remembered; Paris fallback), or set manually
- Recalculates at midnight, on wake, on time zone change and when you move
- Launch at login toggle

Calculation uses [adhan-swift](https://github.com/batoulapps/adhan-swift) with custom
angles. Defaults target the Grande Mosquée de Paris (Fajr 18°, Isha 18°, standard Asr);
angles, high-latitude rule and per-prayer minute offsets are adjustable in Settings.

## Requirements

macOS 13+ and Command Line Tools (Xcode not needed). The Makefile calls `swiftc` directly, which sidesteps the SwiftPM bug in Command Line Tools 15.0.

## Commands

```sh
make check     # run calculation checks
make app       # build build/PrayerTimes.app (ad-hoc signed)
make install   # build and copy to /Applications
make run       # install and launch
```

## Layout

- `Sources/PrayerCore`: platform-independent calculation and formatting (reusable for iOS)
- `Sources/PrayerTimesApp`: macOS menu bar app (SwiftUI `MenuBarExtra`)
- `Sources/PrayerCoreChecks`: check runner (XCTest isn't available without Xcode)
- `Resources`: `Info.plist` and app icon

## TODO

- [ ] Compare times with the official Grande Mosquée de Paris timetable and adjust the angles, high-latitude rule or per-prayer offsets (defaults are 18° / 18°, unconfirmed)
- [ ] Check midsummer Fajr/Isha (June) against the mosque's timetable: the high-latitude rule decides those times
- [ ] Check the Hijri date against the mosque's calendar (Umm al-Qura can differ by a day)
- [ ] Free disk space, update Command Line Tools (≥ 15.3), then build with SwiftPM (`swift build`) again and drop the `swiftc` workaround in the Makefile
- [ ] Real code signing (Apple developer ID) so macOS stops asking again for location/notification permission after each rebuild
- [ ] iPhone app reusing `PrayerCore`
- [ ] Web version
