import Adhan
import Foundation

public enum PrayerName: String, Codable, CaseIterable, Identifiable, CodingKeyRepresentable {
    case fajr, sunrise, dhuhr, asr, maghrib, isha

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .fajr: return "Fajr"
        case .sunrise: return "Shuruq"
        case .dhuhr: return "Dhuhr"
        case .asr: return "Asr"
        case .maghrib: return "Maghrib"
        case .isha: return "Isha"
        }
    }

    /// Shuruq (sunrise) is shown but is not a prayer: no notification, not "next prayer".
    public var isPrayer: Bool { self != .sunrise }
}

public struct PrayerEntry: Equatable, Identifiable {
    public let name: PrayerName
    public let time: Date
    public var id: PrayerName { name }

    public init(name: PrayerName, time: Date) {
        self.name = name
        self.time = time
    }
}

public struct DaySchedule: Equatable {
    /// Start of the day (in the calculator's time zone).
    public let day: Date
    /// Fajr, Shuruq, Dhuhr, Asr, Maghrib, Isha in chronological order.
    public let entries: [PrayerEntry]

    public func time(of name: PrayerName) -> Date? {
        entries.first { $0.name == name }?.time
    }
}

public struct GeoPoint: Codable, Equatable {
    public var latitude: Double
    public var longitude: Double

    public init(latitude: Double, longitude: Double) {
        self.latitude = latitude
        self.longitude = longitude
    }

    public static let paris = GeoPoint(latitude: 48.8566, longitude: 2.3522)
}

/// What the menu bar shows.
public enum MenuBarStatus: Equatable {
    /// A prayer started less than `PrayerCalculator.prayerTimeWindow` ago.
    case prayerTime(PrayerEntry)
    /// Waiting for the next prayer.
    case countdown(PrayerEntry)
    /// No times could be computed (e.g. invalid location).
    case unavailable
}

/// Offline prayer-time calculation (wraps the Adhan library).
public struct PrayerCalculator {
    public var settings: PrayerSettings
    public var timeZone: TimeZone

    public init(settings: PrayerSettings, timeZone: TimeZone = .current) {
        self.settings = settings
        self.timeZone = timeZone
    }

    var calendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = timeZone
        return cal
    }

    var parameters: CalculationParameters {
        var params = CalculationMethod.other.params
        params.fajrAngle = settings.fajrAngle
        params.ishaAngle = settings.ishaAngle
        params.madhab = settings.asrMethod == .hanafi ? .hanafi : .shafi
        switch settings.highLatitude {
        case .automatic: params.highLatitudeRule = nil  // Adhan picks per latitude
        case .middleOfTheNight: params.highLatitudeRule = .middleOfTheNight
        case .seventhOfTheNight: params.highLatitudeRule = .seventhOfTheNight
        case .twilightAngle: params.highLatitudeRule = .twilightAngle
        }
        params.adjustments = PrayerAdjustments(
            fajr: settings.offset(for: .fajr),
            sunrise: settings.offset(for: .sunrise),
            dhuhr: settings.offset(for: .dhuhr),
            asr: settings.offset(for: .asr),
            maghrib: settings.offset(for: .maghrib),
            isha: settings.offset(for: .isha)
        )
        return params
    }

    /// Prayer times for the calendar day containing `date`.
    public func schedule(for date: Date, at location: GeoPoint) -> DaySchedule? {
        let components = calendar.dateComponents([.year, .month, .day], from: date)
        guard let times = PrayerTimes(
            coordinates: Coordinates(latitude: location.latitude, longitude: location.longitude),
            date: components,
            calculationParameters: parameters
        ) else { return nil }

        return DaySchedule(
            day: calendar.startOfDay(for: date),
            entries: [
                PrayerEntry(name: .fajr, time: times.fajr),
                PrayerEntry(name: .sunrise, time: times.sunrise),
                PrayerEntry(name: .dhuhr, time: times.dhuhr),
                PrayerEntry(name: .asr, time: times.asr),
                PrayerEntry(name: .maghrib, time: times.maghrib),
                PrayerEntry(name: .isha, time: times.isha),
            ]
        )
    }

    /// The next actual prayer (Shuruq excluded) strictly after `now`.
    /// After Isha this is tomorrow's Fajr.
    public func nextPrayer(after now: Date, at location: GeoPoint) -> PrayerEntry? {
        for offset in 0...1 {
            guard let day = calendar.date(byAdding: .day, value: offset, to: now),
                  let schedule = schedule(for: day, at: location) else { continue }
            if let next = schedule.entries.first(where: { $0.name.isPrayer && $0.time > now }) {
                return next
            }
        }
        return nil
    }

    /// How long the menu bar shows "now" after a prayer starts.
    public static let prayerTimeWindow: TimeInterval = 20 * 60

    /// "now" for `prayerTimeWindow` after a prayer starts, else a countdown to the next one.
    /// Isha's window can run past midnight, so yesterday's schedule is checked too.
    public func menuBarStatus(at now: Date, at location: GeoPoint) -> MenuBarStatus {
        for offset in [0, -1] {
            guard let day = calendar.date(byAdding: .day, value: offset, to: now),
                  let schedule = schedule(for: day, at: location) else { continue }
            if let current = schedule.entries.last(where: { $0.name.isPrayer && $0.time <= now }),
               now.timeIntervalSince(current.time) < Self.prayerTimeWindow {
                return .prayerTime(current)
            }
        }
        if let next = nextPrayer(after: now, at: location) { return .countdown(next) }
        return .unavailable
    }

    /// All prayers (Shuruq excluded) from `now` over the next `days` days.
    public func upcomingPrayers(from now: Date, days: Int, at location: GeoPoint) -> [PrayerEntry] {
        (0..<days).flatMap { offset -> [PrayerEntry] in
            guard let day = calendar.date(byAdding: .day, value: offset, to: now),
                  let schedule = schedule(for: day, at: location) else { return [] }
            return schedule.entries.filter { $0.name.isPrayer && $0.time > now }
        }
    }
}
