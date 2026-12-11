import Combine
import Foundation
import PrayerCore

/// Keeps the app's events in Google Calendar in line with a `CalendarPlan`.
/// Events are found by a private extended property, so no local ID mapping is
/// needed and a reinstall picks up where it left off.
@MainActor
final class CalendarSyncService: ObservableObject {
    let auth = GoogleAuth()

    @Published private(set) var isSyncing = false
    @Published private(set) var lastSync: Date?
    @Published private(set) var lastError: String?

    private var client: GoogleCalendarClient { GoogleCalendarClient(auth: auth) }
    private var debounce: Task<Void, Never>?
    private var running = false
    private var pending: CalendarPlan?
    private var lastSynced: CalendarPlan?
    private var cancellables = Set<AnyCancellable>()

    /// Skip API calls when nothing changed since a sync this recent.
    private static let freshness: TimeInterval = 6 * 3600

    init() {
        auth.objectWillChange
            .sink { [weak self] _ in Task { @MainActor [weak self] in self?.objectWillChange.send() } }
            .store(in: &cancellables)
    }

    /// Requests a sync. Debounced so typing a title or clicking a stepper
    /// several times only syncs once.
    func request(_ plan: CalendarPlan, force: Bool = false) {
        guard auth.isConnected else { return }
        if !force, plan == lastSynced, let lastSync, Date().timeIntervalSince(lastSync) < Self.freshness {
            return
        }
        debounce?.cancel()
        debounce = Task { [weak self] in
            if !force { try? await Task.sleep(nanoseconds: 2_000_000_000) }
            guard !Task.isCancelled else { return }
            self?.enqueue(plan)
        }
    }

    /// Removes the app's upcoming events, e.g. before disconnecting.
    @discardableResult
    func removeAll(from start: Date, to end: Date) async -> Error? {
        debounce?.cancel()
        let empty = CalendarPlan(windowStart: start, windowEnd: end, blocks: [])
        do {
            try await apply(empty)
            return nil
        } catch {
            lastError = error.localizedDescription
            return error
        }
    }

    func connect() async {
        do {
            try await auth.connect()
            lastError = nil
        } catch is CancellationError {
        } catch {
            lastError = error.localizedDescription
        }
    }

    func disconnect(windowStart: Date, windowEnd: Date) async {
        let removalError = await removeAll(from: windowStart, to: windowEnd)
        await auth.disconnect()
        lastSynced = nil
        lastSync = nil
        lastError = removalError.map {
            "Disconnected, but upcoming events couldn't be removed (\($0.localizedDescription)). Delete them in Google Calendar."
        }
    }

    // MARK: Sync

    /// One sync at a time; the latest plan requested meanwhile runs next.
    private func enqueue(_ plan: CalendarPlan) {
        if running {
            pending = plan
            return
        }
        running = true
        isSyncing = true
        Task {
            var next: CalendarPlan? = plan
            while let current = next {
                pending = nil
                do {
                    try await apply(current)
                    lastSynced = current
                    lastSync = Date()
                    lastError = nil
                } catch {
                    lastError = error.localizedDescription
                    NSLog("PrayerTimes: calendar sync failed: \(error.localizedDescription)")
                }
                next = pending
            }
            running = false
            isSyncing = false
        }
    }

    private func apply(_ plan: CalendarPlan) async throws {
        let client = client
        let now = Date()
        let existing = try await client.listAppEvents(from: plan.windowStart, to: plan.windowEnd)

        var byKey: [String: [GoogleEvent]] = [:]
        for event in existing {
            byKey[event.blockKey ?? "", default: []].append(event)
        }

        for block in plan.blocks {
            var matches = byKey.removeValue(forKey: block.key) ?? []
            if matches.isEmpty {
                try await client.insert(GoogleEvent(block: block))
                continue
            }
            let keep = matches.removeFirst()
            if !keep.matches(block), let id = keep.id {
                try await client.patch(id: id, GoogleEvent(block: block))
            }
            // Duplicates (e.g. from an interrupted sync).
            for extra in matches {
                if let id = extra.id { try await client.delete(id: id) }
            }
        }

        // Events no longer wanted. Ones already finished are history: leave them.
        for event in byKey.values.joined() {
            guard let id = event.id, (event.endDate ?? .distantFuture) > now else { continue }
            try await client.delete(id: id)
        }
    }
}
