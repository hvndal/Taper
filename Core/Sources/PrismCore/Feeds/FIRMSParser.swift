import Foundation

/// NASA FIRMS VIIRS active fire CSV. Detections are heat, not confirmed fires.
public enum FIRMSParser {
    /// Keeps the `limit` detections with the highest fire radiative power, strongest first.
    public static func parse(_ data: Data, limit: Int = 1500) throws -> [GeoEvent] {
        let (columns, rows) = try CSV.table(data, required: ["latitude", "longitude", "acq_date", "acq_time", "frp"])
        let latitude = columns["latitude"]!, longitude = columns["longitude"]!
        let date = columns["acq_date"]!, time = columns["acq_time"]!, frp = columns["frp"]!
        let satellite = columns["satellite"]
        let needed = max(latitude, longitude, date, time, frp)

        var found: [(frp: Double, coordinate: Coordinate, date: String, time: Int, satellite: String)] = []
        found.reserveCapacity(rows.count)
        for row in rows {
            let f = CSV.fields(row)
            guard f.count > needed,
                  let power = Double(f[frp]), power.isFinite,
                  let coordinate = Coordinates.make(latitude: Double(f[latitude]), longitude: Double(f[longitude])),
                  let clock = Int(f[time]), clock >= 0, clock / 100 < 24, clock % 100 < 60 else { continue }
            found.append((power, coordinate, f[date], clock, satellite.flatMap { f.count > $0 ? f[$0] : nil } ?? ""))
        }
        if found.isEmpty && !rows.isEmpty { throw FeedParseError.noUsableRows }
        found.sort { $0.frp > $1.frp }

        var events: [GeoEvent] = []
        var seen = Set<String>()
        for d in found {
            if events.count >= limit { break }
            let ymd = d.date.split(separator: "-").compactMap { Int($0) }
            guard ymd.count == 3, let when = FeedDate.make(ymd[0], ymd[1], ymd[2], d.time / 100, d.time % 100, 0) else { continue }
            let id = "firms-\(d.satellite)-\(d.date)-\(d.time)-\(d.coordinate.latitude),\(d.coordinate.longitude)"
            guard seen.insert(id).inserted else { continue }
            events.append(GeoEvent(id: id, source: .firms, kind: .heat, title: "Heat detection",
                                   coordinate: d.coordinate, time: when))
        }
        if events.isEmpty && !found.isEmpty && limit > 0 { throw FeedParseError.noUsableRows }
        return events
    }
}
