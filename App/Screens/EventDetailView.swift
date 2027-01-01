import SwiftUI
import MapKit
import UIKit
import PrismCore

// MARK: - Helpers shared by the screens in this folder

extension Coordinate {
    var clLocation: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }
}

extension AppModel {
    /// Earthquakes from the USGS feed in the last 7 days, before any user filter.
    var weekQuakes: [GeoEvent] {
        let oldest = now.addingTimeInterval(-7 * 86_400)
        return allEvents.filter { $0.kind == .quake && $0.time >= oldest }
    }
}

enum ScreenText {
    static func kindName(_ kind: EventKind) -> String {
        switch kind {
        case .quake: String(localized: "Earthquake")
        case .volcano: String(localized: "Volcano")
        case .wildfire: String(localized: "Wildfire")
        case .storm: String(localized: "Storm")
        case .ice: String(localized: "Ice")
        case .alert: String(localized: "Weather alert")
        case .heat: String(localized: "Heat detection")
        case .flood: String(localized: "Flood")
        case .drought: String(localized: "Drought")
        case .other: String(localized: "Event")
        }
    }

    static func utc(_ date: Date) -> String {
        var style = Date.FormatStyle(date: .abbreviated, time: .shortened)
        style.timeZone = TimeZone(identifier: "UTC") ?? .current
        return "\(date.formatted(style)) UTC"
    }

    static func day(_ date: Date) -> String {
        var style = Date.FormatStyle(date: .abbreviated, time: .omitted)
        style.timeZone = TimeZone(identifier: "UTC") ?? .current
        return date.formatted(style)
    }

    /// "764 km away, M 4.3", or a plain statement when there is nothing to measure.
    static func nearestQuake(_ status: Watch.Status, loaded: Bool, units: UnitSystem) -> String {
        guard loaded else { return String(localized: "Not loaded yet") }
        guard let event = status.nearest, let km = status.nearestKm else {
            return String(localized: "None in 7 days")
        }
        let distance = Format.distance(km: km, units: units)
        guard let magnitude = event.magnitude else { return String(localized: "\(distance) away") }
        return String(localized: "\(distance) away, M \(Format.magnitude(magnitude))")
    }
}

/// A fixed-height photo that fills the width.
struct PhotoHeader: View {
    let name: String
    var height: CGFloat = 300

    var body: some View {
        Color.clear
            .frame(height: height)
            .overlay { Image(name).resizable().scaledToFill() }
            .clipped()
            .accessibilityHidden(true)
    }
}

// MARK: - Event detail

struct EventDetailView: View {
    let event: GeoEvent

    @Environment(AppModel.self) private var model
    @State private var shareImage: UIImage?
    @ScaledMetric(relativeTo: .largeTitle) private var figureSize: CGFloat = 64

    init(event: GeoEvent) {
        self.event = event
    }

    var body: some View {
        ZStack(alignment: .top) {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    header
                    titleBlock
                    details
                    sourceRow
                }
                .padding(.bottom, 16)
            }
            .ignoresSafeArea(edges: .top)

