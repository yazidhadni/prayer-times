import SwiftUI

@main
struct PrayerTimesApp: App {
    @StateObject private var state = AppState()

    var body: some Scene {
        MenuBarExtra {
            MenuView()
                .environmentObject(state)
        } label: {
            // Kaaba + "1h20" / "45m" / "now". Prayer name and time are in the dropdown.
            HStack(spacing: 4) {
                Image(nsImage: KaabaIcon.image)
                if !state.menuBarText.isEmpty {
                    Text(state.menuBarText)
                        .monospacedDigit()
                }
            }
        }
        .menuBarExtraStyle(.window)
    }
}
