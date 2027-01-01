import SwiftUI
import PrismCore

private struct ChipOption: Identifiable {
    let kind: EventKind?
    let name: String
    var id: String { name }
}

private struct Fact: Identifiable {
    let label: String
    let value: String
    var id: String { label }
}

/// The list under the globe: what is in view, or everything when pulled to full height.
struct EarthSheet: View {
    let detent: SheetDetent
    @Binding var chip: EventKind?

    @Environment(AppModel.self) private var model

    private var isFull: Bool { detent == .full }

    var body: some View {
        let scope = isFull ? model.events : model.visibleEvents
        let shown = chip.map { kind in scope.filter { $0.kind == kind } } ?? scope

        ScrollViewReader { scroller in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ScreenHeader(title: title(scope), subtitle: subtitle(scope))
                        .padding(.bottom, 12)
                        .id("top")
                    if isFull { chips }
                    rows(shown)
                    if isFull { links }
                }
            }
            .refreshable { await model.refresh(force: true) }
            .onChange(of: detent) { _, new in
                if new != .full { scroller.scrollTo("top", anchor: .top) }
            }
        }
    }

    // MARK: Header

    private var hasData: Bool { model.snapshots[.usgs] != nil || !model.events.isEmpty }

    private func count(_ number: Int, _ singular: String, _ plural: String) -> String {
        "\(number) \(number == 1 ? singular : plural)"
    }

    private func title(_ scope: [GeoEvent]) -> String {
        if !hasData { return model.isRefreshing ? "Loading events" : "No events yet" }
        if model.isOffline { return "Showing saved data" }
        if isFull { return "All events" }
        if model.filter.kinds.contains(.quake) {
            return count(scope.filter { $0.kind == .quake }.count, "earthquake", "earthquakes") + " in view"
        }
        return count(scope.count, "event", "events") + " in view"
    }

    private func subtitle(_ scope: [GeoEvent]) -> String? {
        guard hasData else { return nil }
        let quakes = scope.filter { $0.kind == .quake }.count
        if model.isOffline {
            let saved = model.fetchedAt.map { ", \(Format.ago(from: $0, to: model.now))" } ?? ""
            return "\(count(quakes, "earthquake", "earthquakes")) from your last update\(saved)."
        }
        if isFull {
            return "\(count(quakes, "earthquake", "earthquakes")) and \(count(scope.count - quakes, "open event", "open events")) worldwide."
        }
        if detent == .half && model.viewport.latitudeSpan < 40 {
            return "The list follows the map. Move the globe to change it."
        }
        var parts: [String] = []
        if model.filter.kinds.contains(.quake) {
            // The USGS feed holds one week, however long the other events are kept.
            let days = count(min(model.filter.maxAgeDays, 7), "day", "days")
            parts.append("Magnitude \(Format.magnitude(model.filter.minimumMagnitude)) and above, last \(days).")
        }
        let volcanoes = scope.filter { $0.kind == .volcano }.count
        if volcanoes > 0 { parts.append("\(count(volcanoes, "active volcano", "active volcanoes")).") }
        return parts.isEmpty ? nil : parts.joined(separator: " ")
    }

    // MARK: Content

    private var chips: some View {
        let present = Set(model.events.map(\.kind))
        var options = [
            ChipOption(kind: nil, name: "All"), ChipOption(kind: .quake, name: "Earthquakes"),
            ChipOption(kind: .volcano, name: "Volcanoes"), ChipOption(kind: .wildfire, name: "Wildfires"),
            ChipOption(kind: .storm, name: "Storms")
        ]
        let extras: [(EventKind, String)] = [(.ice, "Ice"), (.alert, "Alerts"), (.flood, "Floods"),
                                             (.drought, "Drought"), (.other, "Other")]
        for (kind, name) in extras where present.contains(kind) {
            options.append(ChipOption(kind: kind, name: name))
        }

        return ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(options) { option in
                    FilterChip(title: option.name, isOn: chip == option.kind) { chip = option.kind }
                }
            }
            .padding(.horizontal, Theme.margin)
        }
        .padding(.bottom, 4)
    }

    @ViewBuilder
    private func rows(_ events: [GeoEvent]) -> some View {
        if !hasData {
            if model.isRefreshing {
                ForEach(0..<4, id: \.self) { _ in ShimmerRow() }
            } else {
                failure
            }
        } else if events.isEmpty {
            empty
        } else {
            ForEach(events) { event in
                Button {
                    model.select(event)
                } label: {
                    EventRow(event: event, units: model.units, now: model.now)
                }
                .pressable()
            }
        }
    }

    private var failure: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(verbatim: model.isOffline
                 ? "You are offline and nothing has been saved yet. Connect once to download the latest events."
                 : (model.statuses[.usgs]?.message ?? "The feeds could not be reached."))
                .font(.prismBody)
                .foregroundStyle(Theme.secondary)
            PrismButton("Try again", style: .secondary) {
                Task { await model.refresh(force: true) }
            }
        }
        .padding(.horizontal, Theme.margin)
    }

    @ViewBuilder
    private var empty: some View {
        if chip == .storm, isFull {
            let checkedAt = model.fetchedAt(.nhc)
            let checked = checkedAt != nil
            EmptyState(image: "hurricane", title: "No active storms",
                       message: checked
                        ? "The National Hurricane Center lists none in the Atlantic or eastern Pacific. They will appear here when they form."
                        : "The National Hurricane Center could not be checked yet.",
                       footnote: checkedAt.map { "Checked \(Format.ago(from: $0, to: model.now)). Photo: NASA." })
        } else {
            Text(verbatim: isFull
                 ? "Nothing matches your filters right now."
                 : "Nothing in this part of the globe matches your filters. Turn the globe or pull up for all events.")
                .font(.prismBody)
                .foregroundStyle(Theme.secondary)
                .padding(.horizontal, Theme.margin)
                .padding(.vertical, 12)
        }
    }

    private var links: some View {
        VStack(spacing: 0) {
            Button { model.route = model.isPro ? .replay : .paywall } label: {
                LinkRow(symbol: "play.circle", title: "Replay the last 72 hours", value: model.isPro ? nil : "Pro")
            }
            .pressable()
            Button { model.route = .textSummary } label: {
                LinkRow(symbol: "text.alignleft", title: "This view in words")
            }
            .pressable()
            Button { model.route = .settings } label: {
                LinkRow(symbol: "gearshape", title: "Settings")
            }
            .pressable()
        }
    }
}

