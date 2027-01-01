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

    /// Drawn with Core Graphics, like the clusters. Markers sit on satellite imagery, so colors are fixed.
    static func image(_ kind: MarkerKind, selected: Bool, size: CGFloat, scale: CGFloat, strong: Bool = false) -> UIImage {
        let key = "\(kind)-\(selected)-\(size)-\(scale)-\(strong)"
        if let hit = cache[key] { return hit }
        let color = strong
            ? UIColor(red: 240 / 255, green: 160 / 255, blue: 75 / 255, alpha: 1)
            : UIColor(red: 246 / 255, green: 247 / 255, blue: 249 / 255, alpha: 1)
        let ink = UIColor(red: 8 / 255, green: 9 / 255, blue: 11 / 255, alpha: 1)
        let side = size * 1.6
        let rect = CGRect(x: (side - size) / 2, y: (side - size) / 2, width: size, height: size)
        let format = UIGraphicsImageRendererFormat()
        format.scale = scale
        let image = UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format).image { _ in
            let outline = UIBezierPath(cgPath: MarkerShape(kind: kind).path(in: rect).cgPath)
            outline.lineWidth = 1.5
            outline.lineJoinStyle = .round
            if selected {
                color.setFill()
                outline.fill()
                let halo = UIBezierPath(ovalIn: CGRect(x: 0.5, y: 0.5, width: side - 1, height: side - 1))
                color.withAlphaComponent(0.6).setStroke()
                halo.stroke()
            } else {
                // A dark backing keeps the outline legible over bright terrain.
                ink.withAlphaComponent(0.55).setFill()
                outline.fill()
            }
            color.setStroke()
            outline.stroke()
            (selected ? ink : color).setFill()
            UIBezierPath(cgPath: MarkerDetail(kind: kind).path(in: rect).cgPath).fill()
        }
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
