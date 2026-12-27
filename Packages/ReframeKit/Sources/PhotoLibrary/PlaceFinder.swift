import CoreLocation
import ReframeCore

/// Follows where the phone is while the camera is open.
public struct PlaceFinder: PlaceSource {
    public init() {}

    public func places() -> AsyncStream<PlaceNews> {
        AsyncStream(bufferingPolicy: .bufferingNewest(1)) { continuation in
            let work = Task {
                // Asks for access the first time, and keeps it as long as this runs.
                let session = CLServiceSession(authorization: .whenInUse)
                defer { session.invalidate() }
                do {
                    for try await update in CLLocationUpdate.liveUpdates() {
                        if update.authorizationDenied || update.authorizationDeniedGlobally
                            || update.authorizationRestricted
                        {
                            continuation.yield(.refused)
                            break
                        }
                        if update.locationUnavailable {
                            continuation.yield(.lost)
                        } else if let location = update.location, update.stationary || Self.isFresh(location),
                            let place = PhotoPlace(location)
                        {
                            continuation.yield(.here(place))
                        }
                    }
                } catch {
                    // Without a place the photo is still a photo.
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in work.cancel() }
        }
    }
}

extension PlaceFinder {
    /// The first news can be about where the phone was when somebody last asked. Without the exact location, news are
    /// rare and about a whole area anyway.
    private static func isFresh(_ location: CLLocation) -> Bool {
        location.timestamp.timeIntervalSinceNow > -60 || location.horizontalAccuracy > 1_000
    }
}

extension PhotoPlace {
    init?(_ location: CLLocation) {
        guard location.horizontalAccuracy >= 0 else { return nil }
        self.init(
            latitude: location.coordinate.latitude,
            longitude: location.coordinate.longitude,
            altitude: location.verticalAccuracy > 0 ? location.altitude : nil,
            accuracy: location.horizontalAccuracy
        )
    }

    /// For the photo library.
    var location: CLLocation {
        CLLocation(
            coordinate: CLLocationCoordinate2D(latitude: latitude, longitude: longitude),
            altitude: altitude ?? 0,
            horizontalAccuracy: accuracy,
            verticalAccuracy: altitude == nil ? -1 : accuracy,
            timestamp: .now
        )
    }
}
