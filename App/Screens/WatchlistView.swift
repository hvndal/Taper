import SwiftUI
import PrismCore

struct WatchlistView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    ScreenHeader(title: String(localized: "Watchlist"))
                    FreshnessLabel(fetchedAt: model.fetchedAt, isOffline: model.isOffline, now: model.now)
                        .padding(.horizontal, Theme.margin)
                }
                IconButton(symbol: "plus", label: String(localized: "Add a place")) { add() }
                    .padding(.trailing, Theme.margin)
            }
            .padding(.vertical, 12)

            if model.places.isEmpty {
                EmptyState(image: "moon-horizon",
                           title: String(localized: "No places yet"),
                           message: String(localized: "Add a place to see the nearest earthquake to it."))
                PrismButton(String(localized: "Search for a place")) { model.route = .search }
                    .padding(Theme.margin)
            } else {
                List {
                    ForEach(model.places) { place in
                        Button {
                            model.focus = MapFocus(coordinate: place.coordinate, distance: 2_500_000)
                            model.lens = .earth
                        } label: {
                            row(place)
                        }
                        .pressable()
                        .accessibilityHint("Shows this place on the globe")
                        .listRowInsets(EdgeInsets())
                        .listRowSeparator(.hidden)
                        .listRowBackground(Theme.panel)
                    }
                    .onDelete { model.removePlaces(at: $0) }
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
            }
        }
        .background(Theme.panel)
    }

    private func add() {
        if model.canAddPlace {
            model.route = .addPlace(name: "", coordinate: model.viewport.center)
        } else {
            model.route = .paywall
        }
    }

    private func row(_ place: WatchPlace) -> some View {
        let status = Watch.status(for: place, events: model.weekQuakes)
        let loaded = model.fetchedAt != nil
        let strong = status.nearest?.isStrong ?? false
        let distance = status.nearestKm.map { Format.distance(km: $0, units: model.units) }
        let detail: String
        if !loaded {
            detail = String(localized: "Not loaded yet")
        } else if let event = status.nearest {
            let age = Format.age(from: event.time, to: model.now)
            detail = String(localized: "Magnitude \(Format.magnitude(event.magnitude)), \(age) ago")
        } else {
            detail = String(localized: "None in 7 days")
        }
        let large = typeSize.isAccessibilitySize
        let layout = large
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
            : AnyLayout(HStackLayout(spacing: 16))
        return layout {
            if !large { thumbnail(place) }
            VStack(alignment: .leading, spacing: 4) {
                Text(verbatim: place.name)
                    .font(.prismHeadline)
                    .foregroundStyle(Theme.primary)
                Text("Nearest earthquake")
                    .font(.prismLabel)
                    .foregroundStyle(Theme.secondary)
                Text(verbatim: detail)
                    .font(.prismLabel)
                    .foregroundStyle(Theme.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if loaded, let distance {
                Text(verbatim: distance)
                    .font(.prismData)
                    .foregroundStyle(strong ? Theme.signal : Theme.primary)
            }
        }
        .padding(.horizontal, Theme.margin)
        .padding(.vertical, 12)
        .contentShape(Rectangle())
        .overlay(alignment: .bottom) {
            Rectangle().fill(Theme.hairline).frame(height: 1).accessibilityHidden(true)
        }
        .accessibilityElement(children: .combine)
    }

    private func thumbnail(_ place: WatchPlace) -> some View {
        Theme.raised
            .frame(width: 88, height: 88)
            .overlay {
                if let image = place.image {
                    Image(image).resizable().scaledToFill()
                } else {
                    Marker(kind: .place, size: 20)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: Theme.controlRadius))
            .accessibilityHidden(true)
    }
}
