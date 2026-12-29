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
        // Battery-friendly idle accuracy; upgrades automatically during active `導航`
        mgr.desiredAccuracy = kCLLocationAccuracyHundredMeters
        mgr.distanceFilter = 25
    }

    public var isAlwaysAuthorized: Bool {
        authorizationStatus == .authorizedAlways
    }

    public var needsAlwaysUpgradeForBackgroundNav: Bool {
        #if os(iOS)
        return authorizationStatus == .authorizedWhenInUse
        #else
        return false
        #endif
    }

    /// Escalates from When-In-Use to Always location on iOS so voice navigation and
    /// alighting alerts keep working reliably while the screen is locked.
    public func requestAlwaysAuthorizationForNavigation() {
        #if os(iOS)
        switch manager.authorizationStatus {
        case .authorizedWhenInUse:
            manager.requestAlwaysAuthorization()
        case .notDetermined:
            manager.requestWhenInUseAuthorization()
        default:
            break
        }
        #endif
    }

    /// Toggles high-precision background GPS during active turn-by-turn transit navigation (`導航`).
    public func setNavigationMode(_ active: Bool) {
        if active {
            manager.desiredAccuracy = kCLLocationAccuracyBestForNavigation
            manager.distanceFilter = 10
            #if os(iOS)
            manager.allowsBackgroundLocationUpdates = true
            manager.pausesLocationUpdatesAutomatically = false
            requestAlwaysAuthorizationForNavigation()
            #endif
            if isAuthorized {
                manager.startUpdatingLocation()
            }
        } else {
            manager.desiredAccuracy = kCLLocationAccuracyHundredMeters
            manager.distanceFilter = 25
            #if os(iOS)
            manager.allowsBackgroundLocationUpdates = false
            manager.pausesLocationUpdatesAutomatically = true
            #endif
        }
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
        // Drop stale cached fixes (>60s old) and pick the freshest accurate fix in this batch.
        let now = Date()
        let fresh = locations.filter { $0.horizontalAccuracy >= 0 && abs($0.timestamp.timeIntervalSince(now)) <= 60 }
        guard let best = fresh.sorted(by: { lhs, rhs in
            if abs(lhs.timestamp.timeIntervalSince(rhs.timestamp)) > 10 {
                return lhs.timestamp > rhs.timestamp
            }
            return lhs.horizontalAccuracy < rhs.horizontalAccuracy
        }).first else {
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
