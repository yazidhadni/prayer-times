import AppKit
import PrayerCore
import SwiftUI

/// Hosts the settings in a regular window. (The SwiftUI `Settings` scene is
/// unreliable to open from a menu-bar-only app.)
@MainActor
final class SettingsWindowController {
    static let shared = SettingsWindowController()
    private var window: NSWindow?

    func show(state: AppState) {
        if window == nil {
            let hosting = NSHostingController(rootView: SettingsView().environmentObject(state))
            let w = NSWindow(contentViewController: hosting)
            w.title = "Prayer Times Settings"
            w.styleMask = [.titled, .closable]
            w.isReleasedWhenClosed = false
            w.center()
            window = w
        }
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }
}

struct SettingsView: View {
    @EnvironmentObject var state: AppState
    @State private var cityQuery = ""
    @State private var searching = false
    @State private var searchError: String?
    @State private var loginError: String?

    var body: some View {
        Form {
            calculationSection
            offsetsSection
            notificationsSection
            calendarAccountSection
            jumuahSection
            dailyPrayersSection
            locationSection
            generalSection
        }
        .formStyle(.grouped)
        .frame(width: 460, height: 720)
    }

    // MARK: Sections

    private var calculationSection: some View {
        Section {
            Stepper(value: $state.settings.fajrAngle, in: 10...20, step: 0.5) {
                LabeledContent("Fajr angle", value: String(format: "%.1f°", state.settings.fajrAngle))
            }
            Stepper(value: $state.settings.ishaAngle, in: 10...20, step: 0.5) {
                LabeledContent("Isha angle", value: String(format: "%.1f°", state.settings.ishaAngle))
            }
            Picker("Asr", selection: $state.settings.asrMethod) {
                ForEach(AsrMethod.allCases) { Text($0.label).tag($0) }
            }
            Picker("High latitude rule", selection: $state.settings.highLatitude) {
                ForEach(HighLatitudeMode.allCases) { Text($0.label).tag($0) }
            }
        } header: {
            Text("Calculation")
        } footer: {
            Text("Defaults (18° / 18°) aim at the Grande Mosquée de Paris. Compare with the official timetable and adjust.")
        }
    }

    private var offsetsSection: some View {
        Section("Adjustments (minutes)") {
            ForEach(PrayerName.allCases) { prayer in
                Stepper(value: offsetBinding(prayer), in: -30...30) {
                    LabeledContent(prayer.label, value: signed(state.settings.offset(for: prayer)))
                }
            }
            Button("Reset calculation to defaults") {
                var s = state.settings
                let d = PrayerSettings.default
                s.fajrAngle = d.fajrAngle
                s.ishaAngle = d.ishaAngle
                s.asrMethod = d.asrMethod
                s.highLatitude = d.highLatitude
                s.offsets = d.offsets
                state.settings = s
            }
        }
    }

