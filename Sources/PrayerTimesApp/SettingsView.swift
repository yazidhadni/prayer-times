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
            locationSection
            generalSection
        }
        .formStyle(.grouped)
        .frame(width: 440, height: 640)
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
