import SwiftUI
import PrismCore

struct LayersView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                ScreenHeader(title: String(localized: "Layers"),
                             subtitle: String(localized: "Each kind has its own shape on the map."))
                    .padding(.vertical, 16)
                row(marker: .quake, title: String(localized: "Earthquakes"),
                    detail: String(localized: "USGS, magnitude \(Format.magnitude(model.filter.minimumMagnitude)) and above"),
                    isOn: kinds([.quake]))
                row(marker: .volcano, title: String(localized: "Volcanoes"),
                    detail: String(localized: "Smithsonian, via NASA"), isOn: kinds([.volcano]))
                row(marker: .fire, title: String(localized: "Wildfires"),
                    detail: "NASA EONET", isOn: kinds([.wildfire]))
                row(marker: .storm, title: String(localized: "Storms"),
                    detail: "National Hurricane Center, NASA EONET", isOn: kinds([.storm]))
                row(symbol: "snowflake", title: String(localized: "Sea ice"),
                    detail: "NASA EONET", isOn: kinds([.ice]))
                row(marker: .alert, title: String(localized: "Weather alerts"),
                    detail: String(localized: "National Weather Service, United States only"), isOn: kinds([.alert]))
                row(symbol: "circle.dashed", title: String(localized: "Other events"),
                    detail: String(localized: "Floods, drought and other reports"),
                    isOn: kinds([.flood, .drought, .other]))
                row(marker: .strait, title: String(localized: "Straits and canals"),
                    detail: String(localized: "Built in"),
                    isOn: Binding(get: { model.showStraits }, set: { model.showStraits = $0 }))
                row(symbol: "water.waves", title: String(localized: "Plate boundaries"),
                    detail: String(localized: "Bird 2003, built in"),
                    isOn: Binding(get: { model.showPlates }, set: { model.showPlates = $0 }))
                PrismButton(String(localized: "Done"), style: .secondary) { model.route = nil }
                    .padding(Theme.margin)
            }
        }
        .background(Theme.panel)
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    private func kinds(_ set: Set<EventKind>) -> Binding<Bool> {
        Binding(
            get: { !model.filter.kinds.isDisjoint(with: set) },
            set: { isOn in
                if isOn {
                    model.filter.kinds.formUnion(set)
                } else {
                    model.filter.kinds.subtract(set)
                }
            }
        )
    }

    private func row(marker: MarkerKind? = nil, symbol: String = "circle", title: String, detail: String,
                     isOn: Binding<Bool>) -> some View {
        Toggle(isOn: isOn) {
            HStack(spacing: 12) {
                Group {
                    if let marker {
                        Marker(kind: marker, size: 16)
                    } else {
                        Image(systemName: symbol).foregroundStyle(Theme.primary)
                    }
                }
                .frame(width: 28)
                .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text(verbatim: title)
                        .font(.prismBodyStrong)
                        .foregroundStyle(Theme.primary)
                    Text(verbatim: detail)
                        .font(.prismLabel)
                        .foregroundStyle(Theme.secondary)
                }
            }
        }
        .tint(Theme.tertiary)
        .padding(.horizontal, Theme.margin)
        .padding(.vertical, 14)
        .frame(minHeight: 44)
        .overlay(alignment: .bottom) {
            Rectangle().fill(Theme.hairline).frame(height: 1).accessibilityHidden(true)
        }
    }
}
