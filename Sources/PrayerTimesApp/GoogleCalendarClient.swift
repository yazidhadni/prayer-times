import Foundation
import PrayerCore

/// The subset of a Google Calendar event the app reads and writes.
struct GoogleEvent: Codable {
    struct EventTime: Codable {
        var dateTime: String?
        var timeZone: String?
    }

    struct ExtendedProperties: Codable {
        var `private`: [String: String]?
    }

    struct Reminders: Codable {
        var useDefault: Bool
    }

    var id: String?
    var summary: String?
    var start: EventTime?
    var end: EventTime?
    /// "opaque" (busy, Google's default, often omitted) or "transparent" (free).
    var transparency: String?
    var visibility: String?
    var extendedProperties: ExtendedProperties?
    var reminders: Reminders?

    static let appMarker = "prayertimes"

    var blockKey: String? { extendedProperties?.private?["key"] }
    var startDate: Date? { start?.dateTime.flatMap(GoogleCalendarClient.parseDate) }
    var endDate: Date? { end?.dateTime.flatMap(GoogleCalendarClient.parseDate) }
    var isBusy: Bool { transparency != "transparent" }

    /// Event body for a planned block. Private visibility: people who can see the
    /// calendar (colleagues) only see "busy", never the title.
    init(block: CalendarBlock, timeZone: TimeZone = .current) {
        summary = block.title
        start = EventTime(dateTime: GoogleCalendarClient.formatDate(block.start), timeZone: timeZone.identifier)
        end = EventTime(dateTime: GoogleCalendarClient.formatDate(block.end), timeZone: timeZone.identifier)
        transparency = block.busy ? "opaque" : "transparent"
        visibility = "private"
        reminders = Reminders(useDefault: false)
        extendedProperties = ExtendedProperties(private: [Self.appMarker: "1", "key": block.key])
    }

    /// True when this event already matches `block` (no update needed).
    func matches(_ block: CalendarBlock) -> Bool {
        startDate == block.start && endDate == block.end && summary == block.title
            && isBusy == block.busy && visibility == "private"
    }
}

struct GoogleAPIError: LocalizedError {
    let status: Int
    let message: String
    var errorDescription: String? { "Google Calendar error \(status): \(message)" }
}

/// Google Calendar REST API (v3) on the user's primary calendar.
@MainActor
struct GoogleCalendarClient {
    let auth: GoogleAuth
    private let base = "https://www.googleapis.com/calendar/v3/calendars/primary/events"

    /// Events created by this app that overlap [from, to).
    func listAppEvents(from: Date, to: Date) async throws -> [GoogleEvent] {
        struct Page: Decodable {
            let items: [GoogleEvent]?
            let nextPageToken: String?
        }
        var events: [GoogleEvent] = []
        var pageToken: String?
        repeat {
            var url = URLComponents(string: base)!
            url.queryItems = [
                .init(name: "privateExtendedProperty", value: "\(GoogleEvent.appMarker)=1"),
                .init(name: "singleEvents", value: "true"),
                .init(name: "maxResults", value: "250"),
                // UTC ("Z") so there's no "+" to be misread as a space in the query.
                .init(name: "timeMin", value: Self.formatDate(from)),
                .init(name: "timeMax", value: Self.formatDate(to)),
            ]
            if let pageToken { url.queryItems?.append(.init(name: "pageToken", value: pageToken)) }
            let data = try await send("GET", url.url!)
            let page = try JSONDecoder().decode(Page.self, from: data)
            events += page.items ?? []
            pageToken = page.nextPageToken
        } while pageToken != nil
        return events
    }

    func insert(_ event: GoogleEvent) async throws {
        _ = try await send("POST", URL(string: base)!, body: event)
    }

    func patch(id: String, _ event: GoogleEvent) async throws {
        _ = try await send("PATCH", URL(string: "\(base)/\(id)")!, body: event)
    }

    func delete(id: String) async throws {
        do {
            _ = try await send("DELETE", URL(string: "\(base)/\(id)")!)
        } catch let error as GoogleAPIError where error.status == 404 || error.status == 410 {
            // Already gone.
        }
    }

    // MARK: HTTP

    private func send(_ method: String, _ url: URL, body: GoogleEvent? = nil, retry: Bool = true) async throws -> Data {
        var req = URLRequest(url: url)
        req.httpMethod = method
        req.setValue("Bearer \(try await auth.validAccessToken())", forHTTPHeaderField: "Authorization")
        if let body {
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.httpBody = try JSONEncoder().encode(body)
        }
        let (data, response) = try await URLSession.shared.data(for: req)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        if status == 401 && retry {
            auth.invalidateAccessToken()
            return try await send(method, url, body: body, retry: false)
        }
        guard (200..<300).contains(status) else {
            struct Envelope: Decodable {
                struct Inner: Decodable { let message: String? }
                let error: Inner?
            }
            let message = (try? JSONDecoder().decode(Envelope.self, from: data))?.error?.message
            throw GoogleAPIError(status: status, message: message ?? "HTTP \(status)")
        }
        return data
    }

    // MARK: Dates

    nonisolated static func formatDate(_ date: Date) -> String {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        f.timeZone = TimeZone(identifier: "UTC")
        return f.string(from: date)
    }

    nonisolated static func parseDate(_ string: String) -> Date? {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        if let d = f.date(from: string) { return d }
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f.date(from: string)
    }
}
