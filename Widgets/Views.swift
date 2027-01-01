import PrismCore
import SwiftUI
import UIKit
import WidgetKit

/// The home screen widgets are always dark, like the globe they show.
private extension View {
    func prismWidgetBackground() -> some View {
        environment(\.colorScheme, .dark)
            .containerBackground(for: .widget) { Color.black }
    }
}

/// The bundled globe picture with earthquakes placed on it.
struct GlobeArt: View {
    let quakes: [GeoEvent]

    var body: some View {
        Image("globe-indonesia")
            .resizable()
            .aspectRatio(1, contentMode: .fit)
            .overlay {
                GeometryReader { proxy in
                    ForEach(quakes) { quake in
                        if let point = GlobeProjection.point(quake.coordinate) {
                            Circle()
                                .strokeBorder(quake.isStrong ? Theme.signal : Color.white, lineWidth: 1.2)
                                .overlay(Circle().fill(quake.isStrong ? Theme.signal : Color.white).padding(3))
                                .frame(width: quake.isStrong ? 11 : 8, height: quake.isStrong ? 11 : 8)
                                .position(x: point.x * proxy.size.width, y: point.y * proxy.size.height)
                        }
                    }
                }
            }
            .accessibilityHidden(true)
    }
}

/// Maps a coordinate onto `globe-indonesia`. The constants were fitted to coastlines in that image
/// (about 1 % error), so replace them if the picture changes.
enum GlobeProjection {
    static func point(_ c: Coordinate) -> CGPoint? {
        let lat = c.latitude * .pi / 180
        let lat0 = -5.46 * .pi / 180
        let delta = (c.longitude - 122.80) * .pi / 180
        let k = 0.0741
        let facing = sin(lat0) * sin(lat) + cos(lat0) * cos(lat) * cos(delta)
        guard facing > 0.3 else { return nil } // far side, or too close to the edge to place well
        let scale = (1 - k * k).squareRoot() / (1 - k * facing)
        let x = cos(lat) * sin(delta)
        let y = cos(lat0) * sin(lat) - sin(lat0) * cos(lat) * cos(delta)
        return CGPoint(x: (519.7 * scale * x + 602.9) / 1200, y: (591.8 - 519.7 * scale * y) / 1200)
    }
}

private func largest(_ quakes: [GeoEvent], _ count: Int) -> [GeoEvent] {
    Array(quakes.sorted { a, b in
        let left = a.magnitude ?? 0, right = b.magnitude ?? 0
        return left == right ? a.time > b.time : left > right
    }.prefix(count))
}

private func eventLink(_ quake: GeoEvent) -> URL {
    // Appending a path component escapes anything a feed id might contain.
    URL(string: "prism://event")!.appendingPathComponent(quake.id)
}

// MARK: Strongest

struct StrongestView: View {
    @Environment(\.widgetFamily) private var family
    let entry: QuakeEntry

    private var quake: GeoEvent? { SharedStore.strongest(in: entry.quakes, now: entry.date) }

    var body: some View {
        switch family {
        case .accessoryCircular: circular
        default: small
        }
    }

