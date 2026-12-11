import AppKit
import Combine
import Foundation
import PrayerCore
import ServiceManagement

@MainActor
final class AppState: ObservableObject {
    @Published var settings: PrayerSettings {
        didSet {
            guard settings != oldValue else { return }
            saveSettings()
            recompute(reschedule: true)
        }
    }

    @Published private(set) var now = Date()
    @Published private(set) var today: DaySchedule?
    @Published private(set) var next: PrayerEntry?
    @Published private(set) var status: MenuBarStatus = .unavailable

    let location = LocationService()
    let notifications = NotificationService()
    let calendarSync = CalendarSyncService()

    private var timer: Timer?
    private var cancellables = Set<AnyCancellable>()
    private var scheduledDay: Date?
    private static let settingsKey = "settings"

    init() {
        if let data = UserDefaults.standard.data(forKey: Self.settingsKey),
           let saved = try? JSONDecoder().decode(PrayerSettings.self, from: data) {
            settings = saved
        } else {
            settings = .default
        }

        // Recalculate when the detected location changes.
        location.$point
            .removeDuplicates()
            .dropFirst()
            .sink { [weak self] _ in
                Task { @MainActor [weak self] in self?.recompute(reschedule: true) }
            }
            .store(in: &cancellables)

        // Forward nested objects' changes so views refresh.
        location.objectWillChange
            .sink { [weak self] _ in Task { @MainActor [weak self] in self?.objectWillChange.send() } }
            .store(in: &cancellables)
        notifications.objectWillChange
            .sink { [weak self] _ in Task { @MainActor [weak self] in self?.objectWillChange.send() } }
            .store(in: &cancellables)
        calendarSync.objectWillChange
            .sink { [weak self] _ in Task { @MainActor [weak self] in self?.objectWillChange.send() } }
            .store(in: &cancellables)

        observeSystemEvents()
        location.start()
        notifications.start()
        recompute(reschedule: true)
        startMinuteTimer()
    }

    // MARK: Derived values

    var calculator: PrayerCalculator { PrayerCalculator(settings: settings) }

    var currentPoint: GeoPoint {
        if let manual = settings.manualLocation {
            return GeoPoint(latitude: manual.latitude, longitude: manual.longitude)
        }
        return location.point ?? .paris
    }

    var locationLabel: String {
        if let manual = settings.manualLocation { return manual.name }
        if location.point == nil { return "Paris (default)" }
        if let name = location.placeName { return name }
        let p = currentPoint
        return String(format: "%.3f, %.3f", p.latitude, p.longitude)
    }

    /// Explains why we're not using a fresh automatic location, if relevant.
    var locationWarning: String? {
        guard settings.manualLocation == nil else { return nil }
        if location.isDenied {
            return location.point == nil
                ? "Location access denied, showing Paris."
                : "Location access denied, using last known place."
        }
        return nil
    }

    /// Text next to the Kaaba icon: "1h20", "45m", or "now" during a prayer's first 20 minutes.
    var menuBarText: String {
        PrayerFormat.menuBarText(status, now: now)
    }

    // MARK: Updates

    func recompute(reschedule: Bool = false) {
        now = Date()
        let point = currentPoint
        let calc = calculator
        today = calc.schedule(for: now, at: point)
        next = calc.nextPrayer(after: now, at: point)
        status = calc.menuBarStatus(at: now, at: point)

        let day = Calendar.current.startOfDay(for: now)
        if reschedule || scheduledDay != day {
            scheduledDay = day
            notifications.schedule(calc.upcomingPrayers(from: now, days: 2, at: point), settings: settings, now: now)
            calendarSync.request(calc.calendarPlan(from: now, at: point))
        }
    }

    // MARK: Calendar

    var calendarPlan: CalendarPlan { calculator.calendarPlan(from: Date(), at: currentPoint) }

    /// Next Friday prayer block, for the preview in Settings.
    var nextJumuahBlock: CalendarBlock? {
        var s = settings
        s.calendar.jumuah.enabled = true
        return PrayerCalculator(settings: s).calendarPlan(from: Date(), at: currentPoint)
            .blocks.first { $0.key.hasPrefix("jumuah-") }
    }

    func connectGoogle() async {
        await calendarSync.connect()
        if calendarSync.auth.isConnected { syncCalendarNow() }
    }

    func syncCalendarNow() {
        calendarSync.request(calendarPlan, force: true)
    }

    /// Removes the app's upcoming events from Google Calendar, then signs out.
    func disconnectGoogle() async {
        let plan = calendarPlan
        await calendarSync.disconnect(windowStart: plan.windowStart, windowEnd: plan.windowEnd)
    }

    private func tick() {
        recompute()
    }

    /// Fires on each minute boundary so the countdown flips exactly on time.
    private func startMinuteTimer() {
        timer?.invalidate()
        let cal = Calendar.current
        let nextMinute = cal.nextDate(after: Date(), matching: DateComponents(second: 0),
                                      matchingPolicy: .nextTime) ?? Date().addingTimeInterval(60)
        let t = Timer(fire: nextMinute, interval: 60, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in self?.tick() }
        }
        t.tolerance = 1
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    private func observeSystemEvents() {
        let ws = NSWorkspace.shared.notificationCenter
        ws.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.location.refresh()
                self.notifications.refreshAuthorization()
                self.recompute(reschedule: true)
                self.startMinuteTimer()
            }
        }

        let nc = NotificationCenter.default
        for name in [Notification.Name.NSCalendarDayChanged,
                     .NSSystemTimeZoneDidChange,
                     .NSSystemClockDidChange] {
            nc.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor [weak self] in
                    self?.recompute(reschedule: true)
                    self?.startMinuteTimer()
                }
            }
        }
    }

    private func saveSettings() {
        if let data = try? JSONEncoder().encode(settings) {
            UserDefaults.standard.set(data, forKey: Self.settingsKey)
        }
    }

    // MARK: Launch at login

    var launchAtLogin: Bool {
        SMAppService.mainApp.status == .enabled
    }

    func setLaunchAtLogin(_ enabled: Bool) throws {
        if enabled {
            try SMAppService.mainApp.register()
        } else {
            try SMAppService.mainApp.unregister()
        }
        objectWillChange.send()
    }
}
