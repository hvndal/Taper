import Foundation

/// Approximate satellite positions: two-body motion plus J2 secular drift of the node and perigee.
/// No drag, so error grows with the age of the elements. Latitude is geocentric and altitude is
/// measured above the equatorial radius (within about 0.2 degrees and 22 km of geodetic values).
public enum Orbit {
    static let mu = 398_600.4418          // km^3/s^2
    static let earthRadius = 6378.137     // km
    static let j2 = 1.08262668e-3

    public static func position(of elements: OrbitalElements, at date: Date) -> SatellitePosition {
        let n = elements.meanMotion * 2 * .pi / 86_400
        guard n > 0 else {
            return SatellitePosition(id: elements.id, name: elements.name,
                                     coordinate: Coordinate(latitude: 0, longitude: 0), altitudeKm: 0)
        }
        let a = cbrt(mu / (n * n))
        let e = min(max(elements.eccentricity, 0), 0.99)
        let i = elements.inclination * .pi / 180
        let t = date.timeIntervalSince(elements.epoch)

        let p = a * (1 - e * e)
        let k = 1.5 * j2 * pow(earthRadius / p, 2) * n
        let raan = elements.raan * .pi / 180 - k * cos(i) * t
        let argp = elements.argumentOfPericenter * .pi / 180 + k * (2 - 2.5 * pow(sin(i), 2)) * t
        // The published mean motion already includes the J2 effect on mean anomaly.
        let meanAnomaly = (elements.meanAnomaly * .pi / 180 + n * t).truncatingRemainder(dividingBy: 2 * .pi)

        var eccentric = e < 0.8 ? meanAnomaly : .pi
        for _ in 0..<20 {
            let delta = (eccentric - e * sin(eccentric) - meanAnomaly) / (1 - e * cos(eccentric))
            eccentric -= delta
            if abs(delta) < 1e-10 { break }
        }
        let trueAnomaly = atan2(sqrt(1 - e * e) * sin(eccentric), cos(eccentric) - e)
        let r = a * (1 - e * cos(eccentric))
        let u = argp + trueAnomaly

        let x = r * (cos(raan) * cos(u) - sin(raan) * sin(u) * cos(i))
        let y = r * (sin(raan) * cos(u) + cos(raan) * sin(u) * cos(i))
        let z = r * sin(u) * sin(i)

        let latitude = asin(max(-1, min(1, z / r))) * 180 / .pi
        let longitude = Geo.normalizeLongitude(atan2(y, x) * 180 / .pi - gmstDegrees(date))
        return SatellitePosition(id: elements.id, name: elements.name,
                                 coordinate: Coordinate(latitude: latitude, longitude: longitude),
                                 altitudeKm: r - earthRadius)
    }

    /// Sub-satellite points from `from` to `from + minutes`, one every `step` minutes.
    public static func groundTrack(of elements: OrbitalElements, from: Date,
                                   minutes: Double = 90, step: Double = 1) -> [Coordinate] {
        guard step > 0, minutes >= 0 else { return [] }
        return stride(from: 0, through: minutes, by: step).map {
            position(of: elements, at: from.addingTimeInterval($0 * 60)).coordinate
        }
    }

    /// Greenwich mean sidereal time (UTC taken as UT1).
    static func gmstDegrees(_ date: Date) -> Double {
        let days = date.timeIntervalSince1970 / 86_400 + 2_440_587.5 - 2_451_545.0
        let value = (280.46061837 + 360.98564736629 * days).truncatingRemainder(dividingBy: 360)
        return value < 0 ? value + 360 : value
    }
}
