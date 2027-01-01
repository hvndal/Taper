import MapKit
import UIKit
import PrismCore

extension Coordinate {
    var globeCL: CLLocationCoordinate2D { CLLocationCoordinate2D(latitude: latitude, longitude: longitude) }
}

/// One thing pinned to the globe. `key` identifies it across updates; `version` changes when its view must be rebuilt.
final class GlobeAnnotation: NSObject, MKAnnotation {
    enum Item {
        case event(GeoEvent)
        case chokepoint(Chokepoint, labelled: Bool)
        case place(WatchPlace)
        case satellite(SatellitePosition)
    }

    let key: String
    let version: Int
    var item: Item
    @objc dynamic var coordinate: CLLocationCoordinate2D
    var title: String?
    var subtitle: String?

    init(key: String, version: Int, item: Item, coordinate: CLLocationCoordinate2D, title: String, subtitle: String? = nil) {
        self.key = key
        self.version = version
        self.item = item
        self.coordinate = coordinate
        self.title = title
        self.subtitle = subtitle
    }
}

/// Marker image with an optional name beside it and a one-off spreading ring.
final class GlobeMarkerView: MKAnnotationView {
    static let reuseID = "globe-marker"
    private let nameLabel = UILabel()

    override init(annotation: MKAnnotation?, reuseIdentifier: String?) {
        super.init(annotation: annotation, reuseIdentifier: reuseIdentifier)
        nameLabel.font = UIFontMetrics(forTextStyle: .caption1).scaledFont(for: .systemFont(ofSize: 12, weight: .medium))
        nameLabel.adjustsFontForContentSizeCategory = true
        nameLabel.textColor = .white
        nameLabel.layer.shadowColor = UIColor.black.cgColor
        nameLabel.layer.shadowOpacity = 0.9
        nameLabel.layer.shadowRadius = 2
        nameLabel.layer.shadowOffset = .zero
        addSubview(nameLabel)
        collisionMode = .circle
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func prepareForReuse() {
        super.prepareForReuse()
        nameLabel.text = nil
        layer.sublayers?.filter { $0.name == "ring" }.forEach { $0.removeFromSuperlayer() }
    }

    func setName(_ name: String?) {
        nameLabel.text = name
        nameLabel.isHidden = name == nil
        nameLabel.sizeToFit()
        setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        nameLabel.frame.origin = CGPoint(x: bounds.width + 2, y: (bounds.height - nameLabel.bounds.height) / 2)
    }

    /// The app's seismic-wave motion: a thin ring spreading outward once, then gone.
    func ring() {
        guard !UIAccessibility.isReduceMotionEnabled else { return }
        let ring = CAShapeLayer()
        ring.name = "ring"
        ring.frame = bounds
        ring.path = UIBezierPath(ovalIn: bounds).cgPath
        ring.fillColor = UIColor.clear.cgColor
        ring.strokeColor = UIColor.white.cgColor
        ring.lineWidth = 1
        ring.opacity = 0
        layer.addSublayer(ring)

        let scale = CABasicAnimation(keyPath: "transform.scale")
        scale.fromValue = 1
        scale.toValue = 2.8
        let fade = CABasicAnimation(keyPath: "opacity")
        fade.fromValue = 0.8
        fade.toValue = 0
        let group = CAAnimationGroup()
        group.animations = [scale, fade]
        group.duration = 1.1
        group.timingFunction = CAMediaTimingFunction(name: .easeOut)
        ring.add(group, forKey: "spread")
    }
}
