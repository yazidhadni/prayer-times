import Foundation

/// Asr calculation school.
public enum AsrMethod: String, Codable, CaseIterable, Identifiable {
    case standard   // Shafi'i, Maliki, Hanbali: shadow length = 1x
    case hanafi     // shadow length = 2x

    public var id: String { rawValue }
    public var label: String {
        switch self {
        case .standard: return "Standard (Shafi'i)"
        case .hanafi: return "Hanafi"
        }
    }
}

/// How Fajr/Isha are computed when the sun never reaches the twilight angle
/// (Paris in summer at 18°).
public enum HighLatitudeMode: String, Codable, CaseIterable, Identifiable {
    case automatic
    case middleOfTheNight
    case seventhOfTheNight
    case twilightAngle

    public var id: String { rawValue }
    public var label: String {
        switch self {
        case .automatic: return "Automatic"
        case .middleOfTheNight: return "Middle of the night"
        case .seventhOfTheNight: return "Seventh of the night"
        case .twilightAngle: return "Twilight angle"
        }
    }
}

/// What the menu bar item looks like.
public enum MenuBarStyle: String, Codable, CaseIterable, Identifiable {
    /// Kaaba icon + "1h20" / "now".
    case compact
    /// Text only: "Asr 14:52 · −1h20" / "Asr 14:52 · now".
    case detailed

    public var id: String { rawValue }
    public var label: String {
        switch self {
        case .compact: return "Kaaba + countdown"
        case .detailed: return "Prayer, time + countdown"
        }
    }

    /// The Kaaba icon is shown only in the compact style.
    public var showsIcon: Bool { self == .compact }
}

/// A fixed location chosen by the user instead of automatic detection.
public struct ManualLocation: Codable, Equatable {
    public var name: String
    public var latitude: Double
    public var longitude: Double

    public init(name: String, latitude: Double, longitude: Double) {
        self.name = name
        self.latitude = latitude
        self.longitude = longitude
    }
}

/// One calendar block around a prayer: from `minutesBefore` to `minutesAfter` the prayer time.
public struct PrayerBlockRule: Codable, Equatable {
    public var enabled: Bool
    /// Busy blocks colleagues' scheduling; free is informational only.
    public var busy: Bool
    public var minutesBefore: Int
    public var minutesAfter: Int
    public var title: String

    public init(enabled: Bool, busy: Bool, minutesBefore: Int, minutesAfter: Int, title: String) {
        self.enabled = enabled
        self.busy = busy
        self.minutesBefore = minutesBefore
        self.minutesAfter = minutesAfter
        self.title = title
    }

    /// Friday prayer: busy by default, neutral title so colleagues don't learn what it is.
    public static let jumuahDefault = PrayerBlockRule(
        enabled: false, busy: true, minutesBefore: 30, minutesAfter: 60, title: "Busy")

    public static func dailyDefault(for prayer: PrayerName) -> PrayerBlockRule {
        PrayerBlockRule(enabled: false, busy: false, minutesBefore: 0, minutesAfter: 15, title: prayer.label)
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = PrayerBlockRule.jumuahDefault
        enabled = try c.decodeIfPresent(Bool.self, forKey: .enabled) ?? d.enabled
        busy = try c.decodeIfPresent(Bool.self, forKey: .busy) ?? d.busy
        minutesBefore = try c.decodeIfPresent(Int.self, forKey: .minutesBefore) ?? d.minutesBefore
        minutesAfter = try c.decodeIfPresent(Int.self, forKey: .minutesAfter) ?? d.minutesAfter
        title = try c.decodeIfPresent(String.self, forKey: .title) ?? d.title
    }
}

/// What the app writes to the user's calendar.
public struct CalendarSettings: Codable, Equatable {
    /// Friday Dhuhr. When enabled it replaces the Dhuhr rule on Fridays.
    public var jumuah: PrayerBlockRule = .jumuahDefault
    /// Daily rules; missing entries mean the default (disabled).
    public var prayers: [PrayerName: PrayerBlockRule] = [:]

    public init() {}

    public static let `default` = CalendarSettings()

    public func rule(for prayer: PrayerName) -> PrayerBlockRule {
        prayers[prayer] ?? .dailyDefault(for: prayer)
    }

    /// True when the app has something to write to the calendar.
    public var isActive: Bool {
        jumuah.enabled || PrayerName.allCases.contains { $0.isPrayer && rule(for: $0).enabled }
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = CalendarSettings.default
        jumuah = try c.decodeIfPresent(PrayerBlockRule.self, forKey: .jumuah) ?? d.jumuah
        prayers = try c.decodeIfPresent([PrayerName: PrayerBlockRule].self, forKey: .prayers) ?? d.prayers
    }
}

/// User-adjustable calculation and notification settings.
public struct PrayerSettings: Codable, Equatable {
    /// Defaults target the Grande Mosquée de Paris (18° / 18°).
    /// To be validated against the mosque's official timetable.
    public var fajrAngle: Double = 18
    public var ishaAngle: Double = 18
    public var asrMethod: AsrMethod = .standard
    public var highLatitude: HighLatitudeMode = .automatic

    /// Per-prayer offsets in minutes, to fine-tune against an official timetable.
    public var offsets: [PrayerName: Int] = [:]

    public var notifyAtPrayerTime: Bool = true
    /// Minutes before each prayer for a reminder. 0 disables it.
    public var reminderMinutes: Int = 10

    public var manualLocation: ManualLocation? = nil

    public var calendar: CalendarSettings = .default

    public var menuBarStyle: MenuBarStyle = .compact

    public init() {}

    public static let `default` = PrayerSettings()

    public func offset(for prayer: PrayerName) -> Int { offsets[prayer] ?? 0 }

    // Decode tolerantly so adding new fields never wipes saved settings.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = PrayerSettings.default
        fajrAngle = try c.decodeIfPresent(Double.self, forKey: .fajrAngle) ?? d.fajrAngle
        ishaAngle = try c.decodeIfPresent(Double.self, forKey: .ishaAngle) ?? d.ishaAngle
        asrMethod = try c.decodeIfPresent(AsrMethod.self, forKey: .asrMethod) ?? d.asrMethod
        highLatitude = try c.decodeIfPresent(HighLatitudeMode.self, forKey: .highLatitude) ?? d.highLatitude
        offsets = try c.decodeIfPresent([PrayerName: Int].self, forKey: .offsets) ?? d.offsets
        notifyAtPrayerTime = try c.decodeIfPresent(Bool.self, forKey: .notifyAtPrayerTime) ?? d.notifyAtPrayerTime
        reminderMinutes = try c.decodeIfPresent(Int.self, forKey: .reminderMinutes) ?? d.reminderMinutes
        manualLocation = try c.decodeIfPresent(ManualLocation.self, forKey: .manualLocation)
        calendar = try c.decodeIfPresent(CalendarSettings.self, forKey: .calendar) ?? d.calendar
        menuBarStyle = try c.decodeIfPresent(MenuBarStyle.self, forKey: .menuBarStyle) ?? d.menuBarStyle
    }
}