/// The sheet's contents while one event is selected.
struct SelectionCard: View {
    let event: GeoEvent

    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                header
                let buttons = typeSize.isAccessibilitySize
                    ? AnyLayout(VStackLayout(spacing: 8))
                    : AnyLayout(HStackLayout(spacing: 8))
                buttons {
                    PrismButton("Details") { model.route = .eventDetail(event) }
                    PrismButton("Watch this area", style: .secondary) {
                        model.route = .addPlace(name: event.title, coordinate: event.coordinate)
                    }
                }
                .padding(.horizontal, Theme.margin)
                facts
            }
            .padding(.bottom, 16)
        }
    }

    private var header: some View {
        HStack(alignment: .top, spacing: 16) {
            if event.kind == .quake, let magnitude = event.magnitude {
                Text(verbatim: Format.magnitude(magnitude))
                    .font(.prismDisplay)
                    .monospacedDigit()
                    .foregroundStyle(event.isStrong ? Theme.signal : Theme.primary)
                    .accessibilityLabel("Magnitude \(Format.magnitude(magnitude))")
            }
            VStack(alignment: .leading, spacing: 4) {
                Text(verbatim: event.title)
                    .font(.prismHeadline)
                    .foregroundStyle(Theme.primary)
                Text(verbatim: kindLine)
                    .font(.prismLabel)
                    .foregroundStyle(Theme.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Button {
                model.selected = nil
            } label: {
                Image(systemName: "xmark")
                    .font(.prismLabel)
                    .foregroundStyle(Theme.secondary)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .pressable()
            .accessibilityLabel("Close")
        }
        .padding(.leading, Theme.margin)
        .padding(.trailing, 8)
    }

    private var kindLine: String {
        let age = Format.ago(from: event.time, to: model.now)
        if event.source == .firms { return "Satellite heat detection, \(age)" }
        if event.kind == .quake { return "\(event.isStrong ? "Strong earthquake" : "Earthquake"), \(age)" }
        return "\(event.kind.prismName), \(age)"
    }

    private var values: [Fact] {
        var values: [(String, String)] = []
        if let depth = event.depthKm { values.append(("Depth", Format.depth(km: depth, units: model.units))) }
        if let felt = event.feltReports { values.append(("Felt reports", "\(felt)")) }
        if let tsunami = event.tsunami { values.append(("Tsunami flag", tsunami ? "Flagged" : "None")) }
        if let acres = event.acres {
            values.append(("Acres", acres.formatted(.number.precision(.fractionLength(0)))))
        }
        if let knots = event.windKnots {
            values.append(("Wind", "\(knots.formatted(.number.precision(.fractionLength(0)))) kt"))
        }
        if let severity = event.severity { values.append(("Severity", severity)) }
        return values.map { Fact(label: $0.0, value: $0.1) }
    }

    private var facts: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
            : AnyLayout(HStackLayout(alignment: .top, spacing: 12))
        return layout {
            ForEach(values) { fact in
                VStack(alignment: .leading, spacing: 4) {
                    Text(verbatim: fact.label)
                        .font(.prismLabel)
                        .foregroundStyle(Theme.tertiary)
                    Text(verbatim: fact.value)
                        .font(.prismData)
                        .foregroundStyle(Theme.primary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .combine)
            }
        }
        .padding(.horizontal, Theme.margin)
    }
}
