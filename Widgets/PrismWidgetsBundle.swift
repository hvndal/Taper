import SwiftUI
import WidgetKit

@main
struct PrismWidgetsBundle: WidgetBundle {
    var body: some Widget {
        StrongestWidget()
        PlaceWidget()
        HistogramWidget()
        GlobeWidget()
    }
}
