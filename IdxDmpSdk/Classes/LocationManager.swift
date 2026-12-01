import CoreLocation

extension CLAuthorizationStatus {
    var permissionName: String {
        switch self {
        case .notDetermined:
            return "notDetermined"
        case .restricted:
            return "restricted"
        case .denied:
            return "denied"
        case .authorizedAlways:
            return "authorizedAlways"
        case .authorizedWhenInUse:
            return "authorizedWhenInUse"
        @unknown default:
            return "unknown"
        }
    }
}

final class PendingGeoRequests {
    private var completions: [Int: (GeoGpsData?) -> Void] = [:]
    private var nextId = 0
    private(set) var latest: GeoGpsData?

    var isEmpty: Bool { completions.isEmpty }

    func add(_ completion: @escaping (GeoGpsData?) -> Void) -> Int {
        nextId += 1
        completions[nextId] = completion
        return nextId
    }

    func finish(_ id: Int, with data: GeoGpsData?) {
        completions.removeValue(forKey: id)?(data)
    }

    func finishAll(with data: GeoGpsData?) {
        if let data = data {
            latest = data
        }
        let finished = completions
        completions = [:]
        finished.keys.sorted().forEach { finished[$0]?(data) }
    }
}

class LocationManager: NSObject, CLLocationManagerDelegate {
    static let timeout: TimeInterval = 10

    private let localStorage = UserDefaults.standard
    private let locationManager = CLLocationManager()
    private let pending = PendingGeoRequests()
    private var handleAsk: ((String) -> Void)?
    private var shouldAsk: Bool = false
    
    static let shared = LocationManager()

    var latest: GeoGpsData? { pending.latest }
    
    private override init() {
        super.init()
        locationManager.delegate = self
    }
    
    private func getIsAsked() -> Bool {
        return localStorage.bool(forKey: "isAskedGeoPermissions")
    }
    
    private func setIsAsked(value: Bool) -> Void {
        localStorage.set(value, forKey: "isAskedGeoPermissions")
    }
    
    private func getPermission() -> CLAuthorizationStatus {
        let status: CLAuthorizationStatus
        if #available(iOS 14.0, *) {
            status = locationManager.authorizationStatus
        } else {
            status = CLLocationManager.authorizationStatus()
        }
        
        return status
    }
    
    private func handlePermissionResult(_ status: CLAuthorizationStatus) -> Void {
        if (status == .notDetermined || !shouldAsk || getIsAsked()) {
            return
        }
        
        setIsAsked(value: true)
        
        if (handleAsk != nil) {
            handleAsk!(status.permissionName)
        }
    }

    func getGeoGpsData(
        _ isEnabled: Bool,
        _ shouldAsk: Bool,
        handleAsk: @escaping (String) -> Void,
        completion: @escaping (GeoGpsData?) -> Void
    ) {
        self.handleAsk = handleAsk
        self.shouldAsk = shouldAsk
        
        let status: CLAuthorizationStatus = getPermission()

        if (!isEnabled || status == .denied || status == .restricted) {
            completion(nil)
            return
        }

        let id = pending.add(completion)
        DispatchQueue.main.asyncAfter(deadline: .now() + LocationManager.timeout) { [weak self] in
            self?.pending.finish(id, with: nil)
        }
        
        if status == .notDetermined && shouldAsk && !getIsAsked() {
            locationManager.requestWhenInUseAuthorization()
            return
        }

        locationManager.requestLocation()
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let location = locations.last else {
            pending.finishAll(with: nil)
            return
        }
        
        let data = GeoGpsData(
            latitude: location.coordinate.latitude,
            longitude: location.coordinate.longitude
        )
        pending.finishAll(with: data)
    }
    
    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        pending.finishAll(with: nil)
    }
    
    func locationManager(_ manager: CLLocationManager, didChangeAuthorization status: CLAuthorizationStatus) {
        handlePermissionResult(status)
        if status == .authorizedWhenInUse || status == .authorizedAlways {
            manager.requestLocation()
        } else {
            pending.finishAll(with: nil)
        }
    }
    
    @available(iOS 14.0, *)
    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        handlePermissionResult(status)
        if status == .authorizedWhenInUse || status == .authorizedAlways {
            manager.requestLocation()
        } else {
            pending.finishAll(with: nil)
        }
    }
}
