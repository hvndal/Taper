import AppIntents
import Foundation
import PrismCore

struct LatestStrongQuakeIntent: AppIntent {
    static var title: LocalizedStringResource = "Latest strong earthquake"
    static var description = IntentDescription("The most recent earthquake of magnitude 6 or more in the past week, from USGS.")

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let stored = SharedStore.load()
        let fetched = await SharedStore.fetchQuakes()
        guard let events = fetched ?? stored?.events else {
            return .result(dialog: "Prism could not reach USGS and has no saved earthquakes.")
        }
        let now = Date()
        let recent = SharedStore.recent(events, now: now)
        let note = fetched == nil ? " This is saved data; USGS could not be reached." : ""
        if let quake = recent.filter(\.isStrong).max(by: { $0.time < $1.time }) {
            let text = "Magnitude \(Format.magnitude(quake.magnitude)), \(SharedStore.shortPlace(quake.title)), "
                + "\(Format.ago(from: quake.time, to: now)).\(note)"
            return .result(dialog: IntentDialog(stringLiteral: text))
        }
        if let largest = SharedStore.strongest(in: recent, now: now) {
            let text = "No earthquake of magnitude 6 or more in the past 7 days. The largest was "
                + "\(Format.magnitude(largest.magnitude)), \(SharedStore.shortPlace(largest.title)), "
                + "\(Format.ago(from: largest.time, to: now)).\(note)"
            return .result(dialog: IntentDialog(stringLiteral: text))
        }
        return .result(dialog: IntentDialog(stringLiteral: "No earthquakes found for the past 7 days.\(note)"))
    }
}

struct PlaceEntity: AppEntity {
    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Watched place"
    static var defaultQuery = PlaceEntityQuery()

    var id: UUID
    var name: String

    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(name)") }
}

struct PlaceEntityQuery: EntityQuery {
    func entities(for identifiers: [UUID]) async throws -> [PlaceEntity] {
        all().filter { identifiers.contains($0.id) }
    }

    func suggestedEntities() async throws -> [PlaceEntity] { all() }

    private func all() -> [PlaceEntity] {
        (SharedStore.load()?.places ?? []).map { PlaceEntity(id: $0.id, name: $0.name) }
    }
}

struct CheckPlaceIntent: AppIntent {
    static var title: LocalizedStringResource = "Check a watched place"
    static var description = IntentDescription("Earthquakes near a place on your Prism watchlist, from USGS.")

    @Parameter(title: "Place")
    var place: PlaceEntity?

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let stored = SharedStore.load()
        let places = stored?.places ?? []
        guard let chosen = places.first(where: { $0.id == place?.id }) ?? places.first else {
            return .result(dialog: "Add a place to your watchlist in Prism first.")
        }
        let fetched = await SharedStore.fetchQuakes()
        guard let events = fetched ?? stored?.events else {
            return .result(dialog: "Prism could not reach USGS and has no saved earthquakes.")
        }
        let now = Date()
        let units = stored?.units ?? .metric
        let status = Watch.status(for: chosen, events: SharedStore.recent(events, now: now))
        let radius = Format.distance(km: chosen.radiusKm, units: units)
        var text: String
        if status.inside.isEmpty {
            text = "\(chosen.name): no earthquakes within \(radius) in the past 7 days."
        } else {
            let count = status.inside.count
            text = "\(chosen.name): \(count) \(count == 1 ? "earthquake" : "earthquakes") within \(radius) in the past 7 days."
        }
        if let nearest = status.nearest, let km = status.nearestKm {
            text += " The nearest was magnitude \(Format.magnitude(nearest.magnitude)), "
                + "\(Format.distance(km: km, units: units)) away, \(Format.ago(from: nearest.time, to: now))."
        }
        if fetched == nil { text += " This is saved data; USGS could not be reached." }
        return .result(dialog: IntentDialog(stringLiteral: text))
    }
}

struct PrismShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: LatestStrongQuakeIntent(),
                    phrases: ["Latest strong earthquake in \(.applicationName)"],
                    shortTitle: "Latest strong earthquake",
                    systemImageName: "waveform.path.ecg")
        AppShortcut(intent: CheckPlaceIntent(),
                    phrases: ["Check a watched place in \(.applicationName)"],
                    shortTitle: "Check a watched place",
                    systemImageName: "bookmark")
    }
}
