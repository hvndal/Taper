import SwiftUI
import UIKit
import PrismCore

/// Renders the SwiftUI marker shapes to images once and reuses them, so annotation views stay cheap.
@MainActor
enum MarkerImages {
    private static var cache: [String: UIImage] = [:]

    static func kind(for event: EventKind) -> MarkerKind {
        switch event {
        case .quake: .quake
        case .volcano: .volcano
        case .wildfire, .heat: .fire
        case .storm: .storm
        case .ice, .alert, .flood, .drought, .other: .alert
        }
    }

    static func size(for event: GeoEvent) -> CGFloat {
        if event.source == .firms { return 10 }
        guard event.kind == .quake else { return 18 }
        let magnitude = event.magnitude ?? 0
        if magnitude >= 6 { return 24 }
        return magnitude >= 5 ? 18 : 12
    }

    static func image(_ kind: MarkerKind, selected: Bool, size: CGFloat, scale: CGFloat, strong: Bool = false) -> UIImage? {
        let key = "\(kind)-\(selected)-\(size)-\(scale)-\(strong)"
        if let hit = cache[key] { return hit }
        // Markers sit on satellite imagery, so they always use the dark palette.
        let renderer = ImageRenderer(content: Marker(kind: kind, selected: selected, size: size,
                                                     color: strong ? Theme.signal : Theme.primary)
            .environment(\.colorScheme, .dark))
        renderer.scale = scale
        let image = renderer.uiImage
        cache[key] = image
        return image
    }

    static func cluster(count: Int, scale: CGFloat) -> UIImage {
        let key = "cluster-\(count)-\(scale)"
        if let hit = cache[key] { return hit }
        let side: CGFloat = count < 10 ? 28 : (count < 100 ? 34 : 40)
        let format = UIGraphicsImageRendererFormat()
        format.scale = scale
        let image = UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format).image { _ in
            let circle = UIBezierPath(ovalIn: CGRect(x: 1, y: 1, width: side - 2, height: side - 2))
            UIColor.black.withAlphaComponent(0.65).setFill()
            circle.fill()
            UIColor.white.setStroke()
            circle.lineWidth = 1.5
            circle.stroke()
            let text = "\(count)" as NSString
            let attributes: [NSAttributedString.Key: Any] = [
                .font: UIFont.monospacedDigitSystemFont(ofSize: 12, weight: .semibold),
                .foregroundColor: UIColor.white
            ]
            let bounds = text.size(withAttributes: attributes)
            text.draw(at: CGPoint(x: (side - bounds.width) / 2, y: (side - bounds.height) / 2),
                      withAttributes: attributes)
        }
        cache[key] = image
        return image
    }
}
