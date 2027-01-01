import SwiftUI
import PrismCore

extension SourceID {
    /// Short agency name.
    var screenName: String {
        switch self {
        case .usgs: "USGS"
        case .eonet: "NASA EONET"
        case .firms: "NASA FIRMS"
        case .nhc: "National Hurricane Center"
        case .nws: "National Weather Service"
        case .gdacs: "GDACS"
        case .swpcKp: "NOAA SWPC, Kp index"
        case .swpcAurora: "NOAA SWPC, aurora"
        case .celestrak: "CelesTrak"
        }
    }

    var screenCoverage: String {
        switch self {
        case .usgs: String(localized: "Earthquakes worldwide")
        case .eonet: String(localized: "Volcanoes, fires, storms, ice")
        case .firms: String(localized: "Heat seen from satellites")
        case .nhc: String(localized: "Storms, Atlantic and eastern and central Pacific")
        case .nws: String(localized: "Alerts, United States only")
        case .gdacs: String(localized: "Worldwide disaster alerts")
        case .swpcKp: String(localized: "Geomagnetic activity")
        case .swpcAurora: String(localized: "Short-range aurora forecast")
        case .celestrak: String(localized: "Satellite orbits, positions are approximate")
        }
    }

    var website: URL? {
        let address: String = switch self {
        case .usgs: "https://earthquake.usgs.gov"
        case .eonet: "https://eonet.gsfc.nasa.gov"
        case .firms: "https://firms.modaps.eosdis.nasa.gov"
        case .nhc: "https://www.nhc.noaa.gov"
        case .nws: "https://www.weather.gov"
        case .gdacs: "https://www.gdacs.org"
        case .swpcKp, .swpcAurora: "https://www.swpc.noaa.gov"
        case .celestrak: "https://celestrak.org"
        }
        return URL(string: address)
    }
}

struct SourcesView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                IconButton(symbol: "arrow.left", label: String(localized: "Back")) { close() }
                    .padding(.horizontal, Theme.margin)
                    .padding(.top, 8)
                    .padding(.bottom, 16)
                ScreenHeader(title: String(localized: "Sources"),
                             subtitle: String(localized: "Your iPhone asks these agencies directly. Nothing goes through a Prism server."))
                    .padding(.bottom, 12)
                ForEach(SourceID.allCases, id: \.self) { source in
                    sourceRow(source)
                }
                plateRow
                PrismButton(model.isRefreshing ? String(localized: "Checking…") : String(localized: "Check again"),
                            style: .secondary) {
                    Task { await model.refresh(force: true) }
                }
                .disabled(model.isRefreshing)
                .padding(Theme.margin)
                attributions
            }
            .padding(.bottom, 24)
        }
        .background(Theme.panel)
        .toolbar(.hidden, for: .navigationBar)
    }

    private func close() {
        if model.route == .sources {
            model.route = nil
        } else {
            dismiss()
        }
    }

    @ViewBuilder
    private func sourceRow(_ source: SourceID) -> some View {
        let row = rowContent(title: source.screenName, detail: source.screenCoverage,
                             symbol: statusSymbol(source), status: statusText(source))
        if let url = source.website {
            Link(destination: url) { row }
                .pressable()
        } else {
            row
        }
    }

    private var plateRow: some View {
        rowContent(title: String(localized: "Plate boundaries"),
                   detail: String(localized: "Bird 2003, built into the app"),
                   symbol: "checkmark", status: String(localized: "Built in"))
    }

    private func rowContent(title: String, detail: String, symbol: String, status: String) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(verbatim: title)
                    .font(.prismBodyStrong)
                    .foregroundStyle(Theme.primary)
                Text(verbatim: detail)
                    .font(.prismLabel)
                    .foregroundStyle(Theme.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: 4) {
                Image(systemName: symbol).accessibilityHidden(true)
                Text(verbatim: status)
            }
            .font(.prismLabel)
            .foregroundStyle(Theme.secondary)
        }
        .padding(.horizontal, Theme.margin)
        .padding(.vertical, 16)
        .frame(minHeight: 44)
        .contentShape(Rectangle())
        .overlay(alignment: .bottom) {
            Rectangle().fill(Theme.hairline).frame(height: 1).accessibilityHidden(true)
        }
        .accessibilityElement(children: .combine)
    }

    private func statusSymbol(_ source: SourceID) -> String {
        switch model.statuses[source]?.health {
        case .failing: "exclamationmark.triangle"
        case .stale: "clock.badge.exclamationmark"
        default: model.fetchedAt(source) == nil ? "clock" : "checkmark"
        }
    }

    private func statusText(_ source: SourceID) -> String {
        let age = model.fetchedAt(source).map { Format.age(from: $0, to: model.now) }
        switch model.statuses[source]?.health {
        case .failing:
            return age.map { String(localized: "Failing, saved \($0) ago") } ?? String(localized: "Failing")
        case .stale:
            return age.map { String(localized: "Old, saved \($0) ago") } ?? String(localized: "Not yet")
        default:
            return age.map { String(localized: "\($0) ago") } ?? String(localized: "Not yet")
        }
    }

    @ViewBuilder
    private var attributions: some View {
        SectionLabel(String(localized: "Credits"))
        credit("Earthquake data courtesy of the U.S. Geological Survey.")
        credit("Natural event data from NASA's Earth Observatory Natural Event Tracker (EONET).")
        credit("We acknowledge the use of data from NASA's Fire Information for Resource Management System (FIRMS), part of NASA's Earth Science Data and Information System (ESDIS).")
        credit("Storm, weather alert and space weather data from NOAA: National Hurricane Center, National Weather Service and Space Weather Prediction Center.")
        credit("Disaster alerts from the Global Disaster Alert and Coordination System (GDACS), United Nations and European Commission.")
        credit("Orbital elements from CelesTrak.")
        credit("Plate boundaries: Peter Bird (2003), packaged by Hugo Ahlenius, under the Open Data Commons Attribution License (ODC-By).")
        credit("Photos: NASA.")
        if let url = URL(string: "https://opendatacommons.org/licenses/by/1-0/") {
            Link(destination: url) {
                LinkRow(symbol: "doc.text", title: String(localized: "ODC-By license"))
            }
            .pressable()
        }
        credit(String(localized: "None of these agencies endorses Prism."))
    }

    /// Legal credits stay in English as the providers word them.
    private func credit(_ text: String) -> some View {
        Text(verbatim: text)
            .font(.prismLabel)
            .foregroundStyle(Theme.secondary)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, Theme.margin)
            .padding(.vertical, 6)
    }
}
