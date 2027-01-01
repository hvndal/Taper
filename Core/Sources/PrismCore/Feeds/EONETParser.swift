import Foundation

/// NASA EONET v3 events. Each event is placed at its latest geometry.
public enum EONETParser {
    public static func parse(_ data: Data) throws -> [GeoEvent] {
        let root = try JSONValue.object(data)
        guard let rows = root["events"] as? [Any] else { throw FeedParseError.badFormat }
        var readable = 0
        let events = rows.compactMap { item -> GeoEvent? in
            guard let e = item as? [String: Any],
                  let id = JSONValue.string(e["id"]),
                  let title = JSONValue.string(e["title"]),
                  let geometry = e["geometry"] as? [Any] else { return nil }

            let places = geometry.compactMap { entry -> (Date, Coordinate, Double?, String?)? in
                guard let g = entry as? [String: Any],
                      let date = FeedDate.iso(g["date"] as? String),
                      let type = g["type"] as? String,
                      let coordinate = Coordinates.center(ofGeometry: type, coordinates: g["coordinates"]) else { return nil }
                return (date, coordinate, JSONValue.double(g["magnitudeValue"]), g["magnitudeUnit"] as? String)
            }
            guard let latest = places.max(by: { $0.0 < $1.0 }) else { return nil }
            readable += 1

            let category = ((e["categories"] as? [Any])?.first as? [String: Any])?["id"] as? String
            // Earthquakes come from USGS; keeping these would double them.
            if category == "earthquakes" { return nil }
            var kind = Self.kind(category)
            // Planned burns are published as wildfires but are not wildfires.
            if kind == .wildfire && (title.hasPrefix("Prescribed Fire") || title.hasPrefix("RX ")) { kind = .other }

            let source = ((e["sources"] as? [Any])?.first as? [String: Any])?["url"] as? String
            let link = source ?? (e["link"] as? String)
            return GeoEvent(
                id: id, source: .eonet, kind: kind, title: title, coordinate: latest.1, time: latest.0,
                acres: latest.3 == "acres" ? latest.2 : nil,
                windKnots: latest.3 == "kts" ? latest.2 : nil,
                url: link.flatMap { URL(string: $0) })
        }
        if readable == 0 && !rows.isEmpty { throw FeedParseError.noUsableRows }
        return events
    }

    private static func kind(_ category: String?) -> EventKind {
        switch category {
        case "wildfires": .wildfire
        case "volcanoes": .volcano
        case "severeStorms": .storm
        case "seaLakeIce": .ice
        case "floods": .flood
        case "drought": .drought
        default: .other
        }
    }
}
