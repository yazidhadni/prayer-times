import Foundation
import PrayerCore

// Lightweight test runner (XCTest isn't shipped with Command Line Tools).
var failures = 0
var passes = 0

func check(_ condition: @autoclosure () -> Bool, _ message: String, line: Int = #line) {
    if condition() {
        passes += 1
    } else {
        failures += 1
        print("✗ line \(line): \(message)")
    }
}

let paris = TimeZone(identifier: "Europe/Paris")!
var cal = Calendar(identifier: .gregorian)
cal.timeZone = paris

func date(_ y: Int, _ m: Int, _ d: Int, _ h: Int = 12, _ min: Int = 0) -> Date {
    cal.date(from: DateComponents(year: y, month: m, day: d, hour: h, minute: min))!
}

func hm(_ d: Date) -> String { PrayerFormat.time(d, timeZone: paris) }

let calc = PrayerCalculator(settings: .default, timeZone: paris)

// 1. Chronological order and same-day results across the year, including
//    midsummer where 18° twilight never happens in Paris.
for (m, d) in [(1, 15), (3, 20), (6, 21), (9, 22), (12, 3)] {
    guard let s = calc.schedule(for: date(2026, m, d), at: .paris) else {
        check(false, "no schedule for 2026-\(m)-\(d)")
        continue
    }
    let times = s.entries.map(\.time)
    check(times == times.sorted(), "times out of order on 2026-\(m)-\(d): \(times.map(hm))")
    check(s.entries.map(\.name) == PrayerName.allCases, "unexpected entry order")
    let line = s.entries.map { "\($0.name.label) \(hm($0.time))" }.joined(separator: "  ")
    print(String(format: "2026-%02d-%02d  ", m, d) + line)
}

// 2. Next prayer logic.
let dec3 = calc.schedule(for: date(2026, 12, 3), at: .paris)!
let afterIsha = dec3.time(of: .isha)!.addingTimeInterval(60)
let nextAfterIsha = calc.nextPrayer(after: afterIsha, at: .paris)
check(nextAfterIsha?.name == .fajr, "after Isha, next should be Fajr")
check(cal.component(.day, from: nextAfterIsha!.time) == 4, "after Isha, Fajr should be tomorrow")

let beforeDhuhr = dec3.time(of: .sunrise)!.addingTimeInterval(60)
check(calc.nextPrayer(after: beforeDhuhr, at: .paris)?.name == .dhuhr, "Shuruq must be skipped as next prayer")

let atAsr = dec3.time(of: .asr)!
check(calc.nextPrayer(after: atAsr, at: .paris)?.name == .maghrib, "at exact Asr time, next is Maghrib")

// 3. Upcoming prayers for notifications.
let upcoming = calc.upcomingPrayers(from: date(2026, 12, 3, 0, 1), days: 2, at: .paris)
check(upcoming.count == 10, "expected 10 prayers over 2 days, got \(upcoming.count)")
check(!upcoming.contains { $0.name == .sunrise }, "Shuruq must not be notified")

// 4. Offsets and settings.
var shifted = PrayerSettings.default
shifted.offsets[.isha] = 5
let shiftedIsha = PrayerCalculator(settings: shifted, timeZone: paris)
    .schedule(for: date(2026, 12, 3), at: .paris)!.time(of: .isha)!
check(Int(shiftedIsha.timeIntervalSince(dec3.time(of: .isha)!)) == 300, "Isha +5 min offset")

var hanafi = PrayerSettings.default
hanafi.asrMethod = .hanafi
let hanafiAsr = PrayerCalculator(settings: hanafi, timeZone: paris)
    .schedule(for: date(2026, 12, 3), at: .paris)!.time(of: .asr)!
check(hanafiAsr > dec3.time(of: .asr)!, "Hanafi Asr later than standard")

var lower = PrayerSettings.default
lower.fajrAngle = 12
let laterFajr = PrayerCalculator(settings: lower, timeZone: paris)
    .schedule(for: date(2026, 12, 3), at: .paris)!.time(of: .fajr)!
check(laterFajr > dec3.time(of: .fajr)!, "12° Fajr later than 18° Fajr")

// 5. Settings persistence is tolerant to missing keys.
let partial = #"{"fajrAngle": 15}"#.data(using: .utf8)!
let decoded = try! JSONDecoder().decode(PrayerSettings.self, from: partial)
check(decoded.fajrAngle == 15 && decoded.ishaAngle == 18 && decoded.reminderMinutes == 10, "partial decode")
let roundTrip = try! JSONDecoder().decode(PrayerSettings.self, from: JSONEncoder().encode(shifted))
check(roundTrip == shifted, "settings round trip")

// 6. Calendar plan.
// 2026-12-07 is a Monday; Fridays in the window: Dec 11, 18, 25, ...
let monday = date(2026, 12, 7, 0, 0)
check(calc.calendarPlan(from: monday, at: .paris).blocks.isEmpty, "calendar off by default")
let oldJSON = try! JSONDecoder().decode(PrayerSettings.self, from: partial)
check(oldJSON.calendar == .default, "settings without calendar key decode to defaults")

