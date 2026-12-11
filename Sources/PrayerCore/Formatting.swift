import Foundation

public enum PrayerFormat {
    /// "14:52" in 24h format.
    public static func time(_ date: Date, timeZone: TimeZone = .current) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_GB")
        f.timeZone = timeZone
        f.dateFormat = "HH:mm"
        return f.string(from: date)
    }

    /// Remaining time, rounded up to the minute: "1h20", "1h05", "45 min", "1 min".
    public static func countdown(from now: Date, to target: Date) -> String {
        let seconds = max(0, target.timeIntervalSince(now))
        let totalMinutes = Int((seconds / 60).rounded(.up))
        let hours = totalMinutes / 60
        let minutes = totalMinutes % 60
        if hours == 0 { return "\(minutes) min" }
        return String(format: "%dh%02d", hours, minutes)
    }

    /// Short countdown for the menu bar, rounded up to the minute: "1h20", "2h00", "45m", "1m".
    public static func compactCountdown(from now: Date, to target: Date) -> String {
        let seconds = max(0, target.timeIntervalSince(now))
        let totalMinutes = Int((seconds / 60).rounded(.up))
        let hours = totalMinutes / 60
        let minutes = totalMinutes % 60
        if hours == 0 { return "\(minutes)m" }
        return String(format: "%dh%02d", hours, minutes)
    }

    /// Menu bar text next to the Kaaba icon: "now" during a prayer's first
    /// minutes, otherwise the time left before the next prayer.
    public static func menuBarText(_ status: MenuBarStatus, now: Date) -> String {
        switch status {
        case .prayerTime: return "now"
        case .countdown(let next): return compactCountdown(from: now, to: next.time)
        case .unavailable: return ""
        }
    }

    /// Menu bar text for the chosen style. Compact: "1h20" / "now" (shown next to the Kaaba).
    /// Detailed: "Asr 14:52 · −1h20" / "Asr 14:52 · now", "🕋" when nothing can be computed.
    public static func menuBarText(_ status: MenuBarStatus, style: MenuBarStyle, now: Date,
                                   timeZone: TimeZone = .current) -> String {
        switch style {
        case .compact:
            return menuBarText(status, now: now)
        case .detailed:
            switch status {
            case .prayerTime(let current):
                return "\(current.name.label) \(time(current.time, timeZone: timeZone)) · now"
            case .countdown(let next):
                return menuBarTitle(next: next, now: now, timeZone: timeZone)
            case .unavailable:
                return "🕋"
            }
        }
    }

    /// Menu bar title, e.g. "Asr 14:52 · −1h20".
    public static func menuBarTitle(next: PrayerEntry, now: Date, timeZone: TimeZone = .current) -> String {
        "\(next.name.label) \(time(next.time, timeZone: timeZone)) · −\(countdown(from: now, to: next.time))"
    }

    /// Hijri date, e.g. "12 Jumada II 1448 AH" (Umm al-Qura calendar).
    public static func hijri(_ date: Date, timeZone: TimeZone = .current) -> String {
        var cal = Calendar(identifier: .islamicUmmAlQura)
        cal.timeZone = timeZone
        let f = DateFormatter()
        f.calendar = cal
        f.locale = Locale(identifier: "en")
        f.timeZone = timeZone
        f.dateFormat = "d MMMM y G"
        return f.string(from: date)
    }

    /// Gregorian date, e.g. "Thursday 3 December".
    public static func gregorian(_ date: Date, timeZone: TimeZone = .current) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_GB")
        f.timeZone = timeZone
        f.dateFormat = "EEEE d MMMM"
        return f.string(from: date)
    }
}
