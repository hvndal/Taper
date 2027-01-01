import SwiftUI
import PrismCore

/// The last 72 hours on the globe, hour by hour. Part of Pro.
struct ReplayView: View {
    private static let hours = 72

    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    /// Hours before now; 0 is now.
    @State private var hoursBack = 0
    @State private var playing = false
    @ScaledMetric(relativeTo: .body) private var chartHeight: CGFloat = 56

    var body: some View {
        if model.isPro {
            player
        } else {
            VStack(spacing: 16) {
                Text("Replay is part of Prism Pro.")
                    .font(.prismHeadline)
                    .foregroundStyle(Theme.primary)
                PrismButton("See Pro") { model.route = .paywall }
                PrismButton("Close", style: .quiet) { close() }
            }
            .padding(Theme.margin)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Theme.space)
        }
    }

    private func close() {
        model.route = nil
        dismiss()
    }

    /// Everything of the chosen kinds; no magnitude floor, so small quakes show too.
    private var source: [GeoEvent] {
        Replay.window(model.allEvents.filter { model.filter.kinds.contains($0.kind) },
                      end: model.now, hours: Self.hours)
    }

    private var player: some View {
        let events = source
        let date = model.now.addingTimeInterval(-Double(hoursBack) * 3600)
        let shown = Replay.visible(events, at: date)
        let counts = Replay.hourlyCounts(events, end: model.now, hours: Self.hours)

        return VStack(spacing: 0) {
            ZStack(alignment: .top) {
                GlobeView(events: shown, showPlates: model.showPlates)
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Replay")
                            .font(.prismTitle)
                            .foregroundStyle(Theme.primary)
                            .accessibilityAddTraits(.isHeader)
                        if model.isOffline || model.fetchedAt == nil {
                            FreshnessLabel(fetchedAt: model.fetchedAt, isOffline: model.isOffline, now: model.now)
                        } else {
                            Text(verbatim: "\(dayLabel(hoursAgo: Self.hours)) to now")
                                .font(.prismLabel)
                                .foregroundStyle(Theme.secondary)
                        }
                    }
                    Spacer()
                    IconButton(symbol: "xmark", label: "Close replay") { close() }
                }
                .padding(.horizontal, Theme.margin)
                .padding(.top, 16)
            }
            panel(events: events, shown: shown, date: date, counts: counts)
        }
        .background(Theme.panel.ignoresSafeArea())
        .task(id: playing) {
            guard playing else { return }
            while !Task.isCancelled && hoursBack > 0 {
                try? await Task.sleep(for: .milliseconds(250))
                guard !Task.isCancelled else { return }
                hoursBack -= 1
            }
            playing = false
        }
    }

    private func panel(events: [GeoEvent], shown: [GeoEvent], date: Date, counts: [Int]) -> some View {
        let quakes = shown.filter { $0.kind == .quake }.count
        let others = shown.count - quakes
        var summary = "\(quakes) \(quakes == 1 ? "earthquake" : "earthquakes")"
        if others > 0 { summary += " and \(others) other \(others == 1 ? "event" : "events")" }
        summary += " in the 6 hours before"
        let when = date.formatted(Date.FormatStyle(timeZone: .gmt).weekday(.wide).day().month(.wide).hour().minute())

        return VStack(alignment: .leading, spacing: 12) {
            if events.isEmpty {
                Text(verbatim: model.isRefreshing
                     ? "Loading the last 72 hours."
                     : (model.isOffline
                        ? "You are offline and nothing from the last 72 hours is saved."
                        : "No events from the last 72 hours match your filters."))
                    .font(.prismBody)
                    .foregroundStyle(Theme.secondary)
            } else {
                HStack(spacing: 12) {
                    IconButton(symbol: playing ? "pause" : "play", label: playing ? "Pause" : "Play") {
                        if !playing && hoursBack == 0 { hoursBack = Self.hours - 1 }
                        playing.toggle()
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        Text(verbatim: "\(when) UTC")
                            .font(.prismHeadline)
                            .foregroundStyle(Theme.primary)
                        Text(verbatim: summary)
                            .font(.prismLabel)
                            .foregroundStyle(Theme.secondary)
                    }
                }
                timeline(counts, when: when)
                HStack {
                    ForEach([72, 48, 24], id: \.self) { hoursAgo in
                        Text(verbatim: dayLabel(hoursAgo: hoursAgo))
                        Spacer()
                    }
                    Text("Now")
                }
                .font(.prismCaption)
                .foregroundStyle(Theme.secondary)
            }
        }
        .padding(Theme.margin)
        .frame(maxWidth: .infinity, alignment: .leading)
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
    }

    private func dayLabel(hoursAgo: Int) -> String {
        model.now.addingTimeInterval(-Double(hoursAgo) * 3600)
            .formatted(Date.FormatStyle(timeZone: .gmt).day().month(.abbreviated))
    }

    /// One bar per hour. Drag anywhere on it to move through time.
    private func timeline(_ counts: [Int], when: String) -> some View {
        let peak = max(counts.max() ?? 0, 1)
        let current = counts.count - 1 - hoursBack
        return GeometryReader { proxy in
            HStack(alignment: .bottom, spacing: 1) {
                ForEach(Array(counts.enumerated()), id: \.offset) { index, count in
                    Rectangle()
                        .fill(index <= current ? Theme.primary : Theme.strong)
                        .frame(height: index == current ? proxy.size.height
                               : max(proxy.size.height * CGFloat(count) / CGFloat(peak), 1))
                        .frame(maxWidth: .infinity)
                }
            }
            .frame(width: proxy.size.width, height: proxy.size.height, alignment: .bottom)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { value in
                guard proxy.size.width > 0, !counts.isEmpty else { return }
                playing = false
                let fraction = min(max(value.location.x / proxy.size.width, 0), 1)
                let index = min(Int(fraction * CGFloat(counts.count)), counts.count - 1)
                hoursBack = counts.count - 1 - index
            })
        }
        .frame(height: chartHeight)
        .accessibilityElement()
        .accessibilityLabel("Timeline, last 72 hours")
        .accessibilityValue("\(when) UTC")
        .accessibilityAdjustableAction { direction in
            playing = false
            let step = direction == .increment ? -1 : 1
            hoursBack = min(max(hoursBack + step, 0), Self.hours - 1)
        }
    }
}