var jumuahOn = PrayerSettings.default
jumuahOn.calendar.jumuah.enabled = true
let jPlan = PrayerCalculator(settings: jumuahOn, timeZone: paris).calendarPlan(from: monday, at: .paris)
check(jPlan.blocks.count == 8, "8 Friday blocks over 8 weeks, got \(jPlan.blocks.count)")
check(jPlan.blocks.allSatisfy { cal.component(.weekday, from: $0.start) == 6 }, "Jumu'ah blocks only on Fridays")
check(jPlan.blocks.allSatisfy { $0.busy && $0.title == "Busy" && $0.key.hasPrefix("jumuah-") }, "Jumu'ah block defaults")
let dec11Dhuhr = calc.schedule(for: date(2026, 12, 11), at: .paris)!.time(of: .dhuhr)!
let firstJ = jPlan.blocks[0]
check(firstJ.key == "jumuah-2026-12-11", "first key, got \(firstJ.key)")
check(firstJ.start == dec11Dhuhr.addingTimeInterval(-30 * 60) && firstJ.end == dec11Dhuhr.addingTimeInterval(60 * 60),
      "Jumu'ah = Dhuhr−30 → Dhuhr+60, got \(hm(firstJ.start))–\(hm(firstJ.end))")
print("Jumu'ah 2026-12-11: \(hm(firstJ.start))–\(hm(firstJ.end)) (Dhuhr \(hm(dec11Dhuhr)))")

jumuahOn.calendar.jumuah.minutesBefore = 15
jumuahOn.calendar.jumuah.minutesAfter = 45
let custom = PrayerCalculator(settings: jumuahOn, timeZone: paris).calendarPlan(from: monday, at: .paris).blocks[0]
check(custom.start == dec11Dhuhr.addingTimeInterval(-15 * 60) && custom.end == dec11Dhuhr.addingTimeInterval(45 * 60),
      "custom Jumu'ah window")

// Daily rules: Dhuhr + Asr, busy; Friday Dhuhr replaced by Jumu'ah.
var daily = jumuahOn
var dhuhrRule = PrayerBlockRule.dailyDefault(for: .dhuhr)
dhuhrRule.enabled = true
dhuhrRule.busy = true
daily.calendar.prayers[.dhuhr] = dhuhrRule
var asrRule = PrayerBlockRule.dailyDefault(for: .asr)
asrRule.enabled = true
daily.calendar.prayers[.asr] = asrRule
let dPlan = PrayerCalculator(settings: daily, timeZone: paris).calendarPlan(from: monday, at: .paris)
let dhuhrKeys = dPlan.blocks.filter { $0.key.hasPrefix("dhuhr-") }
let asrKeys = dPlan.blocks.filter { $0.key.hasPrefix("asr-") }
check(asrKeys.count == 14, "Asr on 14 days, got \(asrKeys.count)")
check(dhuhrKeys.count == 12, "Dhuhr on 14 days minus 2 Fridays, got \(dhuhrKeys.count)")
check(!dPlan.blocks.contains { $0.key.hasPrefix("dhuhr-2026-12-11") }, "Friday Dhuhr replaced by Jumu'ah")
check(dhuhrKeys.allSatisfy(\.busy) && asrKeys.allSatisfy { !$0.busy }, "busy flag per rule")
check(asrKeys.allSatisfy { $0.title == "Asr" && $0.end.timeIntervalSince($0.start) == 15 * 60 }, "Asr default 0/15 block")
check(!dPlan.blocks.contains { $0.key.hasPrefix("sunrise") || $0.key.hasPrefix("fajr") }, "only enabled prayers")

// Friday Dhuhr follows the daily rule when Jumu'ah is off.
daily.calendar.jumuah.enabled = false
let noJ = PrayerCalculator(settings: daily, timeZone: paris).calendarPlan(from: monday, at: .paris)
check(noJ.blocks.contains { $0.key == "dhuhr-2026-12-11" }, "Friday Dhuhr uses daily rule without Jumu'ah")

// Finished blocks are left out.
let afterDhuhr = date(2026, 12, 11, 16, 0)
let laterPlan = PrayerCalculator(settings: jumuahOn, timeZone: paris).calendarPlan(from: afterDhuhr, at: .paris)
check(laterPlan.blocks.first?.key == "jumuah-2026-12-18", "past Jumu'ah dropped")
check(try! JSONDecoder().decode(PrayerSettings.self, from: JSONEncoder().encode(daily)) == daily, "calendar round trip")

// 7. Formatting.
let base = date(2026, 12, 3, 13, 32)
check(PrayerFormat.countdown(from: base, to: base.addingTimeInterval(80 * 60)) == "1h20", "1h20")
check(PrayerFormat.countdown(from: base, to: base.addingTimeInterval(65 * 60)) == "1h05", "1h05")
check(PrayerFormat.countdown(from: base, to: base.addingTimeInterval(45 * 60)) == "45 min", "45 min")
check(PrayerFormat.countdown(from: base, to: base.addingTimeInterval(30)) == "1 min", "rounds up")
let title = PrayerFormat.menuBarTitle(next: PrayerEntry(name: .asr, time: date(2026, 12, 3, 14, 52)),
                                      now: base, timeZone: paris)
