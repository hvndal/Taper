import Foundation

public enum Catalog {
    /// Facts are included only where checked against the canal authority (suezcanal.gov.eg, pancanal.com).
    public static let chokepoints: [Chokepoint] = [
        Chokepoint(id: "malacca", name: "Strait of Malacca",
                   connects: "Andaman Sea to South China Sea, between Malaysia and Indonesia",
                   coordinate: Coordinate(latitude: 2.9, longitude: 101.4)),
        Chokepoint(id: "hormuz", name: "Strait of Hormuz",
                   connects: "Persian Gulf to Gulf of Oman, between Iran and Oman",
                   coordinate: Coordinate(latitude: 26.5, longitude: 56.3), image: "hormuz"),
        Chokepoint(id: "suez", name: "Suez Canal",
                   connects: "Mediterranean Sea to Red Sea, Egypt",
                   coordinate: Coordinate(latitude: 30.5, longitude: 32.35),
                   facts: [.init("Length", "193 km"), .init("Depth", "24 m"), .init("Opened", "1869")],
                   image: "suez"),
        Chokepoint(id: "bab-el-mandeb", name: "Bab el-Mandeb",
                   connects: "Red Sea to Gulf of Aden, between Yemen and the Horn of Africa",
                   coordinate: Coordinate(latitude: 12.6, longitude: 43.35)),
        Chokepoint(id: "gibraltar", name: "Strait of Gibraltar",
                   connects: "Atlantic Ocean to Mediterranean Sea, between Spain and Morocco",
                   coordinate: Coordinate(latitude: 35.95, longitude: -5.6), image: "gibraltar"),
        Chokepoint(id: "panama", name: "Panama Canal",
                   connects: "Atlantic Ocean to Pacific Ocean, Panama",
                   coordinate: Coordinate(latitude: 9.1, longitude: -79.7),
                   facts: [.init("Length", "80 km"), .init("Opened", "1914")]),
        Chokepoint(id: "bosphorus", name: "Bosphorus",
                   connects: "Black Sea to Sea of Marmara, Turkey",
                   coordinate: Coordinate(latitude: 41.1, longitude: 29.05), image: "istanbul"),
        Chokepoint(id: "danish-straits", name: "Danish Straits",
                   connects: "Baltic Sea to North Sea, around Denmark",
                   coordinate: Coordinate(latitude: 55.6, longitude: 10.9)),
        Chokepoint(id: "dover", name: "Dover Strait",
                   connects: "English Channel to North Sea, between England and France",
                   coordinate: Coordinate(latitude: 51.0, longitude: 1.4)),
    ]

    /// Tectonic plate boundary polylines from the bundled plates.json (`[[[lon,lat],...],...]`).
    /// Empty if the resource cannot be read. Parses on each call, so keep the result.
    public static func plateBoundaries() -> [[Coordinate]] {
        guard let url = Bundle.module.url(forResource: "plates", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let lines = try? JSONDecoder().decode([[[Double]]].self, from: data) else { return [] }
        return lines.map { line in
            line.compactMap { pair in
                pair.count >= 2 ? Coordinate(latitude: pair[1], longitude: pair[0]) : nil
            }
        }
    }
}
