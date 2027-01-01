import Foundation

public enum Replay {
    /// Events in the `hours` up to and including `end`, oldest first.
    public static func window(_ events: [GeoEvent], end: Date, hours: Int = 72) -> [GeoEvent] {
        let length = Double(hours) * 3600
        return events
            .filter { let age = end.timeIntervalSince($0.time); return age >= 0 && age < length }
            .sorted { $0.time < $1.time }
    }

    /// `hours` buckets, oldest first; the last one is the hour ending at `end`.
    public static func hourlyCounts(_ events: [GeoEvent], end: Date, hours: Int = 72) -> [Int] {
        guard hours > 0 else { return [] }
        var counts = [Int](repeating: 0, count: hours)
        for event in window(events, end: end, hours: hours) {
            let bucket = Int(end.timeIntervalSince(event.time) / 3600)
            counts[hours - 1 - bucket] += 1
        }
        return counts
    }

    /// What is on the globe at `date`: events from the preceding `trailHours`, oldest first.
    public static func visible(_ events: [GeoEvent], at date: Date, trailHours: Int = 6) -> [GeoEvent] {
        window(events, end: date, hours: trailHours)
    }
}
