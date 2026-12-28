import CoreLocation
import Foundation

/// Cross-platform CoreLocation wrapper for iOS and macOS.
@MainActor
public final class LocationManager: NSObject, ObservableObject, CLLocationManagerDelegate {
    @Published public private(set) var userLocation: CLLocation?
    @Published public private(set) var authorizationStatus: CLAuthorizationStatus

    private let manager: CLLocationManager

    public override init() {
        let mgr = CLLocationManager()
        self.manager = mgr
        self.authorizationStatus = mgr.authorizationStatus
        super.init()
        mgr.delegate = self
        mgr.desiredAccuracy = kCLLocationAccuracyBest
        mgr.distanceFilter = 10
    }

    public var isPermissionDenied: Bool {
        authorizationStatus == .denied || authorizationStatus == .restricted
    }

    /// Requests location permission and begins updating location when authorized.
    public func requestPermissionAndStart() {
        switch manager.authorizationStatus {
        case .notDetermined:
            manager.requestWhenInUseAuthorization()
        case .authorizedAlways:
            manager.startUpdatingLocation()
            manager.requestLocation()
        #if os(iOS)
        case .authorizedWhenInUse:
            manager.startUpdatingLocation()
            manager.requestLocation()
        #endif
        default:
            break
        }
    }

    public var isAuthorized: Bool {
        switch authorizationStatus {
        case .authorizedAlways:
            return true
        #if os(iOS)
        case .authorizedWhenInUse:
            return true
        #endif
        default:
            return false
        }
    }

    // MARK: - CLLocationManagerDelegate

    nonisolated public func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        Task { @MainActor in
            self.authorizationStatus = status
            if self.isAuthorized {
                self.manager.startUpdatingLocation()
            }
        }
    }

    nonisolated public func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        // Pick the most accurate valid fix from this batch.
        let valid = locations.filter { $0.horizontalAccuracy >= 0 }
        guard let best = valid.min(by: { $0.horizontalAccuracy < $1.horizontalAccuracy }) ?? locations.last else {
            return
        }
        Task { @MainActor in
            self.userLocation = best
        }
    }

    nonisolated public func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        // Non-fatal: map remains centered on Hong Kong if location is unavailable.
    }
}
