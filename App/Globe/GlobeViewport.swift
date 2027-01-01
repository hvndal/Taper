import MapKit
import PrismCore

/// Turns the map camera into the lat/lon box used to filter lists.
enum GlobeViewport {
    /// Above this camera distance (metres) MapKit's region is meaningless, so the visible hemisphere is used.
    static let hemisphereDistance: CLLocationDistance = 9_000_000

    static func viewport(center: CLLocationCoordinate2D, span: MKCoordinateSpan, distance: CLLocationDistance) -> Viewport {
        guard CLLocationCoordinate2DIsValid(center) else { return .world }
        let middle = Coordinate(latitude: center.latitude, longitude: center.longitude)
        let usable = span.latitudeDelta.isFinite && span.longitudeDelta.isFinite
            && span.latitudeDelta > 0 && span.longitudeDelta > 0
            && span.latitudeDelta < 70 && span.longitudeDelta < 100
        if distance < hemisphereDistance, usable {
            return Viewport(center: middle, latitudeSpan: span.latitudeDelta, longitudeSpan: span.longitudeDelta)
        }
        // About 75 degrees either side of the centre; near the poles every longitude is in sight.
        let polar = abs(center.latitude) > 55
        return Viewport(center: middle, latitudeSpan: 150, longitudeSpan: polar ? 360 : 150)
    }
}
