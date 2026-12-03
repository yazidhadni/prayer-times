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
    }
}
