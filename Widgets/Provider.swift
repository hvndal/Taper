import AppIntents
import PrismCore
import WidgetKit

struct QuakeEntry: TimelineEntry {
    let date: Date
    /// Earthquakes of the past seven days, newest first.
    let quakes: [GeoEvent]
    let places: [WatchPlace]
    let isPro: Bool
    let units: UnitSystem
    /// When the earthquakes were received; nil when there is no data at all.
    let fetchedAt: Date?
    var placeID: UUID? = nil

    /// Shown only redacted in the widget gallery. Holds no data.
    static let empty = QuakeEntry(date: .now, quakes: [], places: [], isPro: false, units: .metric, fetchedAt: nil)

    var place: WatchPlace? { places.first { $0.id == placeID } ?? places.first }

    static func load(placeID: UUID? = nil) async -> QuakeEntry {
        let stored = SharedStore.load()
        let fetched = await SharedStore.fetchQuakes()
        let now = Date()
        let events = fetched ?? stored?.events ?? []
        return QuakeEntry(date: now,
                          quakes: SharedStore.recent(events, now: now).sorted { $0.time > $1.time },
                          places: stored?.places ?? [],
                          isPro: stored?.isPro ?? false,
                          units: stored?.units ?? .metric,
                          fetchedAt: fetched != nil ? now : stored?.fetchedAt,
                          placeID: placeID)
    }

    /// The same data re-dated each half hour so ages stay true until the next fetch.
    func timeline() -> Timeline<QuakeEntry> {
        let entries = (0..<4).map { step in
            QuakeEntry(date: date.addingTimeInterval(Double(step) * 1800), quakes: quakes, places: places,
                       isPro: isPro, units: units, fetchedAt: fetchedAt, placeID: placeID)
        }
        return Timeline(entries: entries, policy: .after(date.addingTimeInterval(1800)))
    }
}

struct QuakeProvider: TimelineProvider {
    func placeholder(in context: Context) -> QuakeEntry { .empty }

    func getSnapshot(in context: Context, completion: @escaping (QuakeEntry) -> Void) {
        Task { completion(await QuakeEntry.load()) }
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<QuakeEntry>) -> Void) {
        Task { completion(await QuakeEntry.load().timeline()) }
    }
}

// MARK: Choosing a watched place

struct WidgetPlace: AppEntity {
    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Watched place"
    static var defaultQuery = WidgetPlaceQuery()

    var id: UUID
    var name: String

    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(name)") }
}

struct WidgetPlaceQuery: EntityQuery {
    func entities(for identifiers: [UUID]) async throws -> [WidgetPlace] {
        all().filter { identifiers.contains($0.id) }
    }

    func suggestedEntities() async throws -> [WidgetPlace] { all() }

    private func all() -> [WidgetPlace] {
        (SharedStore.load()?.places ?? []).map { WidgetPlace(id: $0.id, name: $0.name) }
    }
}

struct PlaceSelectionIntent: WidgetConfigurationIntent {
    static var title: LocalizedStringResource = "Watched place"
    static var description = IntentDescription("Choose a place from your watchlist.")

    @Parameter(title: "Place")
    var place: WidgetPlace?
}

struct PlaceProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> QuakeEntry { .empty }

    func snapshot(for configuration: PlaceSelectionIntent, in context: Context) async -> QuakeEntry {
        await QuakeEntry.load(placeID: configuration.place?.id)
    }

    func timeline(for configuration: PlaceSelectionIntent, in context: Context) async -> Timeline<QuakeEntry> {
        await QuakeEntry.load(placeID: configuration.place?.id).timeline()
    }
}