    private var notificationsSection: some View {
        Section("Notifications") {
            Toggle("Notify at prayer time", isOn: $state.settings.notifyAtPrayerTime)
            Stepper(value: $state.settings.reminderMinutes, in: 0...60, step: 5) {
                LabeledContent("Reminder before",
                               value: state.settings.reminderMinutes == 0 ? "Off" : "\(state.settings.reminderMinutes) min")
            }
            if !state.notifications.isAuthorized {
                HStack {
                    Text("Notifications are disabled for this app.")
                        .foregroundStyle(.orange)
                    Spacer()
                    Button("Open System Settings") {
                        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.notifications") {
                            NSWorkspace.shared.open(url)
                        }
                    }
                }
            }
        }
    }

    private var calendarAccountSection: some View {
        Section {
            if state.calendarSync.auth.config == nil {
                Text("Google sign-in isn't set up: add Resources/GoogleOAuth.plist and rebuild (see README).")
                    .foregroundStyle(.orange)
            } else if state.calendarSync.auth.isConnected {
                LabeledContent("Google Calendar", value: syncStatus)
                HStack {
                    Button("Sync now") { state.syncCalendarNow() }
                        .disabled(state.calendarSync.isSyncing)
                    Spacer()
                    Button("Disconnect") { Task { await state.disconnectGoogle() } }
                }
            } else {
                HStack {
                    Text("Google Calendar")
                    Spacer()
                    Button(state.calendarSync.auth.isConnecting ? "Waiting for browser…" : "Connect") {
                        Task { await state.connectGoogle() }
                    }
                    .disabled(state.calendarSync.auth.isConnecting)
                }
            }
            if let error = state.calendarSync.lastError {
                Text(error).foregroundStyle(.red)
            }
        } header: {
            Text("Calendar")
        } footer: {
            Text("Events are private: people who can see your calendar only see you as busy, never the title. Disconnecting removes upcoming events.")
        }
    }

    private var jumuahSection: some View {
        Section {
            Toggle("Block Friday prayer (Jumu'ah)", isOn: $state.settings.calendar.jumuah.enabled)
            if state.settings.calendar.jumuah.enabled {
                BlockRuleEditor(rule: $state.settings.calendar.jumuah, anchor: "Dhuhr")
                if let block = state.nextJumuahBlock {
                    LabeledContent("Next", value: blockSummary(block))
                }
            }
        } footer: {
            Text("Every Friday, around Dhuhr, for the next 8 weeks so colleagues can't book a meeting over it.")
        }
    }

    private var dailyPrayersSection: some View {
        Section {
            ForEach(PrayerName.allCases.filter(\.isPrayer)) { prayer in
                Toggle(prayer.label, isOn: ruleBinding(prayer).enabled)
                if state.settings.calendar.rule(for: prayer).enabled {
                    BlockRuleEditor(rule: ruleBinding(prayer), anchor: prayer.label)
                        .padding(.leading, 16)
                }
            }
        } header: {
            Text("Daily prayers in calendar")
        } footer: {
            Text("Next 2 weeks. On Fridays, the Jumu'ah block replaces Dhuhr when enabled.")
        }
    }

    private var syncStatus: String {
        if state.calendarSync.isSyncing { return "Syncing…" }
        guard let last = state.calendarSync.lastSync else { return "Connected" }
        return "Synced at \(PrayerFormat.time(last))"
    }

    private func blockSummary(_ block: CalendarBlock) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_GB")
        f.dateFormat = "EEE d MMM"
        return "\(f.string(from: block.start)) · \(PrayerFormat.time(block.start))–\(PrayerFormat.time(block.end))"
    }

    private func ruleBinding(_ prayer: PrayerName) -> Binding<PrayerBlockRule> {
        Binding(
            get: { state.settings.calendar.rule(for: prayer) },
            set: { state.settings.calendar.prayers[prayer] = $0 }
        )
    }

    private var locationSection: some View {
        Section("Location") {
            Toggle("Detect automatically", isOn: Binding(
                get: { state.settings.manualLocation == nil },
                set: { auto in
                    if auto {
                        state.settings.manualLocation = nil
                    } else if state.settings.manualLocation == nil {
                        let p = state.currentPoint
                        state.settings.manualLocation = ManualLocation(
                            name: state.locationLabel, latitude: p.latitude, longitude: p.longitude)
                    }
                }
            ))
            LabeledContent("Current", value: state.locationLabel)
            if let warning = state.locationWarning {
                Text(warning).foregroundStyle(.orange)
            }
            if state.settings.manualLocation != nil {
                HStack {
                    TextField("City", text: $cityQuery, prompt: Text("e.g. Lyon, France"))
                        .onSubmit(search)
                    Button(searching ? "Searching…" : "Set", action: search)
                        .disabled(cityQuery.trimmingCharacters(in: .whitespaces).isEmpty || searching)
                }
                if let searchError {
                    Text(searchError).foregroundStyle(.red)
                }
            }
        }
    }

    private var generalSection: some View {
        Section("General") {
            Picker("Menu bar", selection: $state.settings.menuBarStyle) {
                ForEach(MenuBarStyle.allCases) { Text($0.label).tag($0) }
            }
            Toggle("Launch at login", isOn: Binding(
                get: { state.launchAtLogin },
                set: { enabled in
                    do {
                        try state.setLaunchAtLogin(enabled)
                        loginError = nil
                    } catch {
                        loginError = error.localizedDescription
                    }
                }
            ))
            if let loginError {
                Text(loginError).foregroundStyle(.red)
            }
        }
    }

    // MARK: Helpers

    private func offsetBinding(_ prayer: PrayerName) -> Binding<Int> {
        Binding(
            get: { state.settings.offset(for: prayer) },
            set: { state.settings.offsets[prayer] = $0 == 0 ? nil : $0 }
        )
    }

    private func signed(_ value: Int) -> String {
        value > 0 ? "+\(value)" : "\(value)"
    }

    private func search() {
        let query = cityQuery.trimmingCharacters(in: .whitespaces)
        guard !query.isEmpty else { return }
        searching = true
        searchError = nil
        Task {
            defer { searching = false }
            do {
                if let found = try await LocationService.search(query) {
                    state.settings.manualLocation = found
                    cityQuery = ""
                } else {
                    searchError = "No place found for “\(query)”."
                }
            } catch {
                searchError = "Search failed (needs internet): \(error.localizedDescription)"
            }
        }
    }
}

/// Busy/free, minutes before/after the prayer time, and event title.
private struct BlockRuleEditor: View {
    @Binding var rule: PrayerBlockRule
    let anchor: String

    var body: some View {
        Toggle("Show as busy", isOn: $rule.busy)
        Stepper(value: $rule.minutesBefore, in: 0...120, step: 5) {
            LabeledContent("Before \(anchor)", value: "\(rule.minutesBefore) min")
        }
        Stepper(value: $rule.minutesAfter, in: 0...180, step: 5) {
            LabeledContent("After \(anchor)", value: "\(rule.minutesAfter) min")
        }
        TextField("Event title", text: $rule.title)
    }
}
