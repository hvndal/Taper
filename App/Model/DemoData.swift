import Foundation
import PrismCore

/// Data for UI tests and screenshots: trimmed real feed responses bundled in Resources/Demo,
/// read with the same parsers as live data, and a fixed clock.
enum DemoData {
    /// 2027-01-01T16:45:00Z
    static let now = Date(timeIntervalSince1970: 1_798_821_900)

    private static let fetchedAt = now.addingTimeInterval(-4 * 60)

    static let snapshots: [SourceID: Snapshot] = {
        var result: [SourceID: Snapshot] = [:]
        func add(_ source: SourceID, _ file: String, _ type: String, _ parse: (Data) throws -> Payload) {
            guard let url = Bundle.main.url(forResource: file, withExtension: type),
                  let data = try? Data(contentsOf: url),
                  let payload = try? parse(data) else {
                assertionFailure("Demo file \(file).\(type) is missing or unreadable")
                return
            }
            result[source] = Snapshot(source: source, payload: payload, fetchedAt: fetchedAt)
        }
        add(.usgs, "demo-usgs", "json") { .events(try USGSParser.parse($0)) }
        add(.eonet, "demo-eonet", "json") { .events(try EONETParser.parse($0)) }
        add(.firms, "demo-firms", "csv") { .events(try FIRMSParser.parse($0)) }
        add(.nhc, "demo-nhc", "json") { .events(try NHCParser.parse($0)) }
        add(.nws, "demo-nws", "json") { .events(try NWSParser.parse($0)) }
        add(.gdacs, "demo-gdacs", "xml") { .events(try GDACSParser.parse($0)) }
        add(.swpcKp, "demo-kp", "json") { .kp(try KpParser.parse($0)) }
        add(.swpcAurora, "demo-aurora", "json") { .aurora(try AuroraParser.parse($0)) }
        add(.celestrak, "demo-orbits", "csv") { .orbits(try OMMParser.parse($0)) }
        return result
    }()

    static let statuses: [SourceID: SourceStatus] = Dictionary(uniqueKeysWithValues: SourceID.allCases.map {
        ($0, SourceStatus(id: $0, health: .fresh, fetchedAt: fetchedAt))
    })

    static let places: [WatchPlace] = [
        place(1, "Bali", -8.41, 115.19, "java"),
        place(2, "Strait of Gibraltar", 35.97, -5.60, "gibraltar"),
        place(3, "Istanbul", 41.01, 28.98, "istanbul"),
        place(4, "Strait of Hormuz", 26.57, 56.25, "hormuz"),
        place(5, "Suez Canal", 30.50, 32.35, "suez"),
    ]

    private static func place(_ number: Int, _ name: String, _ latitude: Double, _ longitude: Double,
                              _ image: String) -> WatchPlace {
        WatchPlace(id: UUID(uuidString: "00000000-0000-4000-8000-00000000000\(number)")!, name: name,
                   coordinate: Coordinate(latitude: latitude, longitude: longitude), image: image)
    }
}
