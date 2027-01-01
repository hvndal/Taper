import Foundation
import PrismCore
import UserNotifications

/// Opt-in local notifications about earthquakes near watched places.
/// These depend on background refresh, which iOS schedules when it chooses. They are not emergency alerts.
enum Notifications {
    private static let seenKey = "notifiedEventIDs"

    static func requestPermission() async -> Bool {
        (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) ?? false
    }

    @MainActor
    static func check(model: AppModel) async {
        guard model.notificationsEnabled, !model.isDemo else { return }
        let center = UNUserNotificationCenter.current()
        let settings = await center.notificationSettings()
        guard settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional else { return }

        var seen = UserDefaults.standard.stringArray(forKey: seenKey) ?? []
        // Only the past day, so that turning notifications on does not replay the whole week.
        let now = model.now
        let recent = model.events.filter { now.timeIntervalSince($0.time) < 86_400 }
        let places = model.isPro ? model.places : Array(model.places.prefix(AppModel.freePlaceLimit))
        let matches = Watch.newMatches(places: places, events: recent, seen: Set(seen))
            .sorted { $0.1.time > $1.1.time }

        var sent = Set<String>()
        for (place, event) in matches where !sent.contains(event.id) {
            sent.insert(event.id)
            seen.append(event.id)
            // A burst of aftershocks should not bury the lock screen.
            guard sent.count <= 3 else { continue }
            let km = Geo.distanceKm(place.coordinate, event.coordinate)
            let content = UNMutableNotificationContent()
            content.title = "Magnitude \(Format.magnitude(event.magnitude)) near \(place.name)"
            content.body = "\(Format.distance(km: km, units: model.units)) away, "
                + "\(Format.ago(from: event.time, to: now)). "
                + "\(SharedStore.shortPlace(event.title)). Not an emergency alert."
            content.sound = .default
            let request = UNNotificationRequest(identifier: event.id, content: content, trigger: nil)
            try? await center.add(request)
        }
        UserDefaults.standard.set(Array(seen.suffix(500)), forKey: seenKey)
    }
}
