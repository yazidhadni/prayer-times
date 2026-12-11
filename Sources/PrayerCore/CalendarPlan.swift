import Foundation

/// One event the app wants in the user's calendar.
public struct CalendarBlock: Equatable {
    /// Stable identity across syncs, e.g. "jumuah-2026-12-11" or "asr-2026-12-08".
    public let key: String
    public let start: Date
    public let end: Date
    public let busy: Bool
    public let title: String

    public init(key: String, start: Date, end: Date, busy: Bool, title: String) {
        self.key = key
        self.start = start
        self.end = end
        self.busy = busy
        self.title = title
    }
}

/// The blocks wanted between `windowStart` and `windowEnd`. App events in that
/// window that aren't in `blocks` should be removed.
public struct CalendarPlan: Equatable {
    public let windowStart: Date
    public let windowEnd: Date
    public let blocks: [CalendarBlock]

    public init(windowStart: Date, windowEnd: Date, blocks: [CalendarBlock]) {
        self.windowStart = windowStart
        self.windowEnd = windowEnd
        self.blocks = blocks
    }
}

extension PrayerCalculator {
    /// Days ahead covered by the plan. Colleagues book meetings weeks ahead,
    /// so the window is long enough for Friday blocks to be seen in time.
    public static let calendarDays = 56
    /// Daily prayers produce many events; keep them to a shorter horizon.
    public static let dailyCalendarDays = 14

    /// Blocks from `now` on, following `settings.calendar`. Blocks already
    /// finished are left out.
    public func calendarPlan(from now: Date, at location: GeoPoint) -> CalendarPlan {
        let cal = calendar
        let today = cal.startOfDay(for: now)
        let windowEnd = cal.date(byAdding: .day, value: Self.calendarDays, to: today) ?? now
        let rules = settings.calendar
        var blocks: [CalendarBlock] = []

        for offset in 0..<Self.calendarDays {
            guard let day = cal.date(byAdding: .day, value: offset, to: today),
                  let schedule = schedule(for: day, at: location) else { continue }
            let isFriday = cal.component(.weekday, from: day) == 6
            let stamp = Self.dayStamp(day, calendar: cal)

            for entry in schedule.entries where entry.name.isPrayer {
                let rule: PrayerBlockRule
                let key: String
                if isFriday && entry.name == .dhuhr && rules.jumuah.enabled {
                    rule = rules.jumuah
                    key = "jumuah-\(stamp)"
                } else {
                    guard offset < Self.dailyCalendarDays else { continue }
                    rule = rules.rule(for: entry.name)
                    key = "\(entry.name.rawValue)-\(stamp)"
                }
                guard rule.enabled else { continue }

                let start = entry.time.addingTimeInterval(TimeInterval(-rule.minutesBefore * 60))
                let end = entry.time.addingTimeInterval(TimeInterval(rule.minutesAfter * 60))
                guard end > start, end > now else { continue }
                let title = rule.title.trimmingCharacters(in: .whitespaces)
                blocks.append(CalendarBlock(key: key, start: start, end: end, busy: rule.busy,
                                            title: title.isEmpty ? "Busy" : title))
            }
        }
        return CalendarPlan(windowStart: today, windowEnd: windowEnd, blocks: blocks)
    }

    static func dayStamp(_ day: Date, calendar: Calendar) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: day)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }
}
