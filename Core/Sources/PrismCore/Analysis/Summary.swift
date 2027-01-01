import Foundation

/// Plain-English description of a region, used on the "in words" screen and by VoiceOver.
public enum Summary {
    /// `events` must already be limited to the region. `name` is the region's display name.
    public static func region(name: String, events: [GeoEvent], now: Date) -> [String] {
        var sentences: [String] = []

        let weekAgo = now.addingTimeInterval(-7 * 86_400)
        let quakes = events.filter { $0.kind == .quake && $0.time >= weekAgo }
        if quakes.isEmpty {
            sentences.append("No earthquakes in the last 7 days.")
        } else {
            var text = "\(count(quakes.count, "earthquake", "earthquakes")) in the last 7 days."
            let strongest = quakes
                .filter { $0.magnitude != nil }
                .max { ($0.magnitude ?? 0, $0.time) < ($1.magnitude ?? 0, $1.time) }
            if let strongest {
                let lead = quakes.count == 1 ? "It was" : "The strongest was"
                text += " \(lead) magnitude \(Format.magnitude(strongest.magnitude)), "
                    + "\(place(strongest.title, region: name)), \(spokenAge(from: strongest.time, to: now))."
            }
            sentences.append(text)
        }

        func open(_ kind: EventKind, _ one: String, _ many: String) {
            let matches = events.filter { $0.kind == kind }.sorted { $0.title < $1.title }
            guard !matches.isEmpty else { return }
            var seen = Set<String>()
            let names = matches.map { shortName($0.title) }.filter { seen.insert($0).inserted }
            let subject = count(matches.count, one, many)
            let verb = matches.count == 1 ? "has an open report" : "have open reports"
            sentences.append("\(subject) \(verb): \(list(names)).")
        }

        open(.volcano, "volcano", "volcanoes")
        open(.storm, "storm", "storms")
        open(.wildfire, "wildfire", "wildfires")
        open(.flood, "flood", "floods")
        open(.drought, "drought", "droughts")
        open(.ice, "ice event", "ice events")
        open(.other, "other event", "other events")

        let alerts = events.filter { $0.kind == .alert }.count
        if alerts > 0 {
            sentences.append("\(count(alerts, "weather alert is", "weather alerts are")) active.")
        }
        let heat = events.filter { $0.kind == .heat }.count
        if heat > 0 {
            sentences.append("Satellites detected \(count(heat, "heat spot", "heat spots")).")
        }
        return sentences
    }

    private static func count(_ n: Int, _ one: String, _ many: String) -> String {
        "\(n) \(n == 1 ? one : many)"
    }

    private static func spokenAge(from: Date, to: Date) -> String {
        let seconds = max(0, to.timeIntervalSince(from))
        if seconds < 60 { return "just now" }
        if seconds < 3600 { return "\(count(Int(seconds / 60), "minute", "minutes")) ago" }
        if seconds < 48 * 3600 { return "\(count(Int(seconds / 3600), "hour", "hours")) ago" }
        return "\(count(Int(seconds / 86_400), "day", "days")) ago"
    }

    private static let directions = [
        "N": "north", "NNE": "north-northeast", "NE": "northeast", "ENE": "east-northeast",
        "E": "east", "ESE": "east-southeast", "SE": "southeast", "SSE": "south-southeast",
        "S": "south", "SSW": "south-southwest", "SW": "southwest", "WSW": "west-southwest",
        "W": "west", "WNW": "west-northwest", "NW": "northwest", "NNW": "north-northwest",
    ]

    /// Turns a USGS title ("M 6.0 - 144 km S of Boyolangu, Indonesia") into a phrase.
    private static func place(_ title: String, region: String) -> String {
        var text = title
        if text.hasPrefix("M "), let dash = text.range(of: " - ") {
            text = String(text[dash.upperBound...])
        }
        if text.hasSuffix(", \(region)") { text.removeLast(region.count + 2) }
        var words = text.split(separator: " ").map(String.init)
        if words.count >= 5, words[1] == "km", words[3] == "of", let spoken = directions[words[2]] {
            words[2] = spoken
            return words.joined(separator: " ")
        }
        return text
    }

    /// "Karangetang Volcano, Indonesia" becomes "Karangetang".
    private static func shortName(_ title: String) -> String {
        var name = title.split(separator: ",").first.map(String.init) ?? title
        if name.hasSuffix(" Volcano") { name.removeLast(" Volcano".count) }
        return name.trimmingCharacters(in: .whitespaces)
    }

    private static func list(_ names: [String], limit: Int = 5) -> String {
        if names.count > limit {
            return names.prefix(limit).joined(separator: ", ") + " and \(names.count - limit) more"
        }
        guard names.count > 1 else { return names.first ?? "" }
        return names.dropLast().joined(separator: ", ") + " and " + names[names.count - 1]
    }
}
