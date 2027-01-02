import Foundation
import Observation
import PrismCore

enum Lens: String, CaseIterable, Identifiable {
    case earth, sky, grid, pulse, watchlist
    var id: String { rawValue }
    var title: String {
        switch self {
        case .earth: "Earth"
        case .sky: "Sky"
        case .grid: "Grid"
        case .pulse: "Pulse"
        case .watchlist: "Watchlist"
        }
    }
    var symbol: String {
        switch self {
        case .earth: "globe.europe.africa"
        case .sky: "sparkles"
        case .grid: "point.topleft.down.to.point.bottomright.curvepath"
        case .pulse: "newspaper"
        case .watchlist: "bookmark"
        }
    }
}

/// Screens presented over the globe. Views push these with `model.route = ...`.
enum Route: Identifiable, Hashable {
    case eventDetail(GeoEvent)
    case chokepoint(Chokepoint)
    case search, layers, settings, sources, paywall, replay, textSummary
    case addPlace(name: String, coordinate: Coordinate)
    var id: String {
        switch self {
        case .eventDetail(let e): "event-\(e.id)"
        case .chokepoint(let c): "choke-\(c.id)"
        case .search: "search"
        case .layers: "layers"
        case .settings: "settings"
        case .sources: "sources"
        case .paywall: "paywall"
        case .replay: "replay"
        case .textSummary: "summary"
        case .addPlace(let n, _): "add-\(n)"
        }
    }
}

struct MapFocus: Equatable {
    var coordinate: Coordinate
    /// Camera distance in metres.
    var distance: Double
    var token = UUID()
}

@MainActor
@Observable
final class AppModel {
    static let freePlaceLimit = 1

    var lens: Lens = .earth
    var route: Route?
    var selected: GeoEvent?
    var viewport: Viewport = .world
    var focus: MapFocus?
    var isOffline = false
    var isRefreshing = false

    private(set) var snapshots: [SourceID: Snapshot] = [:]
    private(set) var statuses: [SourceID: SourceStatus] = [:]

    var filter: EventFilter { didSet { persist(filter, "filter"); publishShared() } }
    var showStraits: Bool { didSet { defaults.set(showStraits, forKey: "straits") } }
    var showPlates: Bool { didSet { defaults.set(showPlates, forKey: "plates") } }
    var units: UnitSystem { didSet { persist(units, "units"); publishShared() } }
    var places: [WatchPlace] { didSet { persist(places, "places"); publishShared() } }
    var notificationsEnabled: Bool { didSet { defaults.set(notificationsEnabled, forKey: "notify") } }
    var hasOnboarded: Bool { didSet { defaults.set(hasOnboarded, forKey: "onboarded") } }
    /// Remembered so a background launch, which may not reach StoreKit, does not lock a buyer out.
    var isPro = false { didSet { if !isDemo { defaults.set(isPro, forKey: "pro") } } }

    let service: FeedService
    let cache: CacheStore
    private let defaults: UserDefaults
    /// Fixed clock and bundled data for UI tests and screenshots.
    let isDemo: Bool
    var now: Date { isDemo ? DemoData.now : Date() }

    init(defaults: UserDefaults = .standard, isDemo: Bool = ProcessInfo.processInfo.arguments.contains("-demo")) {
        self.defaults = defaults
        self.isDemo = isDemo
        let directory = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("feeds", isDirectory: true)
        cache = CacheStore(directory: directory)
        service = FeedService(client: URLSessionClient(), cache: cache, now: { Date() })
        filter = Self.restore(defaults, "filter") ?? .default
        units = Self.restore(defaults, "units") ?? .metric
        places = Self.restore(defaults, "places") ?? []
        showStraits = defaults.object(forKey: "straits") as? Bool ?? true
        showPlates = defaults.object(forKey: "plates") as? Bool ?? true
        notificationsEnabled = defaults.bool(forKey: "notify")
        hasOnboarded = defaults.bool(forKey: "onboarded")
        if !isDemo { isPro = defaults.bool(forKey: "pro") }
    }

    // MARK: Derived data

