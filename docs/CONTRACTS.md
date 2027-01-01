# Prism build contracts

Every builder follows this file exactly. Types in `Core/Sources/PrismCore/Models.swift` already exist: use them, do not redeclare.

## Targets
- `Core/` Swift package `PrismCore`. Pure Foundation. MUST build and test on Linux (`import FoundationNetworking` under `#if canImport(FoundationNetworking)`; no CoreLocation, MapKit, SwiftUI, Combine, os.Logger).
- `App/` SwiftUI app, iOS 17.0+, Swift 5 language mode. `import PrismCore`.
- `Widgets/` WidgetKit extension. Shares `App/Design/Theme.swift` and `App/Services/SharedStore.swift` (added to both targets).
- No third-party dependencies. No server, accounts or API keys. Bundle id `com.hvndal.prism`, app group `group.com.hvndal.prism`.

## PrismCore public API
Feeds/ (owner: feeds builder). Each parser is `public enum XParser { public static func parse(_ data: Data) throws -> ... }`:
USGSParser, EONETParser, NHCParser, NWSParser, FIRMSParser (kind .heat, caps to the `limit:` highest-FRP rows, default 1500), GDACSParser (RSS via XMLParser; `import FoundationXML` under canImport), KpParser -> [KpReading], AuroraParser -> [AuroraCell] (drop probability < 5), OMMParser -> [OrbitalElements] (CSV).
- `public struct Feed: Sendable { source: SourceID; urls: [URL]; minInterval: TimeInterval; displayName: String; covers: String }` with `public static let all: [Feed]` and `Feed.for(_ source)`. USGS `summary/2.5_week.geojson`; EONET v3 `events?status=open&days=60`; FIRMS `noaa-20-viirs-c2/csv/J1_VIIRS_C2_Global_24h.csv` then `noaa-21-viirs-c2/csv/J2_VIIRS_C2_Global_24h.csv` as fallback (Suomi NPP is empty); NHC CurrentStorms.json; NWS `alerts/active?status=actual&severity=Extreme,Severe` (no `limit` parameter; needs a User-Agent `Prism/1.0`); GDACS `https://www.gdacs.org/xml/rss.xml`; SWPC `products/noaa-planetary-k-index.json` (array of objects time_tag/Kp) and `json/ovation_aurora_latest.json` ([lon,lat,prob]); CelesTrak `gp.php?GROUP=stations&FORMAT=csv` and `GROUP=visual`, at most every 2 hours.
- `public enum Payload: Codable, Sendable { case events([GeoEvent]), kp([KpReading]), aurora([AuroraCell]), orbits([OrbitalElements]) }`
- `public struct Snapshot: Codable, Sendable { source; payload; fetchedAt: Date; etag: String?; lastModified: String? }`
- `public actor CacheStore { init(directory: URL); load(_ source) -> Snapshot?; save(_ snapshot) throws; sizeInBytes() -> Int; clear() }`
- `public protocol HTTPClient: Sendable { func get(_ url: URL, etag: String?, lastModified: String?) async throws -> HTTPResult }`; `HTTPResult { status: Int; data: Data; etag; lastModified }`; `URLSessionClient: HTTPClient`.
- `public enum SourceHealth: String, Codable, Sendable { case never, fresh, stale, failing }`
- `public struct SourceStatus: Sendable, Identifiable { id: SourceID; health; fetchedAt: Date?; message: String? }`
- `public actor FeedService { init(client: HTTPClient, cache: CacheStore, now: @Sendable () -> Date); cached(_ source) async -> Snapshot?; refresh(_ source, force: Bool) async -> (Snapshot?, SourceStatus) }` — conditional GET, 304 keeps data and updates fetchedAt, minimum interval respected unless forced (CelesTrak never forced below 2 h), exponential backoff on failure, never throws away cached data, tries `urls` in order when one is empty or fails.

