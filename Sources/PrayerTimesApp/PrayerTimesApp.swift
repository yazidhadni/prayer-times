import SwiftUI

@main
struct PrayerTimesApp: App {
    @StateObject private var state = AppState()

    var body: some Scene {
        MenuBarExtra {
            MenuView()
                .environmentObject(state)
        } label: {
            // Compact: Kaaba + "1h20" / "now". Detailed: "Asr 14:52 · −1h20" (see Settings → General).
            HStack(spacing: 4) {
                if state.settings.menuBarStyle.showsIcon {
                    Image(nsImage: KaabaIcon.image)
                }
                if !state.menuBarText.isEmpty {
                    Text(state.menuBarText)
                        .monospacedDigit()
                }
            }
        }
        .menuBarExtraStyle(.window)
    }
}
