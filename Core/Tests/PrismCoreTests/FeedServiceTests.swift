import XCTest
@testable import PrismCore
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

private final class FakeClient: HTTPClient, @unchecked Sendable {
    struct Call { var url: URL; var etag: String?; var lastModified: String? }
    private let lock = NSLock()
    private var _calls: [Call] = []
    private var _handler: @Sendable (URL) throws -> HTTPResult = { _ in throw URLError(.notConnectedToInternet) }
    var calls: [Call] { lock.withLock { _calls } }
    var handler: @Sendable (URL) throws -> HTTPResult {
        get { lock.withLock { _handler } }
        set { lock.withLock { _handler = newValue } }
    }
    func get(_ url: URL, etag: String?, lastModified: String?) async throws -> HTTPResult {
        lock.withLock { _calls.append(Call(url: url, etag: etag, lastModified: lastModified)) }
        return try handler(url)
    }
}

private final class Clock: @unchecked Sendable {
    private let lock = NSLock()
    private var date = Date(timeIntervalSince1970: 1_800_000_000)
    var now: Date { lock.withLock { date } }
    func advance(_ seconds: TimeInterval) { lock.withLock { date += seconds } }
}

final class FeedServiceTests: XCTestCase {
    private var directory: URL!
    private var client: FakeClient!
    private var clock: Clock!
    private var cache: CacheStore!
    private var service: FeedService!

    override func setUp() {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        client = FakeClient()
        clock = Clock()
        cache = CacheStore(directory: directory)
        service = FeedService(client: client, cache: cache, now: { [clock = clock!] in clock.now })
    }

    override func tearDown() { try? FileManager.default.removeItem(at: directory) }

    private func ok(_ name: String, etag: String? = nil) throws -> HTTPResult {
        HTTPResult(status: 200, data: try fixture(name), etag: etag, lastModified: "Fri, 01 Jan 2027 00:00:00 GMT")
    }

    private func count(_ snapshot: Snapshot?) -> Int {
        switch snapshot?.payload {
        case .events(let v)?: v.count
        case .orbits(let v)?: v.count
        default: -1
        }
    }

    func testSuccessIsCachedAndIntervalRespected() async throws {
        let response = try ok("usgs.json", etag: "a")
        client.handler = { _ in response }
        let (snapshot, status) = await service.refresh(.usgs, force: false)
        XCTAssertEqual(count(snapshot), 40)
        XCTAssertEqual(status.health, .fresh)
        let saved = await service.cached(.usgs)
        XCTAssertEqual(saved?.etag, "a")
        let size = await cache.sizeInBytes()
        XCTAssertGreaterThan(size, 0)

        _ = await service.refresh(.usgs, force: false)
        XCTAssertEqual(client.calls.count, 1)
        _ = await service.refresh(.usgs, force: true)
        XCTAssertEqual(client.calls.count, 2)
        clock.advance(61)
        _ = await service.refresh(.usgs, force: false)
        XCTAssertEqual(client.calls.count, 3)

        await cache.clear()
        let cleared = await service.cached(.usgs)
        XCTAssertNil(cleared)
    }

    func testNotModifiedKeepsDataAndUpdatesTime() async throws {
        let response = try ok("usgs.json", etag: "a")
        client.handler = { _ in response }
        _ = await service.refresh(.usgs, force: false)
        clock.advance(600)
        client.handler = { _ in HTTPResult(status: 304) }
        let (snapshot, status) = await service.refresh(.usgs, force: false)
        XCTAssertEqual(client.calls.last?.etag, "a")
        XCTAssertNotNil(client.calls.last?.lastModified)
        XCTAssertEqual(count(snapshot), 40)
        XCTAssertEqual(snapshot?.fetchedAt, clock.now)
        XCTAssertEqual(snapshot?.etag, "a")
        XCTAssertEqual(status.health, .fresh)
    }

    func testNotModifiedWithoutCacheFails() async {
        client.handler = { _ in HTTPResult(status: 304) }
        let (snapshot, status) = await service.refresh(.usgs, force: false)
        XCTAssertNil(snapshot)
        XCTAssertEqual(status.health, .failing)
    }

    func testBackoffGrowsAndForceRetries() async {
        client.handler = { _ in HTTPResult(status: 500) }
        let (_, status) = await service.refresh(.usgs, force: false)
        XCTAssertEqual(status.health, .failing)
        XCTAssertEqual(status.message, "The source answered with error 500.")
        _ = await service.refresh(.usgs, force: false)
        XCTAssertEqual(client.calls.count, 1)
        clock.advance(31)
        _ = await service.refresh(.usgs, force: false)
        XCTAssertEqual(client.calls.count, 2)
        clock.advance(31)
        _ = await service.refresh(.usgs, force: false)
        XCTAssertEqual(client.calls.count, 2, "second delay is 60 s")
        clock.advance(30)
        _ = await service.refresh(.usgs, force: false)
        XCTAssertEqual(client.calls.count, 3)
        _ = await service.refresh(.usgs, force: true)
        XCTAssertEqual(client.calls.count, 4)
    }

