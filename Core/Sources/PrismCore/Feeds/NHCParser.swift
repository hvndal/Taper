import Foundation

/// National Hurricane Center CurrentStorms.json. An empty list is normal out of season.
public enum NHCParser {
    public static func parse(_ data: Data) throws -> [GeoEvent] {
        let root = try JSONValue.object(data)
        guard let storms = root["activeStorms"] as? [Any] else { throw FeedParseError.badFormat }
        let events = storms.compactMap { item -> GeoEvent? in
            guard let s = item as? [String: Any],
                  let id = JSONValue.string(s["id"]),
                  let name = JSONValue.string(s["name"]),
                  let coordinate = Coordinates.make(
                    latitude: JSONValue.double(s["latitudeNumeric"]) ?? hemisphere(s["latitude"]),
                    longitude: JSONValue.double(s["longitudeNumeric"]) ?? hemisphere(s["longitude"])),
                  let time = FeedDate.iso(s["lastUpdate"] as? String) else { return nil }
            let advisory = (s["publicAdvisory"] as? [String: Any])?["url"] as? String
            return GeoEvent(
                id: id, source: .nhc, kind: .storm,
                title: "\(label(s["classification"] as? String)) \(name)",
                coordinate: coordinate, time: time,
                windKnots: JSONValue.double(s["intensity"]),
                url: advisory.flatMap { URL(string: $0) })
        }
        if events.isEmpty && !storms.isEmpty { throw FeedParseError.noUsableRows }
        return events
    }

    /// "25.3N" or "71.0W".
    private static func hemisphere(_ value: Any?) -> Double? {
        guard let text = JSONValue.string(value), let last = text.last,
              let number = Double(text.dropLast()) else { return nil }
        switch last {
        case "N", "E": return number
        case "S", "W": return -number
        default: return nil
        }
    }

    private static func label(_ code: String?) -> String {
        switch code {
        case "HU": "Hurricane"
        case "TS": "Tropical Storm"
        case "TD": "Tropical Depression"
        case "STS": "Subtropical Storm"
        case "STD": "Subtropical Depression"
        case "PTC": "Post-Tropical Cyclone"
        case "TY": "Typhoon"
        default: "Storm"
        }
    }
}
