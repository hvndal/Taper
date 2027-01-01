import Foundation

/// Why a feed body could not be used.
public enum FeedParseError: Error, Equatable, Sendable {
    /// The body is not the document the feed publishes.
    case badFormat
    /// The document has rows but none of them could be read.
    case noUsableRows
}

enum JSONValue {
    static func object(_ data: Data) throws -> [String: Any] {
        guard let o = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else { throw FeedParseError.badFormat }
        return o
    }

    static func array(_ data: Data) throws -> [Any] {
        guard let a = (try? JSONSerialization.jsonObject(with: data)) as? [Any] else { throw FeedParseError.badFormat }
        return a
    }

    /// A finite number from a JSON number or numeric string.
    static func double(_ value: Any?) -> Double? {
        let result: Double?
        if let d = value as? Double { result = d }
        else if let i = value as? Int { result = Double(i) }
        else if let n = value as? NSNumber { result = n.doubleValue }
        else if let s = value as? String { result = Double(s.trimmingCharacters(in: .whitespaces)) }
        else { result = nil }
        guard let r = result, r.isFinite else { return nil }
        return r
    }

    static func string(_ value: Any?) -> String? {
        guard let s = (value as? String)?.trimmingCharacters(in: .whitespacesAndNewlines), !s.isEmpty else { return nil }
        return s
    }
}

enum Coordinates {
    /// Validates a position and wraps longitude into -180...180.
    static func make(latitude: Double?, longitude: Double?) -> Coordinate? {
        guard let lat = latitude, var lon = longitude, lat.isFinite, lon.isFinite,
              lat >= -90, lat <= 90, lon >= -360, lon <= 360 else { return nil }
        if lon > 180 { lon -= 360 }
        if lon < -180 { lon += 360 }
        return Coordinate(latitude: lat, longitude: lon)
    }

    /// Mean of the vertices of GeoJSON rings ([[lon, lat], ...]); safe across the antimeridian.
    static func center(ofRings rings: [[Any]]) -> Coordinate? {
        var latSum = 0.0, x = 0.0, y = 0.0, n = 0
        for ring in rings {
            var points = ring.compactMap { p -> Coordinate? in
                guard let a = p as? [Any], a.count >= 2 else { return nil }
                return make(latitude: JSONValue.double(a[1]), longitude: JSONValue.double(a[0]))
            }
            // A closed ring repeats its first vertex.
            if points.count > 1, points.first == points.last { points.removeLast() }
            for c in points {
                latSum += c.latitude
                x += cos(c.longitude * .pi / 180)
                y += sin(c.longitude * .pi / 180)
                n += 1
            }
        }
        guard n > 0 else { return nil }
        return make(latitude: latSum / Double(n), longitude: atan2(y, x) * 180 / .pi)
    }

    /// Center of a GeoJSON geometry object (Point, Polygon or MultiPolygon).
    static func center(ofGeometry type: String, coordinates: Any?) -> Coordinate? {
        guard let array = coordinates as? [Any] else { return nil }
        switch type {
        case "Point":
            guard array.count >= 2 else { return nil }
            return make(latitude: JSONValue.double(array[1]), longitude: JSONValue.double(array[0]))
        case "Polygon":
            guard let outer = array.first as? [Any] else { return nil }
            return center(ofRings: [outer])
        case "MultiPolygon":
            return center(ofRings: array.compactMap { ($0 as? [Any])?.first as? [Any] })
        default:
            return nil
        }
    }
}

/// Small date readers for the formats the feeds use. Times without a zone are UTC.
enum FeedDate {
    static func make(_ year: Int, _ month: Int, _ day: Int, _ hour: Int, _ minute: Int, _ second: Double) -> Date? {
        guard (1...9999).contains(year), (1...12).contains(month), (1...31).contains(day),
              (0...23).contains(hour), (0...59).contains(minute), second >= 0, second < 61 else { return nil }
        // Days since 1970-01-01 in the proleptic Gregorian calendar.
        let y = month <= 2 ? year - 1 : year
        let era = y / 400
        let yoe = y - era * 400
        let mp = (month + 9) % 12
        let doy = (153 * mp + 2) / 5 + day - 1
        let doe = yoe * 365 + yoe / 4 - yoe / 100 + doy
        let days = era * 146097 + doe - 719468
        return Date(timeIntervalSince1970: Double(days * 86400 + hour * 3600 + minute * 60) + second)
    }

