# Install Prayer Times on a Mac

Needs macOS 13 (Ventura) or later. Works on Apple silicon and Intel Macs.
To check your version: Apple menu  → **About This Mac**.

## 1. Download

Download **[PrayerTimes.dmg](https://github.com/yazidhadni/prayer-times/releases/latest/download/PrayerTimes.dmg)**.
No GitHub account needed.

## 2. Install

1. Open `PrayerTimes.dmg` from your Downloads folder. A window opens with the app and an Applications folder.
2. Drag **PrayerTimes** onto **Applications**.
3. Eject the disk image (the eject button next to "Prayer Times" in the Finder sidebar).

Always open the app from Applications, not from the disk image window: launch at login only works from there.

## 3. First launch: the Apple warning

Open **PrayerTimes** from your Applications folder. macOS stops it and shows:

> **"PrayerTimes" Not Opened**
> Apple could not verify "PrayerTimes" is free of malware that may harm your Mac or compromise your privacy.

Click **Done** (not "Move to Trash"). Then:

1. Open **System Settings** (Apple menu  → System Settings).
2. Click **Privacy & Security** in the sidebar.
3. Scroll down to the **Security** section. You'll see *"PrayerTimes" was blocked to protect your Mac.*
4. Click **Open Anyway**.
5. Enter your Mac password (or use Touch ID).
6. A last window asks if you want to open it: click **Open Anyway** again.

You only do this once. After that, PrayerTimes opens normally.

**On macOS 13 and 14** the message reads *"PrayerTimes" can't be opened because Apple cannot check it for
malicious software.* The same Privacy & Security steps work, or: right-click (Control-click) the app in
Applications → **Open** → **Open**.

## Why does this happen?

Apple shows this warning for every app that hasn't gone through its paid notarization (an Apple Developer
account costs $99/year). It doesn't mean something was found in the app; Apple simply hasn't checked it.

What you're installing:

- The app is open source: all of its code is in this repository.
- Prayer times are computed on your Mac, offline.
- Your location is only used to compute the times. To show your city's name, macOS asks Apple's location
  service, like the Weather app does. Nothing is sent anywhere else.
- No account, no tracking, no ads. The downloaded version doesn't include Google Calendar sync.

## 4. Allow Location and Notifications

On first launch macOS asks for:

- **Location**: needed for accurate prayer times where you are. If you refuse, the app uses the last known
  place (Paris by default) and you can type a city in Settings.
- **Notifications**: an alert at each prayer time, and an optional reminder before.

You can change both later in System Settings → Privacy & Security → Location Services, and
System Settings → Notifications.

## 5. Find the app

There's no window and no Dock icon: Prayer Times lives in the **menu bar**, top right of the screen,
as a Kaaba icon with the time left before the next prayer (e.g. `1h20`). Click it to see the day's times
and open Settings.

![Prayer Times in the menu bar: Kaaba icon and 6h39 until the next prayer](images/menu-bar.png)

On a MacBook with many menu bar icons, it can hide behind the notch. Quit a few other menu bar apps,
or hold ⌘ and drag icons to reorder them.

To start it automatically: Settings → **Launch at login**.

## Troubleshooting

**No "Open Anyway" button.** It only shows for about an hour after you tried to open the app. Open
PrayerTimes from Applications again, click Done, then go back to Privacy & Security.

**"PrayerTimes is damaged and can't be opened".** The app isn't damaged; macOS says this for some
downloaded apps that aren't notarized. Open **Terminal** (Applications → Utilities) and paste:

```sh
xattr -dr com.apple.quarantine /Applications/PrayerTimes.app
```

This removes the "downloaded from the internet" flag from the app only. Then open PrayerTimes again.

**The times look a little off.** Defaults follow the Grande Mosquée de Paris (Fajr 18°, Isha 18°).
Adjust the angles or add minute offsets per prayer in Settings.

## Update

Download the latest `PrayerTimes.dmg` with the same link, quit Prayer Times (menu bar icon → Quit), and
drag the new version onto Applications, choosing **Replace**. You may get the Apple warning once more.

## Uninstall

Quit Prayer Times (menu bar icon → Quit), then drag PrayerTimes from Applications to the Trash.
