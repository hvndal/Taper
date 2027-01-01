import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Fetches feeds politely and keeps the last good copy of each.
public actor FeedService {
    private let client: any HTTPClient
    private let cache: CacheStore
    private let now: @Sendable () -> Date

    private struct Failure {
        var count: Int
        var retryAt: Date
        var health: SourceHealth
        var message: String
        var unreachable = false
    }

    private var failures: [SourceID: Failure] = [:]
    private var inFlight: [SourceID: Task<(Snapshot?, SourceStatus), Never>] = [:]

    public init(client: any HTTPClient, cache: CacheStore, now: @escaping @Sendable () -> Date = { Date() }) {
        self.client = client
        self.cache = cache
        self.now = now
    }

    public func cached(_ source: SourceID) async -> Snapshot? {
        await cache.load(source)
    }

    /// `force` skips the minimum interval and backoff, except for CelesTrak's two hour limit.
    public func refresh(_ source: SourceID, force: Bool) async -> (Snapshot?, SourceStatus) {
        if let running = inFlight[source] { return await running.value }
        let task = Task { await self.perform(source, force: force) }
        inFlight[source] = task
        let result = await task.value
        inFlight[source] = nil
        return result
    }

    private func perform(_ source: SourceID, force: Bool) async -> (Snapshot?, SourceStatus) {
        let feed = Feed.for(source)
        let old = await cache.load(source)
        let start = now()
        // CelesTrak blocks clients that ask more often than its data changes.
        let strict = source == .celestrak

        if let old, !force || strict {
            let age = start.timeIntervalSince(old.fetchedAt)
            if age >= 0, age < feed.minInterval, failures[source] == nil {
                return (old, SourceStatus(id: source, health: .fresh, fetchedAt: old.fetchedAt))
            }
        }
        if let failure = failures[source], start < failure.retryAt, !force || strict {
            return (old, SourceStatus(id: source, health: failure.health, fetchedAt: old?.fetchedAt, message: failure.message))
        }

        do {
            let snapshot = try await fetch(feed, old: old)
            failures[source] = nil
            // A failed write still leaves usable data for this run.
            try? await cache.save(snapshot)
            return (snapshot, SourceStatus(id: source, health: .fresh, fetchedAt: snapshot.fetchedAt))
        } catch {
            if error is CancellationError || (error as? URLError)?.code == .cancelled {
                let health: SourceHealth = old == nil ? .never : .stale
                return (old, SourceStatus(id: source, health: health, fetchedAt: old?.fetchedAt))
            }
            let failure = record(error, for: feed, hasData: old != nil)
            return (old, SourceStatus(id: source, health: failure.health, fetchedAt: old?.fetchedAt, message: failure.message))
        }
    }

    /// Call when the network comes back, so waiting out the backoff does not keep the app empty.
    /// Sources that answered with errors keep theirs.
    public func retryUnreachable() {
        failures = failures.filter { !$0.value.unreachable }
    }

    private enum FetchError: Error {
        case http(Int)
        case empty
    }

    private func record(_ error: any Error, for feed: Feed, hasData: Bool) -> Failure {
        let count = (failures[feed.source]?.count ?? 0) + 1
        var delay = min(30 * pow(2, Double(min(count, 12) - 1)), 3_600)
        var health = SourceHealth.failing
        let message: String
        var unreachable = false
        switch error {
        case FetchError.http(let status):
            message = "The source answered with error \(status)."
            if feed.source == .celestrak { delay = max(delay, feed.minInterval) }
        case FetchError.empty:
            message = "The source sent no data."
            if feed.source == .celestrak { delay = max(delay, feed.minInterval) }
        case is FeedParseError:
            message = "The source sent data that could not be read."
            if feed.source == .celestrak { delay = max(delay, feed.minInterval) }
        default:
            message = "The source could not be reached."
            unreachable = true
            if hasData { health = .stale }
        }
        let failure = Failure(count: count, retryAt: now().addingTimeInterval(delay), health: health, message: message,
                              unreachable: unreachable)
        failures[feed.source] = failure
        return failure
    }

    private func fetch(_ feed: Feed, old: Snapshot?) async throws -> Snapshot {
        if feed.source == .celestrak { return try await fetchOrbits(feed, old: old) }

        var emptyResult: Snapshot?
        var lastError: (any Error)?
        for (index, url) in feed.urls.enumerated() {
            // Validators belong to the first URL only; a fallback is always fetched in full.
            let primary = index == 0
            do {
                let result = try await client.get(url, etag: primary ? old?.etag : nil,
                                                  lastModified: primary ? old?.lastModified : nil)
                if result.status == 304, primary, var unchanged = old {
                    unchanged.fetchedAt = now()
                    unchanged.etag = result.etag ?? unchanged.etag
                    unchanged.lastModified = result.lastModified ?? unchanged.lastModified
                    return unchanged
                }
                guard result.status == 200 else { throw FetchError.http(result.status) }
                let payload = try await Self.decode(feed.source, result.data)
                let snapshot = Snapshot(source: feed.source, payload: payload, fetchedAt: now(),
                                        etag: primary ? result.etag : nil,
                                        lastModified: primary ? result.lastModified : nil)
                if !Self.isEmpty(payload) { return snapshot }
                emptyResult = emptyResult ?? snapshot
            } catch {
                if error is CancellationError { throw error }
                lastError = error
            }
        }
        // Quiet feeds may truly have nothing, but an empty answer after a failure proves nothing.
        if let emptyResult, Self.mayBeEmpty(feed.source), lastError == nil || old.map({ Self.isEmpty($0.payload) }) ?? true {
            return emptyResult
        }
        throw lastError ?? FetchError.empty
    }

    /// CelesTrak's URLs are separate groups, so their elements are combined.
    private func fetchOrbits(_ feed: Feed, old: Snapshot?) async throws -> Snapshot {
        var fresh: [OrbitalElements] = []
        var seen = Set<Int>()
        var lastError: (any Error)?
        for url in feed.urls {
            do {
                let result = try await client.get(url, etag: nil, lastModified: nil)
                guard result.status == 200 else { throw FetchError.http(result.status) }
                for element in try OMMParser.parse(result.data) where seen.insert(element.id).inserted {
                    fresh.append(element)
                }
            } catch {
                if error is CancellationError { throw error }
                lastError = error
            }
        }
        if fresh.isEmpty { throw lastError ?? FetchError.empty }
        // With one group missing, keep what was saved for it.
        if lastError != nil, case .orbits(let saved)? = old?.payload {
            fresh += saved.filter { !seen.contains($0.id) }
        }
        return Snapshot(source: feed.source, payload: .orbits(fresh), fetchedAt: now())
    }

    /// Runs off the actor so a large file does not hold up other sources.
    private nonisolated static func decode(_ source: SourceID, _ data: Data) async throws -> Payload {
        switch source {
        case .usgs: .events(try USGSParser.parse(data))
        case .eonet: .events(try EONETParser.parse(data))
        case .firms: .events(try FIRMSParser.parse(data))
        case .nhc: .events(try NHCParser.parse(data))
        case .nws: .events(try NWSParser.parse(data))
        case .gdacs: .events(try GDACSParser.parse(data))
        case .swpcKp: .kp(try KpParser.parse(data))
        case .swpcAurora: .aurora(try AuroraParser.parse(data))
        case .celestrak: .orbits(try OMMParser.parse(data))
        }
    }

    private static func isEmpty(_ payload: Payload) -> Bool {
        switch payload {
        case .events(let v): v.isEmpty
        case .kp(let v): v.isEmpty
        case .aurora(let v): v.isEmpty
        case .orbits(let v): v.isEmpty
        }
    }

    private static func mayBeEmpty(_ source: SourceID) -> Bool {
        switch source {
        case .eonet, .nhc, .nws, .gdacs, .swpcAurora: true
        case .usgs, .firms, .swpcKp, .celestrak: false
        }
    }
}
