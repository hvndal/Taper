import Foundation

/// Cleans up where two feeds overlap or a saved feed has gone out of date.
public enum EventMerge {
    /// EONET and the National Hurricane Center both list Atlantic and Pacific storms.
    /// Drops the EONET copy of a storm that `preferred` already has: same name, within 1,500 km.
    public static func withoutDuplicateStorms(_ events: [GeoEvent], preferring preferred: [GeoEvent]) -> [GeoEvent] {
        let storms = preferred.compactMap { storm in
            storm.title.split(separator: " ").last.map { (name: $0.lowercased(), at: storm.coordinate) }
        }
        guard !storms.isEmpty else { return events }
        return events.filter { event in
            guard event.kind == .storm else { return true }
            let words = Set(event.title.lowercased().split(separator: " ").map(String.init))
            return !storms.contains { words.contains($0.name) && Geo.distanceKm($0.at, event.coordinate) < 1_500 }
        }
    }

    /// Weather alerts carry no expiry here, so a day-old copy is no longer shown as active.
    public static func current(_ alerts: [GeoEvent], fetchedAt: Date?, now: Date) -> [GeoEvent] {
        guard let fetchedAt, now.timeIntervalSince(fetchedAt) <= 86_400 else { return [] }
        return alerts
    }
}
