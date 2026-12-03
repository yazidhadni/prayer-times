import CoreLocation
import Foundation
import PrayerCore

/// Detects the Mac's location and remembers the last known one, so prayer
/// times keep working offline and when Location Services is unavailable.
final class LocationService: NSObject, ObservableObject, CLLocationManagerDelegate {
    @Published private(set) var point: GeoPoint?
    @Published private(set) var placeName: String?
    @Published private(set) var authorization: CLAuthorizationStatus = .notDetermined

    private let manager = CLLocationManager()
    private let geocoder = CLGeocoder()
    private let defaults = UserDefaults.standard

    private enum Key {
        static let point = "lastLocation"
        static let placeName = "lastPlaceName"
    }

    /// Ignore moves smaller than this (meters) to avoid needless recalculation.
    private let minimumMove: CLLocationDistance = 2_000

    var isAuthorized: Bool {
        authorization == .authorizedAlways || authorization == .authorized
    }

    var isDenied: Bool {
        authorization == .denied || authorization == .restricted
    }

    override init() {
        super.init()
        if let data = defaults.data(forKey: Key.point),
           let saved = try? JSONDecoder().decode(GeoPoint.self, from: data) {
            point = saved
        }
        placeName = defaults.string(forKey: Key.placeName)
    }

    func start() {
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyKilometer
        authorization = manager.authorizationStatus
        if authorization == .notDetermined {
            manager.requestWhenInUseAuthorization()
        } else if isAuthorized {
            beginUpdates()
        }
    }

    /// Ask for a fresh fix (e.g. after the Mac wakes up).
    func refresh() {
        if isAuthorized { manager.requestLocation() }
    }

    private func beginUpdates() {
        manager.startMonitoringSignificantLocationChanges()
        manager.requestLocation()
    }

    // MARK: CLLocationManagerDelegate

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        authorization = manager.authorizationStatus
        if isAuthorized { beginUpdates() }
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let location = locations.last else { return }
        if let current = point {
            let previous = CLLocation(latitude: current.latitude, longitude: current.longitude)
            if previous.distance(from: location) < minimumMove, placeName != nil { return }
        }
        let newPoint = GeoPoint(latitude: location.coordinate.latitude,
                                longitude: location.coordinate.longitude)
        point = newPoint
        if let data = try? JSONEncoder().encode(newPoint) {
            defaults.set(data, forKey: Key.point)
        }
        reverseGeocode(location)
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        // Keep the last known location; nothing else to do.
        NSLog("PrayerTimes: location error: \(error.localizedDescription)")
    }

    private func reverseGeocode(_ location: CLLocation) {
        geocoder.cancelGeocode()
        geocoder.reverseGeocodeLocation(location) { [weak self] placemarks, _ in
            guard let self, let mark = placemarks?.first else { return }
            let name = [mark.locality ?? mark.subAdministrativeArea, mark.isoCountryCode]
                .compactMap { $0 }
                .joined(separator: ", ")
            DispatchQueue.main.async {
                self.placeName = name.isEmpty ? nil : name
                self.defaults.set(self.placeName, forKey: Key.placeName)
            }
        }
    }

    /// Looks up a city name for the manual location setting (needs network).
    static func search(_ query: String) async throws -> ManualLocation? {
        let marks = try await CLGeocoder().geocodeAddressString(query)
        guard let mark = marks.first, let loc = mark.location else { return nil }
        let name = [mark.locality ?? mark.name, mark.isoCountryCode]
            .compactMap { $0 }
            .joined(separator: ", ")
        return ManualLocation(name: name.isEmpty ? query : name,
                              latitude: loc.coordinate.latitude,
                              longitude: loc.coordinate.longitude)
    }
}
