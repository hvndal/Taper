import Foundation

public struct EventFilter: Codable, Equatable, Sendable {
    public var kinds: Set<EventKind>
    /// Applies to earthquakes only.
    public var minimumMagnitude: Double
    /// Does not apply to events the source still lists as open (everything but quakes and heat).
    public var maxAgeDays: Int

    public init(kinds: Set<EventKind> = Set(EventKind.allCases), minimumMagnitude: Double = 4.5, maxAgeDays: Int = 7) {
        self.kinds = kinds
        self.minimumMagnitude = minimumMagnitude
        self.maxAgeDays = maxAgeDays
    }

    public static let `default` = EventFilter()

    /// Keeps the input order.
    public func apply(_ events: [GeoEvent], now: Date) -> [GeoEvent] {
        let oldest = now.addingTimeInterval(-Double(maxAgeDays) * 86_400)
        return events.filter { event in
            guard kinds.contains(event.kind) else { return false }
            if event.kind == .quake, (event.magnitude ?? 0) < minimumMagnitude { return false }
            switch event.kind {
            case .volcano, .wildfire, .flood, .drought, .ice, .storm, .alert: return true
            default: return event.time >= oldest
            }
        }
    }
}
