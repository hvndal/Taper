import SwiftUI
import PrismCore

/// Space weather and the space stations, shown in the sheet of the Sky lens.
struct SkyView: View {
    @Environment(AppModel.self) private var model
    @ScaledMetric(relativeTo: .body) private var chartHeight: CGFloat = 110

    /// Measured readings from the last three days, oldest first. Forecast rows are left out.
    private var readings: [KpReading] {
        let start = model.now.addingTimeInterval(-3 * 86_400)
        return model.kp
            .filter { $0.time >= start && $0.time <= model.now }
            .sorted { $0.time < $1.time }
    }

    var body: some View {
        let readings = self.readings
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if let latest = readings.last {
                    ScreenHeader(title: headline(latest.kp), subtitle: explanation(latest.kp))
                    chart(readings, latest: latest.kp)
                } else {
                    unavailable
                }
                stations
                Text("Source: NOAA Space Weather Prediction Center. Satellite positions are approximate, calculated from CelesTrak orbital elements. Photo: NASA.")
                    .font(.prismLabel)
                    .foregroundStyle(Theme.tertiary)
                    .padding(.horizontal, Theme.margin)
            }
            .padding(.bottom, 20)
        }
        .refreshable { await model.refresh(force: true) }
    }

    private func headline(_ kp: Double) -> String {
        if kp >= 5 { return "Geomagnetic storm" }
        return kp >= 4 ? "Unsettled tonight" : "Quiet tonight"
    }

    private func explanation(_ kp: Double) -> String {
        if kp >= 5 { return "Auroras may be visible much farther from the poles than usual." }
        return kp >= 4 ? "Auroras may reach a little farther from the poles." : "Auroras are likely only near the poles."
    }

    @ViewBuilder
    private var unavailable: some View {
        if model.isRefreshing {
            ForEach(0..<3, id: \.self) { _ in ShimmerRow() }
        } else {
            ScreenHeader(title: "No recent readings",
                         subtitle: model.isOffline
                            ? "You are offline and no recent space weather is saved."
                            : (model.statuses[.swpcKp]?.message ?? "NOAA has not been reached yet."))
            PrismButton("Try again", style: .secondary) {
                Task { await model.refresh(force: true) }
            }
            .padding(.horizontal, Theme.margin)
        }
    }

    private func chart(_ readings: [KpReading], latest: Double) -> some View {
        let highest = readings.map(\.kp).max() ?? 0
        let top = CGFloat(max(5.5, highest))
        let spoken = "Latest \(String(format: "%.1f", latest)), highest \(String(format: "%.1f", highest)). Storm level is 5."
        return VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text("Planetary K index, last 3 days")
                    .font(.prismBodyStrong)
                    .foregroundStyle(Theme.primary)
                Spacer(minLength: 8)
                Text(verbatim: String(format: "%.1f", latest))
                    .font(.prismDisplay)
                    .monospacedDigit()
                    .foregroundStyle(latest >= 5 ? Theme.signal : Theme.primary)
            }
            Text("Storm level, 5")
                .font(.prismCaption)
                .foregroundStyle(Theme.signal)
            GeometryReader { proxy in
                ZStack(alignment: .bottom) {
                    Rectangle()
                        .fill(Theme.signal)
                        .frame(height: 1)
                        .offset(y: -proxy.size.height * 5 / top)
                    HStack(alignment: .bottom, spacing: 3) {
                        ForEach(Array(readings.enumerated()), id: \.offset) { index, reading in
                            Rectangle()
                                .fill(index == readings.count - 1 ? Theme.inverse : Theme.strong)
                                .frame(height: max(proxy.size.height * CGFloat(reading.kp) / top, 2))
                                .frame(maxWidth: .infinity)
                        }
                    }
                }
                .frame(width: proxy.size.width, height: proxy.size.height, alignment: .bottom)
            }
            .frame(height: chartHeight)
            HStack {
                if let first = readings.first, let last = readings.last {
                    Text(verbatim: day(first.time))
                    Spacer()
                    Text(verbatim: day(first.time.addingTimeInterval(last.time.timeIntervalSince(first.time) / 2)))
                    Spacer()
                    Text(verbatim: day(last.time))
                }
            }
            .font(.prismCaption)
            .foregroundStyle(Theme.secondary)
        }
        .padding(.horizontal, Theme.margin)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Planetary K index over the last three days")
        .accessibilityValue(Text(verbatim: spoken))
    }

    private func day(_ date: Date) -> String {
        date.formatted(.dateTime.day().month(.abbreviated))
    }

    @ViewBuilder
    private var stations: some View {
        let crewed = model.orbits.filter { $0.name.hasPrefix("ISS (ZARYA") || $0.name.hasPrefix("CSS (TIANHE") }
        if !crewed.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                SectionLabel("Space stations now")
                ForEach(crewed) { elements in
                    let position = Orbit.position(of: elements, at: model.now)
                    Button {
                        model.focus = MapFocus(coordinate: position.coordinate, distance: 20_000_000)
                    } label: {
                        LinkRow(symbol: "dot.radiowaves.up.forward", title: position.name,
                                value: Format.coordinate(position.coordinate))
                    }
                    .pressable()
                    .accessibilityHint("Shows it on the globe")
                }
            }
        }
    }
}
