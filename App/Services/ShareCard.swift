import PrismCore
import SwiftUI
import UIKit

/// Renders one event as a picture to share.
enum ShareCard {
    @MainActor
    static func image(for event: GeoEvent, units: UnitSystem) -> UIImage? {
        let renderer = ImageRenderer(content: ShareCardView(event: event, units: units)
            .environment(\.colorScheme, .dark)
            .environment(\.dynamicTypeSize, .large))
        renderer.scale = 3
        renderer.isOpaque = true
        return renderer.uiImage
    }
}

private struct ShareCardView: View {
    let event: GeoEvent
    let units: UnitSystem

    private let primary = Color(red: 0.965, green: 0.969, blue: 0.976)
    private let secondary = Color(red: 0.639, green: 0.675, blue: 0.718)
    private let signal = Color(red: 0.941, green: 0.627, blue: 0.294)

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(kindName)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(secondary)
            if let magnitude = event.magnitude {
                Text(Format.magnitude(magnitude))
                    .font(.largeTitle.weight(.medium))
                    .foregroundStyle(event.isStrong ? signal : primary)
            }
            Text(SharedStore.shortPlace(event.title))
                .font(.title2)
                .foregroundStyle(primary)
                .fixedSize(horizontal: false, vertical: true)
            VStack(alignment: .leading, spacing: 4) {
                Text(timeText)
                Text(Format.coordinate(event.coordinate))
                if let depth = event.depthKm {
                    Text("Depth \(Format.depth(km: depth, units: units))")
                }
            }
            .font(.callout)
            .foregroundStyle(secondary)
            Divider().overlay(secondary.opacity(0.4))
            HStack {
                Text("Source: \(sourceName)")
                Spacer()
                Text("Prism")
            }
            .font(.footnote)
            .foregroundStyle(secondary)
        }
        .padding(24)
        .frame(width: 360, alignment: .leading)
        .background(Color.black)
    }

    private var timeText: String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "UTC")
        formatter.dateFormat = "d MMM yyyy, HH:mm 'UTC'"
        return formatter.string(from: event.time)
    }

    private var kindName: String {
        switch event.kind {
        case .quake: "Earthquake"
        case .volcano: "Volcano"
        case .wildfire: "Wildfire"
        case .storm: "Storm"
        case .ice: "Sea and lake ice"
        case .alert: "Weather alert"
        case .heat: "Heat detection"
        case .flood: "Flood"
        case .drought: "Drought"
        case .other: "Event"
        }
    }

    private var sourceName: String {
        switch event.source {
        case .usgs: "USGS"
        case .eonet: "NASA EONET"
        case .firms: "NASA FIRMS"
        case .nhc: "NOAA National Hurricane Center"
        case .nws: "US National Weather Service"
        case .gdacs: "GDACS"
        case .swpcKp, .swpcAurora: "NOAA Space Weather Prediction Center"
        case .celestrak: "CelesTrak"
        }
    }
}