Analysis (owner: logic builder):
- `public enum Geo { distanceKm(_:_:) -> Double; bearing; normalizeLongitude }`
- `public struct Viewport: Equatable, Sendable { center: Coordinate; latitudeSpan; longitudeSpan; static world; contains(_ c) -> Bool }` (antimeridian safe; world contains everything)
- `public struct EventFilter: Codable, Equatable, Sendable { kinds: Set<EventKind>; minimumMagnitude: Double = 4.5; maxAgeDays: Int = 7; static default; apply(_ events, now) -> [GeoEvent] }` (magnitude floor applies to quakes only; age limit does not apply to volcano/ice/storm/alert open events)
- `public enum Orbit { position(of: OrbitalElements, at: Date) -> SatellitePosition; groundTrack(of:from:minutes:step:) -> [Coordinate] }` two-body + J2 secular rates, GMST rotation. Approximate; UI says so.
- `public enum Replay { window(events, end: Date, hours: Int = 72) -> [GeoEvent]; hourlyCounts(...) -> [Int]; visible(events, at: Date, trailHours: Int = 6) -> [GeoEvent] }`
- `public enum Watch { struct Status { nearest: GeoEvent?; nearestKm: Double?; inside: [GeoEvent] }; status(for: WatchPlace, events: [GeoEvent]) -> Status; newMatches(places:events:seen: Set<String>) -> [(WatchPlace, GeoEvent)] }` quakes only for distances.
- `public enum Summary { region(name: String, events: [GeoEvent], now: Date) -> [String] }` plain-English sentences, correct singular/plural.
- `public enum Format { magnitude(_), distance(km:, units: UnitSystem), age(from:to:) -> "38 h"/"5 d"/"4 min", ago(...), depth(km:units:), coordinate(_) }`; `public enum UnitSystem: String, Codable, CaseIterable { metric, imperial }`
- `public enum Catalog { chokepoints: [Chokepoint] (Suez: length 193 km, max depth 24 m, opened 1869 are verified; others no facts unless you verify them from an authoritative source) ; plateBoundaries() -> [[Coordinate]] (loads Resources/plates.json, already provided as [[[lon,lat],...],...]) }`

## App
`App/Model/AppModel.swift` (owner: lead, ALREADY WRITTEN — read it; do not edit).
`App/Design/Theme.swift`, `Components.swift`, `Motion.swift`, `Haptics.swift` (owner: design builder):
- `enum Theme { static let space, panel, raised, selected, inverse, primary, secondary, tertiary, inversePrimary, hairline, strong, signal: Color }` dynamic dark/light. Dark: 000000,0E1013,16191D,23272D,F6F7F9,F6F7F9,A3ACB7,7C8692,0E1013,23272D,343A42,F0A04B. Light: E6E8EB,FFFFFF,F4F5F6,E6E8EB,0E1013,0E1013,434A53,5C6570,FFFFFF,D3D7DC,5C6570,9A5200. `Theme.controlRadius = 4`, `sheetRadius = 10`.
- Type uses Dynamic Type text styles (never fixed sizes except the big figure via @ScaledMetric). `extension Font { prismDisplay, prismTitle, prismHeadline, prismBody, prismBodyStrong, prismData, prismLabel, prismLabelStrong, prismCaption }`
- Components: `EventRow(event: GeoEvent, units: UnitSystem, now: Date)` (wraps to large layout at accessibility sizes); `InfoRow(label:value:)`; `LinkRow(symbol:title:value:)`; `PrismButton(_ title, style: .primary/.secondary/.quiet, action)`; `IconButton(symbol:label:action)`; `FilterChip(title:isOn:action)`; `FreshnessLabel(fetchedAt: Date?, isOffline: Bool, now: Date)`; `SectionLabel(_)`; `ScreenHeader(title:subtitle:)`; `MarkerShape(kind: MarkerKind)` with `enum MarkerKind { quake, volcano, fire, strait, place, storm, satellite, alert }`; `Marker(kind:selected:size:)`; `ShimmerRow()`; `EmptyState(image:title:message:)`.
- `Motion`: feel is "Quiet/Crisp": 140/220/340 ms, no bounce on screens, press scale 0.97, all movement replaced by 200 ms fades under Reduce Motion (`Motion.animation(_:reduceMotion:)`). App's own motion idea: a thin ring spreading outward like a seismic wave, used for selection, a newly arrived strong quake, and refresh completion. Provide `PulseRing(active:)` (finite, never loops beside text) and `.pressable()`.

