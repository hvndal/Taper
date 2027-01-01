import Foundation

/// Watched places. Only earthquakes are measured by distance.
public enum Watch {
    public struct Status: Equatable, Sendable {
        /// Closest earthquake, inside the radius or not.
        public var nearest: GeoEvent?
        public var nearestKm: Double?
        /// Earthquakes within the place's radius, newest first.
        public var inside: [GeoEvent]

        public init(nearest: GeoEvent? = nil, nearestKm: Double? = nil, inside: [GeoEvent] = []) {
            self.nearest = nearest
            self.nearestKm = nearestKm
            self.inside = inside
        }
    }

    public static func status(for place: WatchPlace, events: [GeoEvent]) -> Status {
        var status = Status()
        for event in events where event.kind == .quake {
            let km = Geo.distanceKm(place.coordinate, event.coordinate)
            if km < status.nearestKm ?? .infinity {
                status.nearest = event
                status.nearestKm = km
            }
            if km <= place.radiusKm { status.inside.append(event) }
        }
        status.inside.sort { $0.time > $1.time }
        return status
    }

    /// Earthquakes inside a place's radius whose id is not in `seen`.
    public static func newMatches(places: [WatchPlace], events: [GeoEvent],
                                  seen: Set<String>) -> [(WatchPlace, GeoEvent)] {
        places.flatMap { place in
            status(for: place, events: events).inside
                .filter { !seen.contains($0.id) }
                .map { (place, $0) }
        }
    }
}