    func testOfflineKeepsCache() async throws {
        let response = try ok("usgs.json")
        client.handler = { _ in response }
        _ = await service.refresh(.usgs, force: false)
        let fetched = clock.now
        clock.advance(3_600)
        client.handler = { _ in throw URLError(.notConnectedToInternet) }
        let (snapshot, status) = await service.refresh(.usgs, force: false)
        XCTAssertEqual(count(snapshot), 40)
        XCTAssertEqual(status.health, .stale)
        XCTAssertEqual(status.fetchedAt, fetched)
        // Still reported while backing off.
        let (_, again) = await service.refresh(.usgs, force: false)
        XCTAssertEqual(again.health, .stale)
        XCTAssertEqual(client.calls.count, 2)
    }

    func testUnreadableBodyKeepsCache() async throws {
        let response = try ok("usgs.json")
        client.handler = { _ in response }
        _ = await service.refresh(.usgs, force: false)
        client.handler = { _ in HTTPResult(status: 200, data: Data("<html>".utf8)) }
        let (snapshot, status) = await service.refresh(.usgs, force: true)
        XCTAssertEqual(count(snapshot), 40)
        XCTAssertEqual(status.health, .failing)
        let saved = await service.cached(.usgs)
        XCTAssertEqual(count(saved), 40)
    }

    func testFallbackOnEmptyAndOnError() async throws {
        let header = HTTPResult(status: 200, data: Data("latitude,longitude,acq_date,acq_time,frp\n".utf8), etag: "empty")
        let full = try ok("firms.csv", etag: "b")
        client.handler = { $0.absoluteString.contains("noaa-20") ? header : full }
        let (snapshot, status) = await service.refresh(.firms, force: false)
        XCTAssertEqual(count(snapshot), 300)
        XCTAssertEqual(status.health, .fresh)
        XCTAssertEqual(client.calls.count, 2)
        XCTAssertNil(snapshot?.etag, "fallback validators are never reused on the primary URL")

        client.handler = { $0.absoluteString.contains("noaa-20") ? HTTPResult(status: 404) : full }
        let (second, _) = await service.refresh(.firms, force: true)
        XCTAssertEqual(count(second), 300)
        XCTAssertEqual(client.calls.count, 4)
        XCTAssertNil(client.calls[2].etag)
        XCTAssertNil(client.calls[3].etag)

        client.handler = { $0.absoluteString.contains("noaa-20") ? header : HTTPResult(status: 500) }
        let (third, failed) = await service.refresh(.firms, force: true)
        XCTAssertEqual(count(third), 300)
        XCTAssertEqual(failed.health, .failing)
    }

    func testEmptyStormListIsValid() async throws {
        let response = try ok("nhc_empty.json")
        client.handler = { _ in response }
        let (snapshot, status) = await service.refresh(.nhc, force: false)
        XCTAssertEqual(count(snapshot), 0)
        XCTAssertEqual(status.health, .fresh)
    }

    func testCelesTrakCombinesGroupsAndCannotBeForced() async throws {
        let stations = try ok("stations.csv")
        client.handler = { _ in stations }
        let (snapshot, _) = await service.refresh(.celestrak, force: false)
        XCTAssertEqual(count(snapshot), 2, "duplicates across groups are merged")
        XCTAssertEqual(client.calls.count, 2)
        clock.advance(7_000)
        _ = await service.refresh(.celestrak, force: true)
        XCTAssertEqual(client.calls.count, 2)
        clock.advance(300)
        client.handler = { _ in HTTPResult(status: 403) }
        let (kept, status) = await service.refresh(.celestrak, force: true)
        XCTAssertEqual(count(kept), 2)
        XCTAssertEqual(status.health, .failing)
        XCTAssertEqual(client.calls.count, 4)
        clock.advance(3_600)
        _ = await service.refresh(.celestrak, force: true)
        XCTAssertEqual(client.calls.count, 4, "an HTTP refusal also waits two hours")
    }

    func testConcurrentRefreshesShareOneRequest() async throws {
        let response = try ok("usgs.json")
        client.handler = { _ in response }
        async let a = service.refresh(.usgs, force: true)
        async let b = service.refresh(.usgs, force: true)
        let results = await [a, b]
        XCTAssertEqual(results.map { count($0.0) }, [40, 40])
        XCTAssertLessThanOrEqual(client.calls.count, 2)
    }
}
