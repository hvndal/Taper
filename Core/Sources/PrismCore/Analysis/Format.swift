import Foundation

public enum UnitSystem: String, Codable, CaseIterable, Sendable {
    case metric, imperial
}

public enum Format {
    static let kmPerMile = 1.609344

    /// "6.0" (no "M" prefix).
    public static func magnitude(_ value: Double?) -> String {
        guard let value else { return "—" }
        return String(format: "%.1f", value)
    }

    /// "764 km" or "475 mi".
    public static func distance(km: Double, units: UnitSystem) -> String {
        switch units {
        case .metric: "\(grouped(km)) km"
        case .imperial: "\(grouped(km / kmPerMile)) mi"
        }
    }

    public static func depth(km: Double, units: UnitSystem) -> String {
        distance(km: km, units: units)
    }

    /// "4 min", "38 h" (under two days) or "5 d".
    public static func age(from: Date, to: Date) -> String {
        let seconds = max(0, to.timeIntervalSince(from))
        if seconds < 3600 { return "\(Int(seconds / 60)) min" }
        if seconds < 48 * 3600 { return "\(Int(seconds / 3600)) h" }
        return "\(Int(seconds / 86_400)) d"
    }

    /// "38 h ago", or "just now" under a minute.
    public static func ago(from: Date, to: Date) -> String {
        to.timeIntervalSince(from) < 60 ? "just now" : "\(age(from: from, to: to)) ago"
    }

    /// "7.9° S, 110.4° E"
    public static func coordinate(_ c: Coordinate) -> String {
        let longitude = Geo.normalizeLongitude(c.longitude)
        return String(format: "%.1f° %@, %.1f° %@",
                      abs(c.latitude), c.latitude < 0 ? "S" : "N",
                      abs(longitude), longitude < 0 ? "W" : "E")
    }

    private static func grouped(_ value: Double) -> String {
        // Int() traps on values it cannot hold, and feed numbers are not ours.
        guard value.isFinite, abs(value) < 1e15 else { return "—" }
        let whole = Int(value.rounded())
        var digits = String(abs(whole))
        var index = digits.count - 3
        while index > 0 {
            digits.insert(",", at: digits.index(digits.startIndex, offsetBy: index))
            index -= 3
        }
        return whole < 0 ? "-" + digits : digits
    }
}
