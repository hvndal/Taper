import Foundation

public struct Coordinate: Codable, Hashable, Sendable {
    public var latitude: Double
    public var longitude: Double
    public init(latitude: Double, longitude: Double) {
        self.latitude = latitude
        self.longitude = longitude
    }
}

public enum SourceID: String, Codable, CaseIterable, Sendable {
    case usgs, eonet, firms, nhc, nws, gdacs, swpcKp, swpcAurora, celestrak
}

public enum EventKind: String, Codable, CaseIterable, Sendable {
    case quake, volcano, wildfire, storm, ice, alert, heat, flood, drought, other
}

/// One thing that happened, from any source. Units are fixed: km, magnitude, acres, knots.
public struct GeoEvent: Codable, Hashable, Identifiable, Sendable {
    public var id: String
    public var source: SourceID
    public var kind: EventKind
    public var title: String
    public var coordinate: Coordinate
    public var time: Date
    public var magnitude: Double?
    public var depthKm: Double?
    public var feltReports: Int?
    public var tsunami: Bool?
    public var reviewed: Bool?
    public var acres: Double?
    public var windKnots: Double?
    /// GDACS "Green"/"Orange"/"Red" or NWS severity.
    public var severity: String?
    public var url: URL?

    public init(id: String, source: SourceID, kind: EventKind, title: String, coordinate: Coordinate, time: Date,
                magnitude: Double? = nil, depthKm: Double? = nil, feltReports: Int? = nil, tsunami: Bool? = nil,
                reviewed: Bool? = nil, acres: Double? = nil, windKnots: Double? = nil, severity: String? = nil,
                url: URL? = nil) {
        self.id = id
        self.source = source
        self.kind = kind
        self.title = title
        self.coordinate = coordinate
        self.time = time
        self.magnitude = magnitude
        self.depthKm = depthKm
        self.feltReports = feltReports
        self.tsunami = tsunami
        self.reviewed = reviewed
        self.acres = acres
        self.windKnots = windKnots
        self.severity = severity
        self.url = url
    }

    /// Magnitude 6.0 and above. The only thing that earns the signal color.
    public var isStrong: Bool { (magnitude ?? 0) >= 6.0 }
}

public struct KpReading: Codable, Hashable, Sendable {
    public var time: Date
    public var kp: Double
    public init(time: Date, kp: Double) { self.time = time; self.kp = kp }
}

public struct AuroraCell: Codable, Hashable, Sendable {
    public var coordinate: Coordinate
    /// 0...100 probability.
    public var probability: Int
    public init(coordinate: Coordinate, probability: Int) {
        self.coordinate = coordinate
        self.probability = probability
    }
}

/// CCSDS OMM mean elements, as published by CelesTrak in CSV. Angles in degrees, mean motion in rev/day.
public struct OrbitalElements: Codable, Hashable, Sendable, Identifiable {
    public var id: Int
    public var name: String
    public var epoch: Date
    public var meanMotion: Double
    public var eccentricity: Double
    public var inclination: Double
    public var raan: Double
    public var argumentOfPericenter: Double
    public var meanAnomaly: Double
    public init(id: Int, name: String, epoch: Date, meanMotion: Double, eccentricity: Double,
                inclination: Double, raan: Double, argumentOfPericenter: Double, meanAnomaly: Double) {
        self.id = id; self.name = name; self.epoch = epoch; self.meanMotion = meanMotion
        self.eccentricity = eccentricity; self.inclination = inclination; self.raan = raan
        self.argumentOfPericenter = argumentOfPericenter; self.meanAnomaly = meanAnomaly
    }
}

public struct SatellitePosition: Hashable, Sendable, Identifiable {
    public var id: Int
    public var name: String
    public var coordinate: Coordinate
    public var altitudeKm: Double
    public init(id: Int, name: String, coordinate: Coordinate, altitudeKm: Double) {
        self.id = id; self.name = name; self.coordinate = coordinate; self.altitudeKm = altitudeKm
    }
}

/// A strait or canal built into the app.
public struct Chokepoint: Codable, Hashable, Sendable, Identifiable {
    public var id: String
    public var name: String
    public var connects: String
    public var coordinate: Coordinate
    /// Published facts shown as label/value rows. Empty if none were verified.
    public var facts: [Fact]
    /// Asset catalog image name, if any.
    public var image: String?
    public struct Fact: Codable, Hashable, Sendable {
        public var label: String
        public var value: String
        public init(_ label: String, _ value: String) { self.label = label; self.value = value }
    }
    public init(id: String, name: String, connects: String, coordinate: Coordinate, facts: [Fact] = [], image: String? = nil) {
        self.id = id; self.name = name; self.connects = connects; self.coordinate = coordinate
        self.facts = facts; self.image = image
    }
}

public struct WatchPlace: Codable, Hashable, Identifiable, Sendable {
    public var id: UUID
    public var name: String
    public var coordinate: Coordinate
    public var radiusKm: Double
    public var image: String?
    public init(id: UUID = UUID(), name: String, coordinate: Coordinate, radiusKm: Double = 300, image: String? = nil) {
        self.id = id; self.name = name; self.coordinate = coordinate; self.radiusKm = radiusKm; self.image = image
    }
}
