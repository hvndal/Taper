import Foundation

/// A public data feed the app reads.
public struct Feed: Sendable {
    public let source: SourceID
    /// Tried in order; later entries are fallbacks (CelesTrak's groups are combined instead).
    public let urls: [URL]
    public let minInterval: TimeInterval
    public let displayName: String
    public let covers: String

    public init(source: SourceID, urls: [URL], minInterval: TimeInterval, displayName: String, covers: String) {
        self.source = source
        self.urls = urls
        self.minInterval = minInterval
        self.displayName = displayName
        self.covers = covers
    }

    public static let all: [Feed] = SourceID.allCases.map { Feed.for($0) }

    public static func `for`(_ source: SourceID) -> Feed {
        func make(_ urls: [String], _ interval: TimeInterval, _ name: String, _ covers: String) -> Feed {
            Feed(source: source, urls: urls.map { URL(string: $0)! }, minInterval: interval,
                 displayName: name, covers: covers)
        }
        let firms = "https://firms.modaps.eosdis.nasa.gov/data/active_fire/"
        let celestrak = "https://celestrak.org/NORAD/elements/gp.php?"
        switch source {
        case .usgs:
            return make(["https://earthquake.usgs.gov/earthquakes/feed/v1.0/summary/2.5_week.geojson"], 60,
                        "USGS Earthquake Hazards Program", "Earthquakes of magnitude 2.5 and above, past week")
        case .eonet:
            return make(["https://eonet.gsfc.nasa.gov/api/v3/events?status=open&days=60"], 900,
                        "NASA EONET", "Open wildfires, volcanoes, storms and sea ice, past 60 days")
        case .firms:
            return make([firms + "noaa-20-viirs-c2/csv/J1_VIIRS_C2_Global_24h.csv",
                         firms + "noaa-21-viirs-c2/csv/J2_VIIRS_C2_Global_24h.csv"], 10_800,
                        "NASA FIRMS", "Satellite heat detections, past 24 hours (strongest shown)")
        case .nhc:
            return make(["https://www.nhc.noaa.gov/CurrentStorms.json"], 900,
                        "NOAA National Hurricane Center", "Active Atlantic and eastern and central Pacific storms")
        case .nws:
            return make(["https://api.weather.gov/alerts/active?status=actual&severity=Extreme,Severe"], 120,
                        "US National Weather Service", "Severe and extreme alerts with a mapped area, United States")
        case .gdacs:
            return make(["https://www.gdacs.org/xml/rss.xml"], 900,
                        "GDACS", "Worldwide disaster alerts")
        case .swpcKp:
            return make(["https://services.swpc.noaa.gov/products/noaa-planetary-k-index.json"], 900,
                        "NOAA Space Weather Prediction Center", "Planetary K index, geomagnetic activity")
        case .swpcAurora:
            return make(["https://services.swpc.noaa.gov/json/ovation_aurora_latest.json"], 600,
                        "NOAA SWPC Aurora", "Short-range aurora probability forecast")
        case .celestrak:
            return make([celestrak + "GROUP=stations&FORMAT=csv", celestrak + "GROUP=visual&FORMAT=csv"], 7_200,
                        "CelesTrak", "Orbital elements for space stations and bright satellites")
        }
    }
}