    private func events(from source: SourceID) -> [GeoEvent] {
        if case .events(let e)? = snapshots[source]?.payload { return e }
        return []
    }

    var allEvents: [GeoEvent] {
        let storms = events(from: .nhc)
        return events(from: .usgs)
            + EventMerge.withoutDuplicateStorms(events(from: .eonet), preferring: storms)
            + storms
            + EventMerge.current(events(from: .nws), fetchedAt: fetchedAt(.nws), now: now)
    }
    var heat: [GeoEvent] { events(from: .firms) }
    var notices: [GeoEvent] { events(from: .gdacs).sorted { $0.time > $1.time } }
    /// Filtered by user settings, newest first.
    var events: [GeoEvent] { filter.apply(allEvents, now: now).sorted { $0.time > $1.time } }
    /// What the list shows: filtered and inside the visible part of the globe.
    var visibleEvents: [GeoEvent] { events.filter { viewport.contains($0.coordinate) } }

    var kp: [KpReading] { if case .kp(let v)? = snapshots[.swpcKp]?.payload { v } else { [] } }
    var aurora: [AuroraCell] { if case .aurora(let v)? = snapshots[.swpcAurora]?.payload { v } else { [] } }
    var orbits: [OrbitalElements] { if case .orbits(let v)? = snapshots[.celestrak]?.payload { v } else { [] } }

    func fetchedAt(_ source: SourceID) -> Date? { snapshots[source]?.fetchedAt }
    /// Age shown on map screens.
    var fetchedAt: Date? { fetchedAt(.usgs) }

    // MARK: Actions

    func load() async {
        if isDemo {
            // UI tests use this to check that data arriving after the map has loaded still shows.
            if ProcessInfo.processInfo.arguments.contains("-lateData") { try? await Task.sleep(for: .seconds(6)) }
            snapshots = DemoData.snapshots
            statuses = DemoData.statuses
            if places.isEmpty { places = DemoData.places }
            publishShared()
            return
        }
        for source in SourceID.allCases {
            if let cached = await service.cached(source) { snapshots[source] = cached }
        }
        await refresh(force: false)
    }

    func refresh(force: Bool) async {
        guard !isDemo, !isRefreshing else { return }
        isRefreshing = true
        defer { isRefreshing = false }
        let service = service
        await withTaskGroup(of: (SourceID, Snapshot?, SourceStatus).self) { group in
            for source in SourceID.allCases {
                group.addTask {
                    let (snapshot, status) = await service.refresh(source, force: force)
                    return (source, snapshot, status)
                }
            }
            for await (source, snapshot, status) in group {
                if let snapshot { snapshots[source] = snapshot }
                statuses[source] = status
            }
        }
        publishShared()
    }

    func select(_ event: GeoEvent) {
        selected = event
        focus = MapFocus(coordinate: event.coordinate, distance: 2_500_000)
    }

    var canAddPlace: Bool { isPro || places.count < Self.freePlaceLimit }

    /// Returns false and opens the paywall when the free limit is reached.
    @discardableResult
    func addPlace(_ place: WatchPlace) -> Bool {
        guard canAddPlace else { route = .paywall; return false }
        places.append(place)
        return true
    }

    func removePlaces(at offsets: IndexSet) { places.remove(atOffsets: offsets) }

    // MARK: Persistence

    private func publishShared() {
        // Widgets and intents get every earthquake, whatever the list is filtered to.
        // Before USGS has loaded, keep what they already have.
        let saved = snapshots[.usgs] == nil ? SharedStore.load() : nil
        let quakes = saved?.events ?? Array(events(from: .usgs).sorted { $0.time > $1.time }.prefix(2000))
        SharedStore.save(SharedState(events: quakes, places: places,
                                     fetchedAt: saved?.fetchedAt ?? fetchedAt, isPro: isPro, units: units))
    }

    private func persist<T: Encodable>(_ value: T, _ key: String) {
        defaults.set(try? JSONEncoder().encode(value), forKey: key)
    }

    private static func restore<T: Decodable>(_ defaults: UserDefaults, _ key: String) -> T? {
        defaults.data(forKey: key).flatMap { try? JSONDecoder().decode(T.self, from: $0) }
    }
}
