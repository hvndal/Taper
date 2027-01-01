import Foundation

public enum Payload: Codable, Sendable {
    case events([GeoEvent])
    case kp([KpReading])
    case aurora([AuroraCell])
    case orbits([OrbitalElements])
}

/// The last good data from one source.
public struct Snapshot: Codable, Sendable {
    public var source: SourceID
    public var payload: Payload
    public var fetchedAt: Date
    public var etag: String?
    public var lastModified: String?

    public init(source: SourceID, payload: Payload, fetchedAt: Date, etag: String? = nil, lastModified: String? = nil) {
        self.source = source
        self.payload = payload
        self.fetchedAt = fetchedAt
        self.etag = etag
        self.lastModified = lastModified
    }
}

public enum SourceHealth: String, Codable, Sendable {
    /// No data has been fetched.
    case never
    /// Up to date.
    case fresh
    /// Showing saved data because the source could not be reached.
    case stale
    /// The source answered with an error or unusable data, or there is nothing saved to show.
    case failing
}

public struct SourceStatus: Sendable, Identifiable {
    public var id: SourceID
    public var health: SourceHealth
    public var fetchedAt: Date?
    public var message: String?

    public init(id: SourceID, health: SourceHealth, fetchedAt: Date? = nil, message: String? = nil) {
        self.id = id
        self.health = health
        self.fetchedAt = fetchedAt
        self.message = message
    }
}
