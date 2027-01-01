import SwiftUI
import MapKit
import PrismCore

struct ChokepointDetailView: View {
    let chokepoint: Chokepoint

    @Environment(AppModel.self) private var model

    init(chokepoint: Chokepoint) {
        self.chokepoint = chokepoint
    }

    var body: some View {
        ZStack(alignment: .top) {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    header
                    ScreenHeader(title: chokepoint.name, subtitle: chokepoint.connects)
                        .padding(.vertical, 20)
                    ForEach(chokepoint.facts, id: \.self) { fact in
                        InfoRow(label: localizedFact(fact.label), value: fact.value)
                    }
                    quakeRows
                    Text("Prism does not track ships. It shows natural events near the routes they use.")
                        .font(.prismLabel)
                        .foregroundStyle(Theme.tertiary)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, Theme.margin)
                        .padding(.vertical, 16)
                    credit
                }
                .padding(.bottom, 16)
            }
            .ignoresSafeArea(edges: .top)

            HStack {
                IconButton(symbol: "arrow.left", label: String(localized: "Back")) { model.route = nil }
                Spacer()
                IconButton(symbol: "bookmark", label: String(localized: "Watch this area")) {
                    model.route = .addPlace(name: chokepoint.name, coordinate: chokepoint.coordinate)
                }
            }
            .padding(.horizontal, Theme.margin)
            .padding(.top, 12)
        }
        .background(Theme.panel)
    }

    @ViewBuilder
    private var header: some View {
        if let image = chokepoint.image {
            PhotoHeader(name: image, height: 340)
        } else {
            Map(initialPosition: .region(MKCoordinateRegion(center: chokepoint.coordinate.clLocation,
                                                            latitudinalMeters: 600_000,
                                                            longitudinalMeters: 600_000)),
                interactionModes: []) {
                Annotation("", coordinate: chokepoint.coordinate.clLocation) {
                    Marker(kind: .strait, selected: true, size: 20)
                        .environment(\.colorScheme, .dark)
                }
            }
            .mapStyle(.imagery(elevation: .realistic))
            .frame(height: 340)
            .accessibilityHidden(true)
        }
    }

    private func localizedFact(_ label: String) -> String {
        switch label {
        case "Length": String(localized: "Length")
        case "Depth": String(localized: "Depth")
        case "Opened": String(localized: "Opened")
        default: label
        }
    }

    @ViewBuilder
    private var quakeRows: some View {
        let place = WatchPlace(name: chokepoint.name, coordinate: chokepoint.coordinate, radiusKm: 500)
        let status = Watch.status(for: place, events: model.weekQuakes)
        let loaded = model.fetchedAt != nil
        let radius = Format.distance(km: 500, units: model.units)
        let count: String = !loaded ? String(localized: "Not loaded yet")
            : status.inside.isEmpty ? String(localized: "None in 7 days")
            : String(localized: "\(status.inside.count) in 7 days")
        InfoRow(label: String(localized: "Earthquakes within \(radius)"), value: count)
        InfoRow(label: String(localized: "Nearest earthquake"),
                value: ScreenText.nearestQuake(status, loaded: loaded, units: model.units))
    }

    @ViewBuilder
    private var credit: some View {
        if chokepoint.image != nil, let url = URL(string: "https://eol.jsc.nasa.gov") {
            Link(destination: url) {
                LinkRow(symbol: "info.circle", title: String(localized: "Photo: NASA"),
                        value: String(localized: "Credit"))
            }
            .pressable()
        }
    }
}
