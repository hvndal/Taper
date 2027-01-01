import SwiftUI
import MapKit
import PrismCore

struct SearchView: View {
    @Environment(AppModel.self) private var model
    @State private var query = ""
    @State private var places: [PlaceResult] = []
    @State private var searching = false
    @State private var placeSearchFailed = false
    @FocusState private var focused: Bool

    private struct PlaceResult: Identifiable {
        let id = UUID()
        let name: String
        let detail: String
        let coordinate: Coordinate
    }

    private var term: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }

    private var matchingEvents: [GeoEvent] {
        guard !term.isEmpty else { return [] }
        let matches = (model.allEvents + model.notices).filter {
            $0.title.localizedStandardContains(term)
                || ScreenText.kindName($0.kind).localizedStandardContains(term)
        }
        return Array(matches.sorted { $0.time > $1.time }.prefix(30))
    }

    private var matchingStraits: [Chokepoint] {
        guard !term.isEmpty else { return Catalog.chokepoints }
        return Catalog.chokepoints.filter {
            $0.name.localizedStandardContains(term) || $0.connects.localizedStandardContains(term)
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            searchBar
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(places) { place in
                        placeRow(place)
                    }
                    ForEach(matchingEvents) { event in
                        Button {
                            model.select(event)
                            model.route = .eventDetail(event)
                        } label: {
                            EventRow(event: event, units: model.units, now: model.now)
                        }
                        .pressable()
                    }
                    if !matchingStraits.isEmpty {
                        SectionLabel(String(localized: "Straits and canals"))
                        ForEach(matchingStraits) { strait in
                            Button {
                                model.focus = MapFocus(coordinate: strait.coordinate, distance: 1_500_000)
                                model.route = .chokepoint(strait)
                            } label: {
                                LinkRow(symbol: "diamond", title: strait.name)
                            }
                            .pressable()
                        }
                    }
                    status
                }
            }
            .scrollDismissesKeyboard(.immediately)
        }
        .background(Theme.panel)
        .onAppear { focused = true }
        .task(id: term) { await searchPlaces(term) }
    }

    private var searchBar: some View {
        HStack(spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(Theme.tertiary)
                    .accessibilityHidden(true)
                TextField("Place, event or strait", text: $query)
                    .focused($focused)
                    .submitLabel(.search)
                    .autocorrectionDisabled()
                    .foregroundStyle(Theme.primary)
            }
            .font(.prismBody)
            .padding(.horizontal, 12)
            .frame(minHeight: 44)
            .background(Theme.raised, in: RoundedRectangle(cornerRadius: Theme.controlRadius))
            .overlay(RoundedRectangle(cornerRadius: Theme.controlRadius).strokeBorder(Theme.strong))
            PrismButton(String(localized: "Cancel"), style: .quiet) { model.route = nil }
        }
        .padding(.horizontal, Theme.margin)
        .padding(.vertical, 12)
    }

    @ViewBuilder
    private var status: some View {
        if searching {
            ShimmerRow()
        } else if placeSearchFailed {
            message(String(localized: "Place search is not available right now."))
        } else if !term.isEmpty && places.isEmpty && matchingEvents.isEmpty && matchingStraits.isEmpty {
            message(String(localized: "Nothing matches “\(term)”."))
        }
    }

    private func message(_ text: String) -> some View {
        Text(verbatim: text)
            .font(.prismBody)
            .foregroundStyle(Theme.secondary)
            .padding(Theme.margin)
    }

    private func placeRow(_ place: PlaceResult) -> some View {
        HStack(spacing: 8) {
            Button {
                model.focus = MapFocus(coordinate: place.coordinate, distance: 3_000_000)
                model.lens = .earth
                model.route = nil
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: "mappin.and.ellipse")
                        .foregroundStyle(Theme.secondary)
                        .frame(width: 20)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(verbatim: place.name)
                            .font(.prismBodyStrong)
                            .foregroundStyle(Theme.primary)
                        Text(verbatim: place.detail)
                            .font(.prismLabel)
                            .foregroundStyle(Theme.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(.vertical, 12)
                .contentShape(Rectangle())
            }
            .pressable()
            IconButton(symbol: "bookmark", label: String(localized: "Watch \(place.name)")) {
                model.route = .addPlace(name: place.name, coordinate: place.coordinate)
            }
        }
        .padding(.horizontal, Theme.margin)
        .overlay(alignment: .bottom) {
            Rectangle().fill(Theme.hairline).frame(height: 1).accessibilityHidden(true)
        }
    }

    private func searchPlaces(_ text: String) async {
        places = []
        placeSearchFailed = false
        searching = false
        guard text.count >= 2 else { return }
        try? await Task.sleep(for: .milliseconds(350))
        guard !Task.isCancelled else { return }
        searching = true
        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = text
        request.resultTypes = [.address, .pointOfInterest]
        do {
            let response = try await MKLocalSearch(request: request).start()
            guard !Task.isCancelled else { return }
            places = response.mapItems.prefix(3).map { item in
                let coordinate = Coordinate(latitude: item.placemark.coordinate.latitude,
                                            longitude: item.placemark.coordinate.longitude)
                let name = item.name ?? text
                let area = WatchPlace(name: name, coordinate: coordinate, radiusKm: 500)
                let count = Watch.status(for: area, events: model.weekQuakes).inside.count
                let radius = Format.distance(km: 500, units: model.units)
                return PlaceResult(name: name,
                                   detail: String(localized: "Earthquakes within \(radius): \(count)"),
                                   coordinate: coordinate)
            }
        } catch {
            guard !Task.isCancelled else { return }
            // "No such place" is an empty result, not a failure.
            placeSearchFailed = (error as? MKError)?.code != .placemarkNotFound
        }
        searching = false
    }
}
