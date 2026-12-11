import CoreLocation
import MapKit

/// Finds the user's place, either from Location Services or from a city they type.
/// Only a rough position is needed: a few kilometres moves sunrise by seconds.
final class Locator: NSObject, ObservableObject, CLLocationManagerDelegate {
    static let shared = Locator()

    enum Status: Equatable {
        case idle
        case locating
        case denied
        case failed(String)
    }

    @Published private(set) var status = Status.idle
    @Published private(set) var results: [Preferences.Place] = []
    @Published private(set) var searching = false

    private let manager = CLLocationManager()
    private let settings = Preferences.shared
    private var search: MKLocalSearch?

    private override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyKilometer
    }

    /// Ask macOS for the current location. The first time, macOS asks the user for permission.
    func locate() {
        switch manager.authorizationStatus {
        case .denied, .restricted:
            status = .denied
        case .notDetermined:
            status = .locating
            manager.requestWhenInUseAuthorization()
        default:
            status = .locating
            manager.requestLocation()
        }
    }

    /// Refresh the place quietly, e.g. at launch, in case the user has travelled. Never prompts.
    func refreshIfAllowed() {
        guard settings.followSun, isAuthorized else { return }
        manager.requestLocation()
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        switch manager.authorizationStatus {
        case _ where isAuthorized:
            if status == .locating { manager.requestLocation() }
        case .denied, .restricted:
            if status == .locating { status = .denied }
        default:
            break
        }
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let location = locations.last else { return }
        let fromGPS = status == .locating
        let keepName = settings.place.map { previous in
            CLLocation(latitude: previous.latitude, longitude: previous.longitude).distance(from: location) < 25_000
        } ?? false
        let name = keepName ? settings.place?.name ?? "" : ""
        settings.place = Preferences.Place(latitude: location.coordinate.latitude,
                                           longitude: location.coordinate.longitude, name: name)
        if fromGPS { status = .idle }
        if name.isEmpty { nameLookup(location) }
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        guard status == .locating else { return }
        if (error as? CLError)?.code == .denied {
            status = .denied
        } else {
            status = .failed("Your Mac couldn't find its location. Check that Wi-Fi is on, or type a city instead.")
        }
    }

    private var isAuthorized: Bool {
        let s = manager.authorizationStatus
        return s == .authorizedAlways
    }

    // MARK: Typed city

    func searchCity(_ text: String) {
        let query = text.trimmingCharacters(in: .whitespaces)
        guard !query.isEmpty else { results = []; return }
        searching = true
        runSearch(query, retriesLeft: 1)
    }

    private func runSearch(_ query: String, retriesLeft: Int) {
        search?.cancel()
        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = query
        request.resultTypes = .address
        let s = MKLocalSearch(request: request)
        search = s
        s.start { [weak self] response, error in
            DispatchQueue.main.async {
                guard let self else { return }
                // MapKit's first request after launch sometimes fails; one quiet retry covers it.
                if error != nil && response == nil && retriesLeft > 0 {
                    self.runSearch(query, retriesLeft: retriesLeft - 1)
                    return
                }
                self.searching = false
                self.results = Self.places(from: response?.mapItems ?? [])
                if !self.results.isEmpty {
                    if case .failed = self.status { self.status = .idle }
                } else if let error = error as? MKError, error.code != .placemarkNotFound {
                    self.status = .failed("Couldn't search right now. Check your internet connection and try again.")
                } else {
                    self.status = .failed("No place called \"\(query)\" was found.")
                }
            }
        }
    }

    private static func places(from items: [MKMapItem]) -> [Preferences.Place] {
        var seen = Set<String>()
        var out: [Preferences.Place] = []
        for item in items {
            let pm = item.placemark
            var parts: [String] = []
            for part in [pm.locality ?? item.name, pm.administrativeArea, pm.country] {
                if let part, !part.isEmpty, !parts.contains(part) { parts.append(part) }
            }
            let label = parts.joined(separator: ", ")
            guard !label.isEmpty, seen.insert(label).inserted else { continue }
            out.append(Preferences.Place(latitude: pm.coordinate.latitude, longitude: pm.coordinate.longitude, name: label))
            if out.count == 4 { break }
        }
        return out
    }

    func choose(_ place: Preferences.Place) {
        settings.place = place
        results = []
        status = .idle
    }

    func clearResults() {
        results = []
        if case .failed = status { status = .idle }
    }

    // MARK: Place name

    private func nameLookup(_ location: CLLocation) {
        // Ask for the nearest address and keep only its town.
        CLGeocoder().reverseGeocodeLocation(location) { [weak self] placemarks, _ in
            guard let pm = placemarks?.first, let town = pm.locality ?? pm.administrativeArea ?? pm.country else { return }
            DispatchQueue.main.async {
                guard let self, var place = self.settings.place,
                      abs(place.latitude - location.coordinate.latitude) < 0.01 else { return }
                place.name = town
                self.settings.place = place
            }
        }
    }
}
