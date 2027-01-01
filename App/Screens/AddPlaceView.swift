import SwiftUI
import MapKit
import PrismCore

struct AddPlaceView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var name: String
    @State private var suggestion: String?
    @State private var coordinate: Coordinate
    @State private var radius: Double = 300
    @State private var camera: MapCameraPosition

    init(name: String, coordinate: Coordinate) {
        _name = State(initialValue: name)
        _coordinate = State(initialValue: coordinate)
        _camera = State(initialValue: Self.position(coordinate, radiusKm: 300))
    }

    private static func position(_ coordinate: Coordinate, radiusKm: Double) -> MapCameraPosition {
        let center = CLLocationCoordinate2D(latitude: min(max(coordinate.latitude, -75), 75),
                                            longitude: coordinate.longitude)
        return .region(MKCoordinateRegion(center: center,
                                          latitudinalMeters: radiusKm * 2600,
                                          longitudinalMeters: radiusKm * 2600))
    }

    /// The typed name, else the looked-up one, else the coordinates.
    private var finalName: String {
        let typed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return typed.isEmpty ? (suggestion ?? Format.coordinate(coordinate)) : typed
    }

    var body: some View {
        VStack(spacing: 0) {
            map
            ScrollView { controls }
                .frame(maxHeight: 360)
                .scrollBounceBehavior(.basedOnSize)
        }
        .background(Theme.panel)
        .task(id: coordinate) { await lookUpName() }
    }

    private var map: some View {
        Map(position: $camera, interactionModes: [.pan, .zoom]) {
            MapCircle(center: coordinate.clLocation, radius: radius * 1000)
                .foregroundStyle(Color.white.opacity(0.08))
                .stroke(Color.white, lineWidth: 1.5)
        }
        .mapStyle(.imagery(elevation: .flat))
        .onMapCameraChange(frequency: .continuous) { context in
            coordinate = Coordinate(latitude: context.region.center.latitude,
                                    longitude: context.region.center.longitude)
        }
        .overlay {
            Marker(kind: .place, selected: true, size: 20)
                .environment(\.colorScheme, .dark)
                .allowsHitTesting(false)
        }
        .overlay(alignment: .topLeading) {
            IconButton(symbol: "xmark", label: String(localized: "Close")) { model.route = nil }
                .padding(Theme.margin)
        }
        .accessibilityLabel(Text("Map. Drag to move the watched area."))
    }

    private var controls: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 4) {
                TextField(suggestion ?? String(localized: "Name this place"), text: $name)
                    .font(.prismTitle)
                    .foregroundStyle(Theme.primary)
                    .submitLabel(.done)
                    .accessibilityLabel("Place name")
                Text("Drag the map or use the slider.")
                    .font(.prismLabel)
                    .foregroundStyle(Theme.secondary)
            }
            .padding(Theme.margin)
            InfoRow(label: String(localized: "Radius"), value: Format.distance(km: radius, units: model.units))
            Slider(value: $radius, in: 100...1000, step: 50) {
                Text("Radius")
            } onEditingChanged: { editing in
                if !editing {
                    // No camera movement under Reduce Motion.
                    withAnimation(reduceMotion ? nil : Motion.standard) {
                        camera = Self.position(coordinate, radiusKm: radius)
                    }
                }
            }
            .tint(Theme.primary)
            .accessibilityValue(Text(verbatim: Format.distance(km: radius, units: model.units)))
            .padding(.horizontal, Theme.margin)
            .padding(.vertical, 8)
            InfoRow(label: String(localized: "Inside now"), value: insideNow)
            PrismButton(String(localized: "Add to watchlist")) { save() }
                .padding(.horizontal, Theme.margin)
                .padding(.top, 16)
            Text("Prism checks when iOS allows it. It is not an emergency alert.")
                .font(.prismLabel)
                .foregroundStyle(Theme.tertiary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(Theme.margin)
        }
    }

    private var insideNow: String {
        guard model.fetchedAt != nil else { return String(localized: "Not loaded yet") }
        let place = WatchPlace(name: "", coordinate: coordinate, radiusKm: radius)
        let count = Watch.status(for: place, events: model.weekQuakes).inside.count
        return count == 0 ? String(localized: "No earthquakes in 7 days")
            : String(localized: "\(count) earthquakes in 7 days")
    }

    private func save() {
        let place = WatchPlace(name: finalName, coordinate: coordinate, radiusKm: radius)
        // When the free limit is reached, addPlace opens the paywall itself.
        if model.addPlace(place) {
            Haptics.success()
            model.route = nil
        }
    }

    private func lookUpName() async {
        try? await Task.sleep(for: .milliseconds(700))
        guard !Task.isCancelled else { return }
        let location = CLLocation(latitude: coordinate.latitude, longitude: coordinate.longitude)
        let found = try? await CLGeocoder().reverseGeocodeLocation(location)
        guard !Task.isCancelled else { return }
        let mark = found?.first
        let parts = [mark?.locality ?? mark?.administrativeArea, mark?.country].compactMap { $0 }
        suggestion = parts.isEmpty ? mark?.ocean : parts.joined(separator: ", ")
    }
}
