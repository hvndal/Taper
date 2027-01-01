import Foundation
#if canImport(FoundationXML)
import FoundationXML
#endif

/// GDACS disaster alert RSS.
public enum GDACSParser {
    public static func parse(_ data: Data) throws -> [GeoEvent] {
        let reader = Reader()
        let parser = XMLParser(data: data)
        parser.delegate = reader
        // Some XMLParser builds accept a cut-off document, so the closing tag is required too.
        guard parser.parse(), reader.isComplete else { throw FeedParseError.badFormat }
        let events = reader.items.compactMap(event)
        if events.isEmpty && !reader.items.isEmpty { throw FeedParseError.noUsableRows }
        return events
    }

    private struct Item {
        var text: [String: String] = [:]
        var severityUnit: String?
        var severityValue: String?
    }

    private static func event(_ item: Item) -> GeoEvent? {
        let t = item.text
        var latitude = t["geo:lat"].flatMap { Double($0) }
        var longitude = t["geo:long"].flatMap { Double($0) }
        if latitude == nil || longitude == nil, let point = t["georss:point"]?.split(separator: " "), point.count == 2 {
            latitude = Double(point[0])
            longitude = Double(point[1])
        }
        guard let guid = t["guid"], let rawTitle = t["title"],
              let coordinate = Coordinates.make(latitude: latitude, longitude: longitude),
              let time = FeedDate.rfc822(t["gdacs:fromdate"]) ?? FeedDate.rfc822(t["pubDate"]) else { return nil }

        let kind: EventKind
        switch t["gdacs:eventtype"] {
        case "EQ": kind = .quake
        case "TC": kind = .storm
        case "FL": kind = .flood
        case "DR": kind = .drought
        case "VO": kind = .volcano
        case "WF": kind = .wildfire
        default: kind = .other
        }

        // "nan" and "inf" parse as numbers and would make the cache impossible to encode.
        let value = item.severityValue.flatMap { Double($0) }.flatMap { $0.isFinite ? $0 : nil }
        let unit = item.severityUnit?.lowercased()
        var depth: Double?
        if kind == .quake, let description = t["description"],
           let match = description.range(of: "Depth:[0-9]+(\\.[0-9]+)?", options: .regularExpression) {
            depth = Double(description[match].dropFirst("Depth:".count))
        }
        var wind: Double?
        if kind == .storm, let value {
            if unit == "km/h" { wind = value / 1.852 }
            if unit == "kt" || unit == "kts" { wind = value }
        }

        return GeoEvent(
            id: "gdacs-\(guid)", source: .gdacs, kind: kind,
            title: headline(rawTitle, kind: kind),
            coordinate: coordinate,
            // Fire notices carry only a date in `fromdate`, which would read as midnight.
            time: kind == .wildfire ? FeedDate.rfc822(t["pubDate"]) ?? time : time,
            magnitude: kind == .quake && unit == "m" ? value : nil,
            depthKm: depth,
            acres: kind == .wildfire && unit == "ha" ? value.map { $0 * 2.47105 } : nil,
            windKnots: wind,
            severity: t["gdacs:alertlevel"],
            url: t["link"].flatMap { URL(string: $0) })
    }

    /// "Green earthquake (Magnitude 6M, ...) in Java, Indonesia 31/12/2026 ..." reads "Earthquake, Java, Indonesia".
    /// Anything that does not match is shown as published.
    static func headline(_ raw: String, kind: EventKind) -> String {
        let cleaned = raw.replacingOccurrences(of: ", [unknown].", with: "")
            .replacingOccurrences(of: ", [unknown]", with: "")
        let name: String
        switch kind {
        case .quake: name = "Earthquake"
        case .wildfire: name = "Forest fire"
        default: return cleaned
        }
        guard let start = cleaned.range(of: " in ") else { return cleaned }
        var place = String(cleaned[start.upperBound...])
        if let date = place.range(of: " [0-9]{2}/[0-9]{2}/[0-9]{4}.*$", options: .regularExpression) {
            place.removeSubrange(date)
        }
        return place.isEmpty ? cleaned : "\(name), \(place)"
    }

    private final class Reader: NSObject, XMLParserDelegate {
        var items: [Item] = []
        var isComplete = false
        private var item: Item?
        private var buffer = ""
        /// Depth below <item>, so nested elements never overwrite item fields.
        private var depth = 0

        func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?,
                    qualifiedName qName: String?, attributes attributeDict: [String: String] = [:]) {
            if elementName == "item" {
                item = Item()
                depth = 0
            } else if item != nil {
                depth += 1
                if depth == 1 {
                    buffer = ""
                } else if elementName == "geo:lat" || elementName == "geo:long" {
                    buffer = ""
                }
                if elementName == "gdacs:severity" {
                    item?.severityUnit = attributeDict["unit"]
                    item?.severityValue = attributeDict["value"]
                }
            }
        }

        func parser(_ parser: XMLParser, foundCharacters string: String) {
            if item != nil { buffer += string }
        }

        func parser(_ parser: XMLParser, foundCDATA CDATABlock: Data) {
            if item != nil { buffer += String(decoding: CDATABlock, as: UTF8.self) }
        }

        func parser(_ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?,
                    qualifiedName qName: String?) {
            if elementName == "rss" { isComplete = true }
            guard item != nil else { return }
            if elementName == "item" {
                items.append(item!)
                item = nil
                return
            }
            // geo:lat/long sit inside <geo:Point>.
            if depth == 1 || elementName == "geo:lat" || elementName == "geo:long" {
                let value = buffer.trimmingCharacters(in: .whitespacesAndNewlines)
                if !value.isEmpty { item?.text[elementName] = value }
                buffer = ""
            }
            depth -= 1
        }
    }
}
