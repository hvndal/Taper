import SwiftUI
import PrismCore

/// Straits and canals, each with the distance to the nearest recent earthquake.
struct GridSheet: View {
    let detent: SheetDetent

    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let points = detent == .full
            ? Catalog.chokepoints
            : Catalog.chokepoints.filter { model.viewport.contains($0.coordinate) }
        let weekAgo = model.now.addingTimeInterval(-7 * 86_400)
        let quakes = model.allEvents.filter { $0.kind == .quake && $0.time >= weekAgo }

        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                ScreenHeader(title: title(points.count), subtitle: subtitle(hasQuakes: !quakes.isEmpty))
                    .padding(.bottom, 12)
                if points.isEmpty {
                    Text("Turn the globe to bring a strait or canal into view.")
                        .font(.prismBody)
                        .foregroundStyle(Theme.secondary)
                        .padding(.horizontal, Theme.margin)
                }
                ForEach(points) { point in
                    row(point, nearest: quakes.map { Geo.distanceKm(point.coordinate, $0.coordinate) }.min())
                }
            }
        }
    }

    private func title(_ count: Int) -> String {
        let noun = count == 1 ? "strait or canal" : "straits and canals"
        return detent == .full ? "\(count) \(noun)" : "\(count) \(noun) in view"
    }

    private func subtitle(hasQuakes: Bool) -> String {
        if hasQuakes { return "Distance to the nearest earthquake, last 7 days" }
        if model.isRefreshing { return "Loading earthquakes" }
        return model.isOffline ? "Offline, no saved earthquakes to measure from" : "No earthquake data to measure from yet"
    }

    private func row(_ point: Chokepoint, nearest: Double?) -> some View {
        let distance = nearest.map { Format.distance(km: $0, units: model.units) }
        return Button {
            model.focus = MapFocus(coordinate: point.coordinate, distance: 1_500_000)
            model.route = .chokepoint(point)
        } label: {
            HStack(spacing: 12) {
                Image(systemName: Lens.grid.symbol)
                    .foregroundStyle(Theme.secondary)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text(verbatim: point.name)
                        .font(.prismBodyStrong)
                        .foregroundStyle(Theme.primary)
                    Text(verbatim: point.connects)
                        .font(.prismLabel)
                        .foregroundStyle(Theme.secondary)
                        .lineLimit(typeSize.isAccessibilitySize ? nil : 1)
                    if typeSize.isAccessibilitySize, let distance {
                        Text(verbatim: distance).font(.prismData).foregroundStyle(Theme.primary)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if !typeSize.isAccessibilitySize {
                    Text(verbatim: distance ?? "—")
                        .font(.prismData)
                        .foregroundStyle(Theme.primary)
                }
            }
            .padding(.horizontal, Theme.margin)
            .padding(.vertical, 14)
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .overlay(alignment: .bottom) { Rectangle().fill(Theme.hairline).frame(height: 1) }
            .contentShape(Rectangle())
        }
        .pressable()
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel("\(point.name), \(point.connects)")
        .accessibilityValue(distance.map { "Nearest earthquake \($0)" } ?? "")
        .accessibilityAction {
            model.route = .chokepoint(point)
        }
    }
}
