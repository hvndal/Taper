import Foundation

/// USGS GeoJSON earthquake summary.
public enum USGSParser {
    public static func parse(_ data: Data) throws -> [GeoEvent] {
        let root = try JSONValue.object(data)
        guard let features = root["features"] as? [Any] else { throw FeedParseError.badFormat }
        var readable = 0
        let events = features.compactMap { item -> GeoEvent? in
            guard let f = item as? [String: Any],
                  let id = JSONValue.string(f["id"]),
                  let p = f["properties"] as? [String: Any],
                  let g = f["geometry"] as? [String: Any],
                  let c = g["coordinates"] as? [Any], c.count >= 2,
                  let coordinate = Coordinates.make(latitude: JSONValue.double(c[1]), longitude: JSONValue.double(c[0])),
                  let ms = JSONValue.double(p["time"]) else { return nil }
            readable += 1
            // The feed also lists quarry blasts and the like.
            if let type = JSONValue.string(p["type"]), type != "earthquake" { return nil }
            let tsunami = JSONValue.double(p["tsunami"]).map { $0 != 0 }
            let status = JSONValue.string(p["status"])
            return GeoEvent(
                id: id, source: .usgs, kind: .quake,
                title: JSONValue.string(p["place"]) ?? JSONValue.string(p["title"]) ?? "Earthquake",
                coordinate: coordinate,
                time: Date(timeIntervalSince1970: ms / 1000),
                magnitude: JSONValue.double(p["mag"]),
                depthKm: c.count > 2 ? JSONValue.double(c[2]) : nil,
                feltReports: JSONValue.double(p["felt"]).flatMap { Int(exactly: $0.rounded()) },
                tsunami: tsunami,
                reviewed: status.map { $0 == "reviewed" },
                url: JSONValue.string(p["url"]).flatMap { URL(string: $0) })
        }
        if readable == 0 && !features.isEmpty { throw FeedParseError.noUsableRows }
        return events
    }
}
