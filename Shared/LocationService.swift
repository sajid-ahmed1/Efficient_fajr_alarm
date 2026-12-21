import CoreLocation

/// Gets one location fix. Fajr times only need a rough position, so the
/// app asks once and stores it rather than tracking you.
@MainActor
final class LocationService: NSObject, ObservableObject, CLLocationManagerDelegate {
    @Published private(set) var isUpdating = false
    @Published private(set) var errorMessage: String?

    private let manager = CLLocationManager()
    private var completion: ((Bool) -> Void)?

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyKilometer
    }

    func requestLocation(completion: ((Bool) -> Void)? = nil) {
        self.completion = completion
        errorMessage = nil
        isUpdating = true
        switch manager.authorizationStatus {
        case .notDetermined:
            manager.requestWhenInUseAuthorization()
        case .denied, .restricted:
            finish(success: false, error: "Location is off. Turn it on in Settings › Privacy › Location Services.")
        default:
            manager.requestLocation()
        }
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        Task { @MainActor in
            guard self.isUpdating else { return }
            switch manager.authorizationStatus {
            case .authorizedWhenInUse, .authorizedAlways: manager.requestLocation()
            case .denied, .restricted: self.finish(success: false, error: "Location access was denied.")
            default: break
            }
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let loc = locations.last else { return }
        Task { @MainActor in
            let settings = AppSettings.shared
            settings.latitude = loc.coordinate.latitude
            settings.longitude = loc.coordinate.longitude
            // Town name for display. Times don't need it, so don't wait.
            if let place = try? await CLGeocoder().reverseGeocodeLocation(loc).first {
                settings.placeName = place.locality ?? place.administrativeArea ?? place.country
            }
            self.finish(success: true, error: nil)
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        Task { @MainActor in
            self.finish(success: false, error: "Couldn't get your location. Try again.")
        }
    }

    private func finish(success: Bool, error: String?) {
        isUpdating = false
        errorMessage = error
        completion?(success)
        completion = nil
    }
}
