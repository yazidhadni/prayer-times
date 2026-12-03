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

// 6. Formatting.
let base = date(2026, 12, 3, 13, 32)
check(PrayerFormat.countdown(from: base, to: base.addingTimeInterval(80 * 60)) == "1h20", "1h20")
check(PrayerFormat.countdown(from: base, to: base.addingTimeInterval(65 * 60)) == "1h05", "1h05")
check(PrayerFormat.countdown(from: base, to: base.addingTimeInterval(45 * 60)) == "45 min", "45 min")
check(PrayerFormat.countdown(from: base, to: base.addingTimeInterval(30)) == "1 min", "rounds up")
let title = PrayerFormat.menuBarTitle(next: PrayerEntry(name: .asr, time: date(2026, 12, 3, 14, 52)),
                                      now: base, timeZone: paris)
check(title == "Asr 14:52 · −1h20", "menu bar title, got \(title)")
print("Hijri 2026-12-03: \(PrayerFormat.hijri(date(2026, 12, 3), timeZone: paris))")

print("\(passes) passed, \(failures) failed")
exit(failures == 0 ? 0 : 1)
