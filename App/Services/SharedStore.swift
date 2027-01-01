// Compiled into both the app and the widget extension.
import Foundation
import PrismCore
#if canImport(WidgetKit)
import WidgetKit
#endif

/// What the app hands to its widgets and App Intents.
struct SharedState: Codable {
    var events: [GeoEvent]
    var places: [WatchPlace]
    var fetchedAt: Date?
    var isPro: Bool
    var units: UnitSystem
}

enum SharedStore {
    static let appGroup = "group.com.hvndal.prism"

    private static var fileURL: URL {
        let manager = FileManager.default
        let directory = manager.containerURL(forSecurityApplicationGroupIdentifier: appGroup)
            ?? manager.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        return directory.appendingPathComponent("shared-state.json")
    }

    static func save(_ state: SharedState) {
        guard let data = try? JSONEncoder().encode(state) else { return }
        try? data.write(to: fileURL, options: .atomic)
        #if canImport(WidgetKit)
        WidgetCenter.shared.reloadAllTimelines()
        #endif
    }

    static func load() -> SharedState? {
        guard let data = try? Data(contentsOf: fileURL) else { return nil }
        return try? JSONDecoder().decode(SharedState.self, from: data)
    }

    /// Earthquakes of magnitude 2.5 and above from the past week, straight from USGS.
    /// Used by widgets and App Intents, which run without the app. Returns nil when unreachable.
    static func fetchQuakes() async -> [GeoEvent]? {
        guard let url = URL(string: "https://earthquake.usgs.gov/earthquakes/feed/v1.0/summary/2.5_week.geojson") else {
            return nil
        }
        var request = URLRequest(url: url)
        request.timeoutInterval = 20
        request.setValue("Prism/1.0", forHTTPHeaderField: "User-Agent")
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200,
              let events = try? USGSParser.parse(data) else { return nil }
        return events
    }

    /// The strongest earthquake of the past seven days; the most recent one wins a tie.
    static func strongest(in quakes: [GeoEvent], now: Date) -> GeoEvent? {
        recent(quakes, now: now).max { a, b in
            let left = a.magnitude ?? 0, right = b.magnitude ?? 0
            return left == right ? a.time < b.time : left < right
        }
    }

    static func recent(_ events: [GeoEvent], now: Date, days: Double = 7) -> [GeoEvent] {
        events.filter { $0.kind == .quake && now.timeIntervalSince($0.time) <= days * 86_400 }
    }

    /// "M 6.0 - 144 km S of Boyolangu, Indonesia" becomes "S of Boyolangu, Indonesia".
    static func shortPlace(_ title: String) -> String {
        var text = title
        if text.hasPrefix("M "), let dash = text.range(of: " - ") {
            text = String(text[dash.upperBound...])
        }
        if let prefix = text.range(of: "^[0-9]+ ?km ", options: .regularExpression) {
            text.removeSubrange(prefix)
        }
        return text
    }
}