    /// "2027-01-01T12:00[:00[.000]][Z|+hh:mm]"
    static func iso(_ text: String?) -> Date? {
        guard let text else { return nil }
        let parts = text.trimmingCharacters(in: .whitespaces).split(whereSeparator: { $0 == "T" || $0 == " " })
        guard parts.count == 2 else { return nil }
        let ymd = parts[0].split(separator: "-").compactMap { Int($0) }
        guard ymd.count == 3 else { return nil }
        var time = parts[1]
        var offset = 0
        if time.hasSuffix("Z") {
            time = time.dropLast()
        } else if let sign = time.lastIndex(where: { $0 == "+" || $0 == "-" }) {
            let zone = time[time.index(after: sign)...].split(separator: ":").compactMap { Int($0) }
            guard zone.count == 2 else { return nil }
            offset = (zone[0] * 3600 + zone[1] * 60) * (time[sign] == "-" ? -1 : 1)
            time = time[..<sign]
        }
        let hms = time.split(separator: ":")
        guard hms.count >= 2, let h = Int(hms[0]), let m = Int(hms[1]),
              let s = hms.count > 2 ? Double(hms[2]) : 0 else { return nil }
        return make(ymd[0], ymd[1], ymd[2], h, m, s)?.addingTimeInterval(Double(-offset))
    }

    /// RSS date: "Thu, 31 Dec 2026 02:17:00 GMT"
    static func rfc822(_ text: String?) -> Date? {
        guard let text else { return nil }
        let p = text.split(separator: " ")
        guard p.count >= 5 else { return nil }
        let months = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
        let hms = p[4].split(separator: ":").compactMap { Int($0) }
        guard let day = Int(p[1]), let month = months.firstIndex(of: String(p[2])), let year = Int(p[3]),
              hms.count == 3 else { return nil }
        return make(year, month + 1, day, hms[0], hms[1], Double(hms[2]))
    }
}

enum CSV {
    /// Splits one line, honoring double quotes.
    static func fields(_ line: Substring) -> [String] {
        if !line.utf8.contains(UInt8(ascii: "\"")) {
            return line.split(separator: ",", omittingEmptySubsequences: false).map(String.init)
        }
        var out: [String] = [], current = "", quoted = false
        var i = line.startIndex
        while i < line.endIndex {
            let c = line[i]
            if c == "\"" {
                let next = line.index(after: i)
                if quoted, next < line.endIndex, line[next] == "\"" { current.append("\""); i = next }
                else { quoted.toggle() }
            } else if c == ",", !quoted {
                out.append(current); current = ""
            } else {
                current.append(c)
            }
            i = line.index(after: i)
        }
        out.append(current)
        return out
    }

    /// Header names mapped to column index, plus the data lines.
    static func table(_ data: Data, required: [String]) throws -> (columns: [String: Int], rows: ArraySlice<Substring>) {
        var text = String(decoding: data, as: UTF8.self)
        if text.hasPrefix("\u{FEFF}") { text.removeFirst() }
        // "\r\n" is a single Character, so match any newline.
        let lines = text.split(whereSeparator: \.isNewline)
        guard let header = lines.first else { throw FeedParseError.badFormat }
        var columns: [String: Int] = [:]
        for (i, name) in fields(header).enumerated() { columns[name.trimmingCharacters(in: .whitespaces)] = i }
        guard required.allSatisfy({ columns[$0] != nil }) else { throw FeedParseError.badFormat }
        return (columns, lines.dropFirst())
    }
}