check(title == "Asr 14:52 · −1h20", "menu bar title, got \(title)")
print("Hijri 2026-12-03: \(PrayerFormat.hijri(date(2026, 12, 3), timeZone: paris))")

// 8. Menu bar: compact countdown and "now" window.
check(PrayerFormat.compactCountdown(from: base, to: base.addingTimeInterval(80 * 60)) == "1h20", "compact 1h20")
check(PrayerFormat.compactCountdown(from: base, to: base.addingTimeInterval(120 * 60)) == "2h00", "compact 2h00")
check(PrayerFormat.compactCountdown(from: base, to: base.addingTimeInterval(45 * 60)) == "45m", "compact 45m")
check(PrayerFormat.compactCountdown(from: base, to: base.addingTimeInterval(30)) == "1m", "compact rounds up")

let asr3 = dec3.time(of: .asr)!
let maghrib3 = dec3.time(of: .maghrib)!
let isha3 = dec3.time(of: .isha)!
let fajr3 = dec3.time(of: .fajr)!
let sunrise3 = dec3.time(of: .sunrise)!

check(calc.menuBarStatus(at: asr3, at: .paris) == .prayerTime(PrayerEntry(name: .asr, time: asr3)), "now at exact Asr")
check(calc.menuBarStatus(at: asr3.addingTimeInterval(19 * 60), at: .paris)
      == .prayerTime(PrayerEntry(name: .asr, time: asr3)), "still now 19 min after Asr")
check(calc.menuBarStatus(at: asr3.addingTimeInterval(20 * 60), at: .paris)
      == .countdown(PrayerEntry(name: .maghrib, time: maghrib3)), "countdown 20 min after Asr")
check(calc.menuBarStatus(at: asr3.addingTimeInterval(-60), at: .paris)
      == .countdown(PrayerEntry(name: .asr, time: asr3)), "countdown just before Asr")
check(calc.menuBarStatus(at: sunrise3.addingTimeInterval(60), at: .paris)
      == .countdown(PrayerEntry(name: .dhuhr, time: dec3.time(of: .dhuhr)!)), "Shuruq never shows now")
check(calc.menuBarStatus(at: fajr3.addingTimeInterval(5 * 60), at: .paris)
      == .prayerTime(PrayerEntry(name: .fajr, time: fajr3)), "now after Fajr")

// Isha late enough that its window crosses midnight (midsummer).
let jun21 = calc.schedule(for: date(2026, 6, 21), at: .paris)!
let ishaJun = jun21.time(of: .isha)!
let afterMidnight = date(2026, 6, 22, 0, 0)
if afterMidnight.timeIntervalSince(ishaJun) < PrayerCalculator.prayerTimeWindow {
    check(calc.menuBarStatus(at: afterMidnight, at: .paris) == .prayerTime(PrayerEntry(name: .isha, time: ishaJun)),
          "Isha now window crosses midnight")
}
check(calc.menuBarStatus(at: isha3.addingTimeInterval(3 * 3600), at: .paris).isCountdown(to: .fajr),
      "late night counts down to tomorrow's Fajr")

check(PrayerFormat.menuBarText(.prayerTime(PrayerEntry(name: .asr, time: asr3)), now: asr3) == "now", "text now")
check(PrayerFormat.menuBarText(.countdown(PrayerEntry(name: .asr, time: asr3)), now: asr3.addingTimeInterval(-45 * 60))
      == "45m", "text countdown")

// 9. Menu bar style setting.
let asrEntry = PrayerEntry(name: .asr, time: date(2026, 12, 3, 14, 52))
let asrCountdown = MenuBarStatus.countdown(asrEntry)
let asrNow = MenuBarStatus.prayerTime(asrEntry)
check(PrayerFormat.menuBarText(asrCountdown, style: .compact, now: base, timeZone: paris) == "1h20", "compact style")
check(PrayerFormat.menuBarText(asrCountdown, style: .detailed, now: base, timeZone: paris) == "Asr 14:52 · −1h20",
      "detailed style countdown")
check(PrayerFormat.menuBarText(asrNow, style: .detailed, now: asrEntry.time, timeZone: paris) == "Asr 14:52 · now",
      "detailed style now")
check(PrayerFormat.menuBarText(.unavailable, style: .detailed, now: base) == "🕋", "detailed fallback")
check(PrayerSettings.default.menuBarStyle == .compact, "compact is the default")
check(decoded.menuBarStyle == .compact, "old saved settings keep compact")
var detailedSettings = PrayerSettings.default
detailedSettings.menuBarStyle = .detailed
check(try! JSONDecoder().decode(PrayerSettings.self, from: JSONEncoder().encode(detailedSettings)) == detailedSettings,
      "menu bar style round trip")

print("\(passes) passed, \(failures) failed")

extension MenuBarStatus {
    func isCountdown(to name: PrayerName) -> Bool {
        if case .countdown(let e) = self { return e.name == name }
        return false
    }
}
exit(failures == 0 ? 0 : 1)
