import Foundation

/// National Weather Service active alerts. Alerts that only name forecast zones
/// (null geometry) have no position and are skipped.
public enum NWSParser {
    public static func parse(_ data: Data) throws -> [GeoEvent] {
        let root = try JSONValue.object(data)
        guard let features = root["features"] as? [Any] else { throw FeedParseError.badFormat }
        var readable = 0
        let events = features.compactMap { item -> GeoEvent? in
            guard let f = item as? [String: Any],
                  let p = f["properties"] as? [String: Any],
                  let id = JSONValue.string(p["id"]) ?? JSONValue.string(f["id"]),
                  let name = JSONValue.string(p["event"]),
                  let time = FeedDate.iso(p["sent"] as? String) ?? FeedDate.iso(p["effective"] as? String)
            else { return nil }
            readable += 1
            if (p["messageType"] as? String) == "Cancel" { return nil }
            guard let g = f["geometry"] as? [String: Any], let type = g["type"] as? String,
                  let coordinate = Coordinates.center(ofGeometry: type, coordinates: g["coordinates"]) else { return nil }
            let area = JSONValue.string(p["areaDesc"])
            let link = JSONValue.string(p["@id"]) ?? JSONValue.string(f["id"])
            return GeoEvent(
                id: id, source: .nws, kind: .alert,
                title: area.map { "\(name): \($0)" } ?? name,
                coordinate: coordinate, time: time,
                severity: JSONValue.string(p["severity"]),
                url: link.flatMap { URL(string: $0) })
        }
        if readable == 0 && !features.isEmpty { throw FeedParseError.noUsableRows }
        return events
    }
}
