import SwiftUI
import WidgetKit

struct StrongestWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "PrismStrongest", provider: QuakeProvider()) { entry in
            StrongestView(entry: entry)
        }
        .configurationDisplayName("Strongest earthquake")
        .description("The largest earthquake of the past seven days.")
        .supportedFamilies([.systemSmall, .accessoryCircular])
        .contentMarginsDisabled()
    }
}

struct PlaceWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "PrismPlace", intent: PlaceSelectionIntent.self, provider: PlaceProvider()) { entry in
            PlaceWidgetView(entry: entry)
        }
        .configurationDisplayName("Watched place")
        .description("Earthquakes near a place on your watchlist. Needs Prism Pro.")
        .supportedFamilies([.systemSmall, .accessoryRectangular])
        .contentMarginsDisabled()
    }
}

struct HistogramWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "PrismHistogram", provider: QuakeProvider()) { entry in
            HistogramView(entry: entry)
        }
        .configurationDisplayName("Last 72 hours")
        .description("Earthquakes of magnitude 2.5 and above, hour by hour.")
        .supportedFamilies([.systemMedium])
    }
}

struct GlobeWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "PrismGlobe", provider: QuakeProvider()) { entry in
            GlobeWidgetView(entry: entry)
        }
        .configurationDisplayName("Globe and list")
        .description("The strongest earthquakes of the past seven days.")
        .supportedFamilies([.systemLarge])
        .contentMarginsDisabled()
    }
}
