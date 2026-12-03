import AppKit
import PrayerCore
import SwiftUI

struct MenuView: View {
    @EnvironmentObject var state: AppState

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            header
            Divider()
            prayerList
            if let next = state.next, !(state.today?.entries.contains(next) ?? false) {
                tomorrowRow(next)
            }
            Divider()
            footer
        }
        .padding(14)
        .frame(width: 270)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(PrayerFormat.gregorian(state.now))
                .font(.headline)
            Text(PrayerFormat.hijri(state.now))
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
    }

    @ViewBuilder
    private var prayerList: some View {
        if let today = state.today {
            VStack(spacing: 2) {
                ForEach(today.entries) { entry in
                    row(entry)
                }
            }
        } else {
            Text("Unable to compute prayer times for this location.")
                .foregroundStyle(.secondary)
        }
    }

    private func row(_ entry: PrayerEntry) -> some View {
        let isNext = state.next == entry
        let isPast = entry.time <= state.now
        return HStack {
            Text(entry.name.label)
                .fontWeight(isNext ? .semibold : .regular)
            Spacer()
            if isNext {
                Text("−" + PrayerFormat.countdown(from: state.now, to: entry.time))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Text(PrayerFormat.time(entry.time))
                .monospacedDigit()
                .fontWeight(isNext ? .semibold : .regular)
        }
        .foregroundStyle(isPast || !entry.name.isPrayer ? .secondary : .primary)
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(
            RoundedRectangle(cornerRadius: 6)
                .fill(isNext ? Color.accentColor.opacity(0.18) : Color.clear)
        )
    }

    private func tomorrowRow(_ next: PrayerEntry) -> some View {
        HStack {
            Text("Tomorrow · \(next.name.label)")
                .fontWeight(.semibold)
            Spacer()
            Text("−" + PrayerFormat.countdown(from: state.now, to: next.time))
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(PrayerFormat.time(next.time))
                .monospacedDigit()
                .fontWeight(.semibold)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(RoundedRectangle(cornerRadius: 6).fill(Color.accentColor.opacity(0.18)))
    }

    private var footer: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(state.locationLabel, systemImage: state.settings.manualLocation == nil ? "location" : "mappin")
                .font(.caption)
                .foregroundStyle(.secondary)
            if let warning = state.locationWarning {
                Text(warning)
                    .font(.caption)
                    .foregroundStyle(.orange)
            }
            HStack {
                Button("Settings…") {
                    SettingsWindowController.shared.show(state: state)
                }
                Spacer()
                Button("Quit") { NSApp.terminate(nil) }
            }
        }
    }
}