Screens take `@Environment(AppModel.self)`. Navigation: `model.route` sheet/push enum defined in AppModel. SF Symbols only for icons. Strings are plain `Text("…")` literals (String Catalog picks them up). Every interactive element has an accessibility label; color is never the only signal.

## Also required by AppModel (owners in brackets)
- [services builder] `App/Services/SharedStore.swift`: `struct SharedState: Codable { events: [GeoEvent]; places: [WatchPlace]; fetchedAt: Date?; isPro: Bool; units: UnitSystem }` and `enum SharedStore { static func save(_:); static func load() -> SharedState? }` (app group container, falls back to caches dir; reloads widget timelines under `#if canImport(WidgetKit)`). `App/Services/Store.swift` (StoreKit 2, one non-consumable `com.hvndal.prism.pro`, sets `model.isPro`), `Notifications.swift` (opt-in local notifications for `Watch.newMatches`, never called an emergency alert), `BackgroundRefresh.swift` (BGAppRefreshTask id `com.hvndal.prism.refresh`), `Intents.swift` (App Intents/Shortcuts: "Latest strong earthquake", "Check a watched place"), `ShareCard.swift` (renders an event to an image with ImageRenderer).
- [services builder] `App/Model/DemoData.swift`: `enum DemoData { static let now: Date; static let snapshots: [SourceID: Snapshot]; static let statuses: [SourceID: SourceStatus]; static let places: [WatchPlace] }` built from JSON files in `App/Resources/Demo/` that are trimmed real feed responses parsed with the PrismCore parsers. now = 2027-01-01T16:45:00Z.

## Screens
- [shell builder] `App/PrismApp.swift` (@main, loads model, scene phase refresh, deep link `prism://`, launch argument `-screen <name>` for UI tests: welcome, choose, earth, sky, grid, pulse, watchlist, detail, chokepoint, search, layers, settings, sources, paywall, replay, summary, addplace), `Screens/RootView.swift` (onboarding gate; globe + custom 3-detent bottom sheet with detents collapsed/half/full + lens bar; presents `model.route`), `Screens/EarthSheet.swift`, `SkyView.swift`, `GridSheet.swift`, `PulseView.swift`, `ReplayView.swift`, `OnboardingViews.swift` (WelcomeView, ChooseView), `Globe/GlobeView.swift` (UIViewRepresentable MKMapView, `MKImageryMapConfiguration(elevationStyle: .realistic)`, annotation views hosting the marker shapes with clustering, plate polylines, chokepoints, places, satellites and aurora by lens, reports `model.viewport` on region change, flies to `model.focus`, no fly-over under Reduce Motion).
- [screens builder] `Screens/EventDetailView.swift`, `ChokepointDetailView.swift`, `SearchView.swift` (events, straits, MKLocalSearch places), `LayersView.swift`, `WatchlistView.swift`, `AddPlaceView.swift`, `SettingsView.swift`, `SourcesView.swift`, `PaywallView.swift`, `TextSummaryView.swift`. Each is `struct XView: View` with an init matching its Route payload: EventDetailView(event:), ChokepointDetailView(chokepoint:), AddPlaceView(name:coordinate:), others no-arg.

## Images (asset catalog names, provided by lead)
welcome, suez, gibraltar, hormuz, istanbul, java, karangetang, volcano-ash, hurricane, aurora, citylights, smoke, etna, moon-horizon, sea-ice, globe-indonesia.

## Rules
- Only write files you own. Do not run git commands. Do not edit Models.swift or AppModel.swift; if a contract is impossible, say so in your report.
- Free: all hazard information. Pro ($6.99 one-time): unlimited watch places, replay, widgets for watched places.