    private var circular: some View {
        ZStack {
            AccessoryWidgetBackground()
            VStack(spacing: 0) {
                Text(Format.magnitude(quake?.magnitude)).font(.title3.weight(.semibold))
                if let quake {
                    Text(Format.age(from: quake.time, to: entry.date)).font(.caption2)
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
        .containerBackground(for: .widget) { Color.clear }
        .widgetURL(link)
    }

    private var small: some View {
        ZStack(alignment: .bottomLeading) {
            GlobeArt(quakes: largest(entry.quakes, 12))
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                .scaleEffect(1.3, anchor: .top)
            LinearGradient(colors: [.clear, .black.opacity(0.9)], startPoint: .center, endPoint: .bottom)
            VStack(alignment: .leading, spacing: 1) {
                if let quake {
                    Text(Format.magnitude(quake.magnitude))
                        .font(.largeTitle)
                        .foregroundStyle(quake.isStrong ? Theme.signal : Color.white)
                    Text(SharedStore.shortPlace(quake.title))
                        .font(.footnote.weight(.medium))
                        .foregroundStyle(.white)
                        .lineLimit(2)
                    Text("Strongest, \(Format.ago(from: quake.time, to: entry.date))")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                } else {
                    Text("No earthquake data yet").font(.footnote).foregroundStyle(.white)
                }
            }
            .padding(14)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
        .prismWidgetBackground()
        .widgetURL(link)
    }

    private var link: URL? { quake.map(eventLink) ?? URL(string: "prism://earth") }

    private var spoken: String {
        guard let quake else { return "No earthquake data yet" }
        return "Strongest earthquake of the past seven days, magnitude \(Format.magnitude(quake.magnitude)), "
            + "\(SharedStore.shortPlace(quake.title)), \(Format.ago(from: quake.time, to: entry.date))"
    }
}

// MARK: Watched place

struct PlaceWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: QuakeEntry

    private struct Lines {
        var title: String
        var first: String
        var second: String
    }

    private var lines: Lines {
        let small = family == .systemSmall
        if !entry.isPro {
            return Lines(title: "Prism Pro", first: "Open Prism to unlock", second: "place widgets")
        }
        guard let place = entry.place else {
            return Lines(title: "No watched place", first: "Add one in Prism", second: "")
        }
        guard entry.fetchedAt != nil else {
            return Lines(title: place.name, first: "No earthquake data yet", second: "")
        }
        let status = Watch.status(for: place, events: entry.quakes)
        let radius = Format.distance(km: place.radiusKm, units: entry.units)
        let count = status.inside.count
        if small {
            let noun = count == 1 ? "earthquake" : "earthquakes"
            return Lines(title: place.name, first: count == 0 ? "No earthquakes" : "\(count) \(noun)",
                         second: "within \(radius), 7 days")
        }
        let first = count == 0 ? "None within \(radius)" : "\(count) within \(radius)"
        var second = "Past 7 days"
        if let nearest = status.nearest, let km = status.nearestKm {
            second = "Nearest \(Format.distance(km: km, units: entry.units)), M \(Format.magnitude(nearest.magnitude))"
        }
        return Lines(title: place.name, first: first, second: second)
    }

    /// Widgets have a small memory and archive budget, so the photo is scaled down first.
    private static func thumbnail(_ name: String) -> Image {
        if let small = UIImage(named: name)?.preparingThumbnail(of: CGSize(width: 600, height: 400)) {
            return Image(uiImage: small)
        }
        return Image(name)
    }

    var body: some View {
        let lines = self.lines
        let link = URL(string: entry.isPro ? "prism://watchlist" : "prism://paywall")
        if family == .accessoryRectangular {
            VStack(alignment: .leading, spacing: 1) {
                Text(lines.title).font(.headline).widgetAccentable()
                Text(lines.first)
                Text(lines.second)
            }
            .font(.caption)
            .lineLimit(1)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
            .containerBackground(for: .widget) { Color.clear }
            .widgetURL(link)
        } else {
            ZStack(alignment: .bottomLeading) {
                if entry.isPro, let image = entry.place?.image {
                    // The clear color takes the widget's size so a filled picture cannot stretch the layout.
                    Color.clear
                        .overlay { Self.thumbnail(image).resizable().scaledToFill() }
                        .clipped()
                        .accessibilityHidden(true)
                    LinearGradient(colors: [.clear, .black.opacity(0.9)], startPoint: .top, endPoint: .bottom)
                } else {
                    Color.clear
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(lines.title).font(.footnote.weight(.semibold)).foregroundStyle(.white)
                    Text(lines.first).font(.caption).foregroundStyle(.white)
                    Text(lines.second).font(.caption2).foregroundStyle(.secondary)
                }
                .padding(14)
            }
            .accessibilityElement(children: .combine)
            .prismWidgetBackground()
            .widgetURL(link)
        }
    }
}

// MARK: 72 hours

struct HistogramView: View {
    let entry: QuakeEntry

    var body: some View {
        let counts = Replay.hourlyCounts(entry.quakes, end: entry.date, hours: 72)
        let total = counts.reduce(0, +)
        let peak = max(counts.max() ?? 0, 1)
        let noun = total == 1 ? "quake" : "quakes"
        let summary = entry.fetchedAt == nil ? "No data yet" : "\(total) \(noun), M 2.5+"
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Text("Last 72 hours").font(.footnote.weight(.semibold))
                Spacer()
                Text(summary)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            GeometryReader { proxy in
                HStack(alignment: .bottom, spacing: 1) {
                    ForEach(counts.indices, id: \.self) { index in
                        Rectangle()
                            .fill(Color.white.opacity(counts[index] == 0 ? 0.15 : 0.8))
                            .frame(height: max(1, proxy.size.height * CGFloat(counts[index]) / CGFloat(peak)))
                    }
                }
                .frame(maxHeight: .infinity, alignment: .bottom)
            }
            HStack {
                Text("72 h ago")
                Spacer()
                if let fetched = entry.fetchedAt {
                    Text("Updated \(Format.ago(from: fetched, to: entry.date))")
                    Spacer()
                }
                Text("Now")
            }
            .font(.caption2)
            .foregroundStyle(.secondary)
        }
        .foregroundStyle(.white)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(entry.fetchedAt == nil
            ? "No earthquake data yet"
            : "\(total) earthquakes of magnitude 2.5 and above in the last 72 hours")
        .prismWidgetBackground()
        .widgetURL(URL(string: "prism://replay"))
    }
}

// MARK: Globe and list

struct GlobeWidgetView: View {
    let entry: QuakeEntry

    var body: some View {
        let top = largest(entry.quakes, 3)
        ZStack(alignment: .bottom) {
            GlobeArt(quakes: largest(entry.quakes, 16))
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            LinearGradient(colors: [.clear, .black.opacity(0.92)], startPoint: .center, endPoint: .bottom)
            VStack(alignment: .leading, spacing: 12) {
                if top.isEmpty {
                    Text("No earthquake data yet").font(.subheadline).foregroundStyle(.white)
                }
                ForEach(top) { quake in
                    Link(destination: eventLink(quake)) {
                        HStack(spacing: 10) {
                            Text(Format.magnitude(quake.magnitude))
                                .monospacedDigit()
                                .foregroundStyle(quake.isStrong ? Theme.signal : Color.white)
                            Text(SharedStore.shortPlace(quake.title)).foregroundStyle(.white).lineLimit(1)
                            Spacer(minLength: 4)
                            Text(Format.age(from: quake.time, to: entry.date)).foregroundStyle(.secondary)
                        }
                        .font(.subheadline)
                        .accessibilityElement(children: .combine)
                    }
                }
            }
            .padding(16)
        }
        .prismWidgetBackground()
        .widgetURL(URL(string: "prism://earth"))
    }
}
