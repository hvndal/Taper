import XCTest
import Foundation
@testable import PrismCore

private final class OfflineThenOnline: HTTPClient, @unchecked Sendable {
    private let lock = NSLock()
    private var online = false

    func goOnline() { lock.lock(); online = true; lock.unlock() }

    func get(_ url: URL, etag: String?, lastModified: String?) async throws -> HTTPResult {
        let isOnline = lock.withLock { online }
        guard isOnline else { throw URLError(.notConnectedToInternet) }
        return HTTPResult(status: 200, data: Data(#"{"activeStorms":[]}"#.utf8))
    }
}

final class ReviewTests: XCTestCase {
    func testGDACSIgnoresNonFiniteSeverity() throws {
        let xml = """
        <?xml version="1.0"?><rss xmlns:gdacs="g" xmlns:geo="w"><channel><item>
        <title>Quake</title><guid>EQ1</guid><pubDate>Thu, 31 Dec 2026 02:17:00 GMT</pubDate>
        <geo:Point><geo:lat>1</geo:lat><geo:long>2</geo:long></geo:Point>
        <gdacs:eventtype>EQ</gdacs:eventtype><gdacs:severity unit="M" value="nan">x</gdacs:severity>
        </item></channel></rss>
        """
        let events = try GDACSParser.parse(Data(xml.utf8))
        XCTAssertEqual(events.count, 1)
        XCTAssertNil(events[0].magnitude)
        XCTAssertNoThrow(try JSONEncoder().encode(events))
    }

    func testAbsurdNumbersDoNotTrap() {
        XCTAssertEqual(Format.depth(km: 1e300, units: .metric), "— km")
        XCTAssertEqual(Format.distance(km: .nan, units: .imperial), "— mi")
    }

    func testDuplicateStormsAndOldAlerts() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        func storm(_ id: String, _ source: SourceID, _ title: String, _ longitude: Double) -> GeoEvent {
            GeoEvent(id: id, source: source, kind: .storm, title: title,
                     coordinate: Coordinate(latitude: 20, longitude: longitude), time: now)
        }
        let nhc = [storm("a", .nhc, "Hurricane Nadine", -60)]
        let eonet = [storm("b", .eonet, "Tropical Storm Nadine", -58), storm("c", .eonet, "Typhoon Nadine", 140),
                     storm("d", .eonet, "Tropical Storm Oscar", -60)]
        XCTAssertEqual(EventMerge.withoutDuplicateStorms(eonet, preferring: nhc).map(\.id), ["c", "d"])
        XCTAssertEqual(EventMerge.current(nhc, fetchedAt: now.addingTimeInterval(-3_600), now: now).count, 1)
        XCTAssertTrue(EventMerge.current(nhc, fetchedAt: now.addingTimeInterval(-90_000), now: now).isEmpty)
        XCTAssertTrue(EventMerge.current(nhc, fetchedAt: nil, now: now).isEmpty)
    }

    func testReconnectSkipsBackoff() async {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let client = OfflineThenOnline()
        let service = FeedService(client: client, cache: CacheStore(directory: directory))
        let first = await service.refresh(.nhc, force: false)
        XCTAssertEqual(first.1.health, .failing)
        client.goOnline()
        let waiting = await service.refresh(.nhc, force: false)
        XCTAssertEqual(waiting.1.health, .failing)
        await service.retryUnreachable()
        let retried = await service.refresh(.nhc, force: false)
        XCTAssertEqual(retried.1.health, .fresh)
    }
}
