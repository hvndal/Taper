import Foundation

/// The visible part of the globe. Spans are full widths in degrees.
public struct Viewport: Equatable, Sendable {
    public var center: Coordinate
    public var latitudeSpan: Double
    public var longitudeSpan: Double

    public init(center: Coordinate, latitudeSpan: Double, longitudeSpan: Double) {
        self.center = center
        self.latitudeSpan = latitudeSpan
        self.longitudeSpan = longitudeSpan
    }

    public static let world = Viewport(center: Coordinate(latitude: 0, longitude: 0),
                                       latitudeSpan: 180, longitudeSpan: 360)

    /// Safe across the antimeridian.
    public func contains(_ c: Coordinate) -> Bool {
        let latitudeOK = latitudeSpan >= 180 || abs(c.latitude - center.latitude) <= latitudeSpan / 2
        let longitudeOK = longitudeSpan >= 360
            || abs(Geo.normalizeLongitude(c.longitude - center.longitude)) <= longitudeSpan / 2
        return latitudeOK && longitudeOK
    }
}
