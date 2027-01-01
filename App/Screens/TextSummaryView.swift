import SwiftUI
import CoreLocation
import PrismCore

/// The part of the globe on screen, written out in sentences.
struct TextSummaryView: View {
    @Environment(AppModel.self) private var model
    @State private var regionName: String?

    private var name: String {
        if let regionName { return regionName }
        return model.viewport.longitudeSpan >= 180
            ? String(localized: "The world") : String(localized: "This view")
    }

    private var sentences: [String] {
        guard model.fetchedAt != nil else {
            return [String(localized: "No data has been loaded yet.")]
        }
        let filter = EventFilter(kinds: model.filter.kinds,
                                 minimumMagnitude: model.filter.minimumMagnitude,
                                 maxAgeDays: 7)
        let events = filter.apply(model.allEvents, now: model.now)
            .filter { model.viewport.contains($0.coordinate) }
        return Summary.region(name: name, events: events, now: model.now)
    }

    var body: some View {
        let lines = self.sentences
        let title = String(localized: "\(name), in words")
        return ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    IconButton(symbol: "arrow.left", label: String(localized: "Back")) { model.route = nil }
                    Spacer()
                    ShareLink(item: ([title] + lines).joined(separator: "\n")) {
                        Image(systemName: "square.and.arrow.up")
                            .font(.prismHeadline)
                            .foregroundStyle(Theme.primary)
                            .frame(minWidth: 44, minHeight: 44)
                            .background(Theme.panel, in: RoundedRectangle(cornerRadius: Theme.controlRadius))
                            .overlay(RoundedRectangle(cornerRadius: Theme.controlRadius).strokeBorder(Theme.hairline))
                    }
                    .pressable()
                    .accessibilityLabel("Share")
                }
                Text(verbatim: title)
                    .font(.prismDisplay)
                    .foregroundStyle(Theme.primary)
                    .accessibilityAddTraits(.isHeader)
                ForEach(lines, id: \.self) { sentence in
                    Text(verbatim: sentence)
                        .font(.body)
                        .foregroundStyle(Theme.primary)
                }
                if model.filter.kinds.contains(.quake) {
                    Text("Earthquakes below magnitude \(Format.magnitude(model.filter.minimumMagnitude)) are not counted. Weather alerts cover the United States only.")
                        .font(.prismLabel)
                        .foregroundStyle(Theme.secondary)
                }
                FreshnessLabel(fetchedAt: model.fetchedAt, isOffline: model.isOffline, now: model.now)
                HStack(alignment: .top, spacing: 12) {
                    Image(systemName: "accessibility")
                        .accessibilityHidden(true)
                    Text("VoiceOver can open this page from the map title. So can anyone else.")
                }
                .font(.prismLabel)
                .foregroundStyle(Theme.secondary)
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Theme.raised, in: RoundedRectangle(cornerRadius: Theme.controlRadius))
                .padding(.top, 24)
            }
            .fixedSize(horizontal: false, vertical: true)
            .padding(Theme.margin)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(Theme.panel)
        .task(id: model.viewport.center) { await lookUpName() }
    }

    /// A name only when the view is small enough for one place to describe it.
    private func lookUpName() async {
        regionName = nil
        let viewport = model.viewport
        guard viewport.longitudeSpan < 45, viewport.latitudeSpan < 45 else { return }
        let location = CLLocation(latitude: viewport.center.latitude, longitude: viewport.center.longitude)
        let found = try? await CLGeocoder().reverseGeocodeLocation(location)
        guard !Task.isCancelled else { return }
        regionName = found?.first?.country ?? found?.first?.ocean
    }
}
