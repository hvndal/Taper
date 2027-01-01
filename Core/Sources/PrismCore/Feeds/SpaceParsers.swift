import Foundation

/// SWPC planetary K index: an array of objects with `time_tag` (UTC) and `Kp`.
public enum KpParser {
    public static func parse(_ data: Data) throws -> [KpReading] {
        let rows = try JSONValue.array(data)
        let readings = rows.compactMap { item -> KpReading? in
            guard let r = item as? [String: Any],
                  let time = FeedDate.iso(r["time_tag"] as? String),
                  let kp = JSONValue.double(r["Kp"]), kp >= 0, kp <= 9 else { return nil }
            return KpReading(time: time, kp: kp)
        }
        if readings.isEmpty && !rows.isEmpty { throw FeedParseError.noUsableRows }
        return readings.sorted { $0.time < $1.time }
    }
}

/// SWPC OVATION aurora grid: [longitude 0...359, latitude, probability].
public enum AuroraParser {
    public static func parse(_ data: Data) throws -> [AuroraCell] {
        let root = try JSONValue.object(data)
        guard let rows = root["coordinates"] as? [Any] else { throw FeedParseError.badFormat }
        var readable = 0
        let cells = rows.compactMap { item -> AuroraCell? in
            guard let a = item as? [Any], a.count >= 3,
                  let coordinate = Coordinates.make(latitude: JSONValue.double(a[1]), longitude: JSONValue.double(a[0])),
                  let p = JSONValue.double(a[2]), p >= 0, p <= 100 else { return nil }
            readable += 1
            guard p >= 5 else { return nil }
            return AuroraCell(coordinate: coordinate, probability: Int(p.rounded()))
        }
        if readable == 0 && !rows.isEmpty { throw FeedParseError.noUsableRows }
        return cells
    }
}

/// CelesTrak OMM mean elements in CSV.
public enum OMMParser {
    public static func parse(_ data: Data) throws -> [OrbitalElements] {
        let names = ["OBJECT_NAME", "EPOCH", "MEAN_MOTION", "ECCENTRICITY", "INCLINATION",
                     "RA_OF_ASC_NODE", "ARG_OF_PERICENTER", "MEAN_ANOMALY", "NORAD_CAT_ID"]
        let (columns, rows) = try CSV.table(data, required: names)
        let index = names.map { columns[$0]! }
        let needed = index.max()!
        let elements = rows.compactMap { row -> OrbitalElements? in
            let f = CSV.fields(row)
            guard f.count > needed else { return nil }
            let v = index.map { f[$0].trimmingCharacters(in: .whitespaces) }
            guard !v[0].isEmpty, let epoch = FeedDate.iso(v[1]),
                  let motion = Double(v[2]), motion > 0, motion.isFinite,
                  let ecc = Double(v[3]), ecc >= 0, ecc < 1,
                  let inc = Double(v[4]), inc.isFinite,
                  let raan = Double(v[5]), raan.isFinite,
                  let argp = Double(v[6]), argp.isFinite,
                  let anomaly = Double(v[7]), anomaly.isFinite,
                  let id = Int(v[8]) else { return nil }
            return OrbitalElements(id: id, name: v[0], epoch: epoch, meanMotion: motion, eccentricity: ecc,
                                   inclination: inc, raan: raan, argumentOfPericenter: argp, meanAnomaly: anomaly)
        }
        if elements.isEmpty && !rows.isEmpty { throw FeedParseError.noUsableRows }
        return elements
    }
}