            HStack {
                IconButton(symbol: "arrow.left", label: String(localized: "Back")) { model.route = nil }
                Spacer()
                shareButton
            }
            .padding(.horizontal, Theme.margin)
            .padding(.top, 12)
        }
        .background(Theme.panel)
        .safeAreaInset(edge: .bottom) {
            PrismButton(String(localized: "Watch this area"), style: .secondary) {
                model.route = .addPlace(name: placeName, coordinate: event.coordinate)
            }
            .padding(.horizontal, Theme.margin)
            .padding(.vertical, 12)
            .background(Theme.panel)
            .overlay(alignment: .top) {
                Rectangle().fill(Theme.hairline).frame(height: 1).accessibilityHidden(true)
            }
        }
        .task(id: event.id) {
            shareImage = ShareCard.image(for: event, units: model.units)
        }
    }

    /// "144 km S of Boyolangu, Indonesia" suggests "Boyolangu, Indonesia".
    private var placeName: String {
        if event.kind == .quake, let range = event.title.range(of: " of ") {
            return String(event.title[range.upperBound...])
        }
        return event.title
    }

    @ViewBuilder
    private var shareButton: some View {
        if let shareImage {
            ShareLink(item: Image(uiImage: shareImage),
                      preview: SharePreview(event.title, image: Image(uiImage: shareImage))) {
                shareLabel
            }
            .pressable()
            .accessibilityLabel("Share")
        } else {
            ShareLink(item: shareText) { shareLabel }
                .pressable()
                .accessibilityLabel("Share")
        }
    }

    private var shareText: String {
        var parts = [event.title, ScreenText.utc(event.time)]
        if let magnitude = event.magnitude, event.kind == .quake {
            parts.insert("M \(Format.magnitude(magnitude))", at: 0)
        }
        if let url = event.url { parts.append(url.absoluteString) }
        return parts.joined(separator: ", ")
    }

    private var shareLabel: some View {
        Image(systemName: "square.and.arrow.up")
            .font(.prismHeadline)
            .foregroundStyle(Theme.primary)
            .frame(minWidth: 44, minHeight: 44)
            .background(Theme.panel, in: RoundedRectangle(cornerRadius: Theme.controlRadius))
            .overlay(RoundedRectangle(cornerRadius: Theme.controlRadius).strokeBorder(Theme.hairline))
    }

    // MARK: Header map

    private var markerKind: MarkerKind {
        switch event.kind {
        case .quake: .quake
        case .volcano: .volcano
        case .wildfire, .heat: .fire
        case .storm: .storm
        case .ice, .alert, .flood, .drought, .other: .alert
        }
    }

    private var header: some View {
        let latitude = min(max(event.coordinate.latitude, -80), 80)
        let center = CLLocationCoordinate2D(latitude: latitude, longitude: event.coordinate.longitude)
        let meters: Double = event.kind == .quake ? 900_000 : 1_200_000
        let region = MKCoordinateRegion(center: center, latitudinalMeters: meters, longitudinalMeters: meters)
        return Map(initialPosition: .region(region), interactionModes: []) {
            if event.kind == .quake {
                ForEach([100.0, 300.0], id: \.self) { km in
                    MapCircle(center: event.coordinate.clLocation, radius: km * 1000)
                        .foregroundStyle(.clear)
                        .stroke(Color.white.opacity(0.8), lineWidth: 1)
                    Annotation("", coordinate: CLLocationCoordinate2D(
                        latitude: max(event.coordinate.latitude - km / 111, -89), longitude: event.coordinate.longitude),
                               anchor: .top) {
                        Text(verbatim: Format.distance(km: km, units: model.units))
                            .font(.prismCaption)
                            .foregroundStyle(.white)
                    }
                }
            }
            Annotation("", coordinate: event.coordinate.clLocation) {
                Marker(kind: markerKind, selected: true, size: 20)
                    .environment(\.colorScheme, .dark)
            }
        }
        .mapStyle(.imagery(elevation: .realistic))
        .frame(height: 232)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Map showing the location at \(Format.coordinate(event.coordinate))"))
    }

    // MARK: Title

    @ViewBuilder
    private var titleBlock: some View {
        if event.kind == .quake, let magnitude = event.magnitude {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .center, spacing: 20) {
                    figure(magnitude)
                    quakeTitles
                }
                VStack(alignment: .leading, spacing: 4) {
                    figure(magnitude)
                    quakeTitles
                }
            }
            .padding(Theme.margin)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: [quakeKind,
                                               String(localized: "Magnitude \(Format.magnitude(magnitude)), \(event.title)")]
                .joined(separator: ", ")))
            .accessibilityAddTraits(.isHeader)
        } else {
            ScreenHeader(title: headline, subtitle: subtitle)
                .padding(.vertical, 20)
        }
    }

    private func figure(_ magnitude: Double) -> some View {
        Text(verbatim: Format.magnitude(magnitude))
            .font(.system(size: figureSize, weight: .light).monospacedDigit())
            .foregroundStyle(event.isStrong ? Theme.signal : Theme.primary)
    }

    private var quakeTitles: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(verbatim: quakeKind)
                .font(.prismHeadline)
                .foregroundStyle(Theme.primary)
            Text(verbatim: event.title)
                .font(.prismBody)
                .foregroundStyle(Theme.secondary)
        }
        .frame(minWidth: 180, maxWidth: .infinity, alignment: .leading)
        .fixedSize(horizontal: false, vertical: true)
    }

    private var quakeKind: String {
        event.isStrong ? String(localized: "Strong earthquake") : String(localized: "Earthquake")
    }

    /// "Karangetang Volcano, Indonesia" reads as the name over "Active volcano, Indonesia".
    private var volcanoParts: (name: String, region: String?) {
        var parts = event.title.components(separatedBy: ", ")
        let region = parts.count > 1 ? parts.removeLast() : nil
        var name = parts.joined(separator: ", ")
        if name.hasSuffix(" Volcano") { name.removeLast(" Volcano".count) }
        return (name, region)
    }

    private var headline: String {
        event.kind == .volcano ? volcanoParts.name : event.title
    }

    private var subtitle: String {
        guard event.kind == .volcano else { return ScreenText.kindName(event.kind) }
        // The EONET feed is requested with status=open.
        let kind = event.source == .eonet ? String(localized: "Active volcano") : ScreenText.kindName(.volcano)
        return [kind, volcanoParts.region].compactMap { $0 }.joined(separator: ", ")
    }

    // MARK: Rows

    @ViewBuilder
    private var details: some View {
        switch event.kind {
        case .quake: quakeRows
        case .volcano: volcanoRows
        case .wildfire: wildfireRows
        case .storm: stormRows
        case .ice:
            InfoRow(label: String(localized: "Last report"), value: ScreenText.day(event.time))
            positionRow
        case .alert: alertRows
        case .heat:
            InfoRow(label: String(localized: "Detected"), value: ScreenText.utc(event.time))
            positionRow
            note(String(localized: "A satellite heat detection is not a confirmed fire."))
        case .flood, .drought, .other:
            InfoRow(label: String(localized: "Last report"), value: ScreenText.day(event.time))
            if let severity = event.severity {
                InfoRow(label: String(localized: "Alert level"), value: severity)
            }
            positionRow
        }
    }

    private var positionRow: some View {
        InfoRow(label: String(localized: "Position"), value: Format.coordinate(event.coordinate))
    }

    private var nearestQuakeRow: some View {
        let place = WatchPlace(name: event.title, coordinate: event.coordinate, radiusKm: 500)
        let status = Watch.status(for: place, events: model.weekQuakes)
        return InfoRow(label: String(localized: "Nearest earthquake"),
                       value: ScreenText.nearestQuake(status, loaded: model.fetchedAt != nil, units: model.units))
    }

    private func note(_ text: String) -> some View {
        Text(verbatim: text)
            .font(.prismLabel)
            .foregroundStyle(Theme.tertiary)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, Theme.margin)
            .padding(.vertical, 12)
    }

    @ViewBuilder
    private var quakeRows: some View {
        InfoRow(label: String(localized: "Time"), value: ScreenText.utc(event.time))
        if let depth = event.depthKm {
            InfoRow(label: String(localized: "Depth"), value: Format.depth(km: depth, units: model.units))
        }
        if let felt = event.feltReports {
            InfoRow(label: String(localized: "Felt reports"), value: String(localized: "\(felt) people"))
        }
        if let tsunami = event.tsunami {
            InfoRow(label: String(localized: "Tsunami flag"),
                    value: tsunami ? String(localized: "Flagged by USGS") : String(localized: "None"))
        }
        magnitudeChart
    }

    @ViewBuilder
    private var volcanoRows: some View {
        InfoRow(label: String(localized: "Last report"), value: ScreenText.day(event.time))
        positionRow
        nearestQuakeRow
        VStack(alignment: .leading, spacing: 8) {
            PhotoHeader(name: "volcano-ash", height: 160)
                .clipShape(RoundedRectangle(cornerRadius: Theme.controlRadius))
            Text("What an ash plume looks like from orbit")
                .font(.prismBodyStrong)
                .foregroundStyle(Theme.primary)
            Text("Cleveland Volcano, Alaska, 2006. Photo: NASA")
                .font(.prismLabel)
                .foregroundStyle(Theme.secondary)
        }
        .padding(Theme.margin)
    }

    @ViewBuilder
    private var wildfireRows: some View {
        InfoRow(label: String(localized: "Last report"), value: ScreenText.day(event.time))
        if let acres = event.acres {
            let value: String = model.units == .metric
                ? "\((acres * 0.404686).formatted(.number.precision(.fractionLength(0)))) ha"
                : "\(acres.formatted(.number.precision(.fractionLength(0)))) ac"
            InfoRow(label: String(localized: "Reported area"), value: value)
        }
        positionRow
        nearestQuakeRow
    }

    @ViewBuilder
    private var stormRows: some View {
        InfoRow(label: String(localized: "Last advisory"), value: ScreenText.utc(event.time))
        if let knots = event.windKnots {
            let speed = model.units == .metric ? knots * 1.852 : knots * 1.15078
            let unit = model.units == .metric ? "km/h" : "mph"
            InfoRow(label: String(localized: "Sustained wind"),
                    value: "\(speed.formatted(.number.precision(.fractionLength(0)))) \(unit)")
        }
        positionRow
        note(String(localized: "This is the storm center at the last report. Follow official forecasts for its path."))
    }

    @ViewBuilder
    private var alertRows: some View {
        InfoRow(label: String(localized: "Issued"), value: ScreenText.utc(event.time))
        if let severity = event.severity {
            InfoRow(label: String(localized: "Severity"), value: severity)
        }
        positionRow
        note(String(localized: "Prism is not an emergency alert service. Follow the official alert for instructions."))
    }

    // MARK: Chart

    private struct Bin: Identifiable {
        let floor: Double
        let count: Int
        var id: Double { floor }
    }

    @ViewBuilder
    private var magnitudeChart: some View {
        let quakes = model.weekQuakes
        if let magnitude = event.magnitude, magnitude >= 4.5, quakes.contains(where: { $0.id == event.id }) {
            let floors: [Double] = [4.5, 5.0, 5.5, 6.0]
            let bins: [Bin] = floors.map { floor in
                let ceiling = floor >= 6.0 ? Double.infinity : floor + 0.5
                let count = quakes.filter { ($0.magnitude ?? 0) >= floor && ($0.magnitude ?? 0) < ceiling }.count
                return Bin(floor: floor, count: count)
            }
            let own = floors.last(where: { magnitude >= $0 }) ?? 4.5
            let atLeast = quakes.filter { ($0.magnitude ?? 0) >= own }.count
            let largest = max(bins.map(\.count).max() ?? 1, 1)
            VStack(alignment: .leading, spacing: 12) {
                Text(verbatim: atLeast == 1
                     ? String(localized: "The only one this strong in the last 7 days")
                     : String(localized: "One of \(atLeast) this strong in the last 7 days"))
                    .font(.prismBodyStrong)
                    .foregroundStyle(Theme.primary)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(alignment: .bottom, spacing: 8) {
                    ForEach(bins) { bin in
                        let isOwn = bin.floor == own
                        let color = isOwn && event.isStrong ? Theme.signal : (isOwn ? Theme.primary : Theme.secondary)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(verbatim: "\(bin.count)")
                                .foregroundStyle(color)
                            Rectangle()
                                .fill(isOwn ? color : Theme.selected)
                                .frame(height: max(3, 48 * CGFloat(bin.count) / CGFloat(largest)))
                            Text(verbatim: "M \(Format.magnitude(bin.floor))")
                                .foregroundStyle(color)
                        }
                        .font(.prismCaption)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(Text("From magnitude \(Format.magnitude(bin.floor)): \(bin.count)"))
                        .accessibilityAddTraits(isOwn ? .isSelected : [])
                    }
                }
            }
            .padding(Theme.margin)
        }
    }

    // MARK: Source

    @ViewBuilder
    private var sourceRow: some View {
        let name = event.source.screenName
        let title: String = {
            guard event.source == .usgs, let reviewed = event.reviewed else {
                return String(localized: "Source: \(name)")
            }
            return reviewed ? String(localized: "Source: \(name), reviewed")
                : String(localized: "Source: \(name), automatic")
        }()
        if let url = event.url {
            Link(destination: url) {
                LinkRow(symbol: "cylinder", title: title, value: String(localized: "Open"))
            }
            .pressable()
        } else {
            InfoRow(label: String(localized: "Source"), value: name)
        }
    }
}
