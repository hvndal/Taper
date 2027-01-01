import SwiftUI
import MapKit
import PrismCore

/// The full-screen globe. Values go in; the coordinator applies only what changed.
struct GlobeView: UIViewRepresentable {
    /// Camera distance that fits the whole planet on a portrait iPhone.
    static let worldDistance: Double = 55_000_000

    var events: [GeoEvent] = []
    /// Satellite heat detections. Drawn only when zoomed in, and capped.
    var heat: [GeoEvent] = []
    var places: [WatchPlace] = []
    var showPlaceRadius = false
    var chokepoints: [Chokepoint] = []
    var labelChokepoints = false
    var showPlates = false
    var satellites: [SatellitePosition] = []
    var track: [Coordinate] = []
    var aurora: [AuroraCell] = []
    var selected: GeoEvent?
    var focus: MapFocus?
    /// Height covered by the sheet, so the camera centres in what is left.
    var bottomInset: CGFloat = 0
    var onViewport: ((Viewport) -> Void)?
    var onSelectEvent: (GeoEvent) -> Void = { _ in }
    var onSelectChokepoint: (Chokepoint) -> Void = { _ in }

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> MKMapView {
        let map = MKMapView(frame: .zero)
        map.preferredConfiguration = MKImageryMapConfiguration(elevationStyle: .realistic)
        if Diagnostics.variant == "hybrid" { map.preferredConfiguration = MKHybridMapConfiguration(elevationStyle: .realistic) }
        if Diagnostics.variant == "flat" { map.preferredConfiguration = MKImageryMapConfiguration(elevationStyle: .flat) }
        map.overrideUserInterfaceStyle = .dark
        map.showsCompass = false
        map.showsScale = false
        map.register(GlobeMarkerView.self, forAnnotationViewWithReuseIdentifier: GlobeMarkerView.reuseID)
        map.register(MKAnnotationView.self, forAnnotationViewWithReuseIdentifier: "globe-cluster")
        map.delegate = context.coordinator
        // Face the user's side of the planet without asking for their location.
        let longitude = Double(TimeZone.current.secondsFromGMT()) / 3600 * 15
        map.camera = MKMapCamera(lookingAtCenter: CLLocationCoordinate2D(latitude: 10, longitude: min(max(longitude, -179), 179)),
                                 fromDistance: GlobeView.worldDistance, pitch: 0, heading: 0)
        return map
    }

    func updateUIView(_ map: MKMapView, context: Context) {
        context.coordinator.parent = self
        context.coordinator.apply(to: map)
    }

    @MainActor
    final class Coordinator: NSObject, MKMapViewDelegate {
        private static let heatDistance: CLLocationDistance = 3_000_000
        private static let heatLimit = 200
        private static let plates: [[Coordinate]] = Catalog.plateBoundaries()

        var parent: GlobeView
        private var annotations: [String: GlobeAnnotation] = [:]
        private var focusToken: UUID?
        private var lastInset: CGFloat = -1
        private var lastViewport: Viewport?
        private var plateOverlay: MKMultiPolyline?
        private var trackOverlay: MKMultiPolyline?
        private var trackVersion = 0
        private var auroraOverlays: [MKMultiPolygon] = []
        private var auroraVersion = 0
        private var circleOverlays: [MKCircle] = []
        private var circleVersion = 0
        /// Strong quakes already seen, so only newly arrived ones get the ring.
        private var seenStrong: Set<String>?

        init(_ parent: GlobeView) { self.parent = parent }

        func apply(to map: MKMapView) {
            defer { Diagnostics.describe(map) }
            Diagnostics.run(map)
            if parent.bottomInset != lastInset {
                lastInset = parent.bottomInset
                map.layoutMargins = UIEdgeInsets(top: 0, left: 8, bottom: parent.bottomInset + 4, right: 8)
            }
            syncAnnotations(map)
            syncOverlays(map)
            if let focus = parent.focus, focus.token != focusToken {
                focusToken = focus.token
                fly(map, to: focus)
            }
            if parent.onViewport != nil, lastViewport == nil { report(map) }
        }

        private func fly(_ map: MKMapView, to focus: MapFocus) {
            let camera = MKMapCamera(lookingAtCenter: focus.coordinate.globeCL,
                                     fromDistance: focus.distance, pitch: 0, heading: 0)
            if UIAccessibility.isReduceMotionEnabled {
                UIView.transition(with: map, duration: 0.2, options: .transitionCrossDissolve) {
                    map.setCamera(camera, animated: false)
                }
            } else {
                map.setCamera(camera, animated: true)
            }
        }

        // MARK: Annotations

        private func wanted(_ map: MKMapView) -> [String: GlobeAnnotation] {
            var result: [String: GlobeAnnotation] = [:]
            let selectedID = parent.selected?.id

            func add(_ event: GeoEvent) {
                let key = "event-\(event.id)"
                var hasher = Hasher()
                hasher.combine(event)
                hasher.combine(event.id == selectedID)
                result[key] = GlobeAnnotation(key: key, version: hasher.finalize(), item: .event(event),
                                              coordinate: event.coordinate.globeCL, title: event.title)
            }

            parent.events.forEach(add)
            if !parent.heat.isEmpty, map.camera.centerCoordinateDistance < Self.heatDistance {
                let view = GlobeViewport.viewport(center: map.region.center, span: map.region.span,
                                                  distance: map.camera.centerCoordinateDistance)
                var count = 0
                for event in parent.heat where view.contains(event.coordinate) {
                    add(event)
                    count += 1
                    if count == Self.heatLimit { break }
                }
            }
            if let selected = parent.selected { add(selected) }

            for point in parent.chokepoints {
                let key = "choke-\(point.id)"
                result[key] = GlobeAnnotation(key: key, version: parent.labelChokepoints ? 1 : 0,
                                              item: .chokepoint(point, labelled: parent.labelChokepoints),
                                              coordinate: point.coordinate.globeCL, title: point.name)
            }
            for place in parent.places {
                let key = "place-\(place.id)"
                var hasher = Hasher()
                hasher.combine(place)
                result[key] = GlobeAnnotation(key: key, version: hasher.finalize(), item: .place(place),
                                              coordinate: place.coordinate.globeCL, title: place.name)
            }
            for satellite in parent.satellites {
                let key = "sat-\(satellite.id)"
                result[key] = GlobeAnnotation(key: key, version: 0, item: .satellite(satellite),
                                              coordinate: satellite.coordinate.globeCL, title: satellite.name,
                                              subtitle: "About \(Int(satellite.altitudeKm.rounded())) km up")
            }
            return result
        }

        private func syncAnnotations(_ map: MKMapView) {
            if Diagnostics.variant == "late", map.bounds.width == 0 { return }
            let next = wanted(map)
            var remove: [GlobeAnnotation] = []
            var add: [GlobeAnnotation] = []

            for (key, old) in annotations where next[key]?.version != old.version {
                remove.append(old)
                annotations[key] = nil
            }
            for (key, new) in next {
                if let old = annotations[key] {
                    if old.coordinate.latitude != new.coordinate.latitude || old.coordinate.longitude != new.coordinate.longitude {
                        old.item = new.item
                        old.subtitle = new.subtitle
                        if UIAccessibility.isReduceMotionEnabled {
                            old.coordinate = new.coordinate
                        } else {
                            UIView.animate(withDuration: 0.34) { old.coordinate = new.coordinate }
                        }
                    }
                } else {
                    annotations[key] = new
                    add.append(new)
                }
            }
            if !remove.isEmpty { map.removeAnnotations(remove) }
            if !add.isEmpty { map.addAnnotations(add) }
        }

        func mapView(_ mapView: MKMapView, viewFor annotation: MKAnnotation) -> MKAnnotationView? {
            let scale = max(mapView.traitCollection.displayScale, 2)
            if let cluster = annotation as? MKClusterAnnotation {
                let view = mapView.dequeueReusableAnnotationView(withIdentifier: "globe-cluster", for: cluster)
                view.image = MarkerImages.cluster(count: cluster.memberAnnotations.count, scale: scale)
                view.displayPriority = .required
                view.collisionMode = .circle
                view.isAccessibilityElement = true
                view.accessibilityLabel = "\(cluster.memberAnnotations.count) events close together. Double tap to zoom in."
                return view
            }
            if Diagnostics.variant == "plain", annotation is GlobeAnnotation { return MKMarkerAnnotationView(annotation: annotation, reuseIdentifier: nil) }
            guard let pin = annotation as? GlobeAnnotation,
                  let view = mapView.dequeueReusableAnnotationView(withIdentifier: GlobeMarkerView.reuseID,
                                                                   for: pin) as? GlobeMarkerView
            else { return nil }
            configure(view, pin: pin, scale: scale)
            return view
        }

        private func configure(_ view: GlobeMarkerView, pin: GlobeAnnotation, scale: CGFloat) {
            view.canShowCallout = false
            view.clusteringIdentifier = nil
            view.displayPriority = .required
            view.zPriority = .defaultUnselected
            view.setName(nil)
            view.isAccessibilityElement = true
            view.accessibilityLabel = pin.title

            switch pin.item {
            case .event(let event):
                let selected = event.id == parent.selected?.id
                view.image = MarkerImages.image(MarkerImages.kind(for: event.kind), selected: selected,
                                                size: selected ? 24 : MarkerImages.size(for: event), scale: scale,
                                                strong: event.isStrong)
                if selected {
                    view.zPriority = .max
                } else if !event.isStrong {
                    view.clusteringIdentifier = event.source == .firms ? "heat" : "event"
                    view.displayPriority = event.source == .firms ? .defaultLow : .defaultHigh
                }
                if let magnitude = event.magnitude, event.kind == .quake {
                    view.accessibilityLabel = "Earthquake, magnitude \(Format.magnitude(magnitude)), \(event.title)"
                } else {
                    view.accessibilityLabel = "\(event.kind.rawValue.capitalized), \(event.title)"
                }
            case .chokepoint(let point, let labelled):
                view.image = MarkerImages.image(.strait, selected: false, size: 18, scale: scale)
                view.setName(labelled ? Self.shortName(point.name) : nil)
                view.accessibilityLabel = "Strait or canal, \(point.name)"
            case .place(let place):
                view.image = MarkerImages.image(.place, selected: false, size: 20, scale: scale)
                view.accessibilityLabel = "Watched place, \(place.name)"
            case .satellite:
                view.image = MarkerImages.image(.satellite, selected: false, size: 16, scale: scale)
                view.canShowCallout = true
                view.displayPriority = .defaultHigh
                view.accessibilityLabel = "Satellite, \(pin.title ?? ""), \(pin.subtitle ?? "")"
            }
        }

        func mapView(_ mapView: MKMapView, didAdd views: [MKAnnotationView]) {
            // Demo runs describe each marker so the UI tests can tell whether it was drawn.
            if ProcessInfo.processInfo.arguments.contains("-demo") {
                for case let view as GlobeMarkerView in views {
                    let size = view.image?.size ?? .zero
                    view.accessibilityIdentifier = "marker \(Int(size.width))x\(Int(size.height))"
                }
            }
            let strong = Set(parent.events.filter(\.isStrong).map(\.id))
            for case let view as GlobeMarkerView in views {
                guard let pin = view.annotation as? GlobeAnnotation, case .event(let event) = pin.item else { continue }
                if event.id == parent.selected?.id || (seenStrong != nil && event.isStrong && seenStrong?.contains(event.id) == false) {
                    view.ring()
                }
            }
            if !strong.isEmpty { seenStrong = (seenStrong ?? []).union(strong) }
        }

        func mapView(_ mapView: MKMapView, didSelect view: MKAnnotationView) {
            if let cluster = view.annotation as? MKClusterAnnotation {
                mapView.deselectAnnotation(cluster, animated: false)
                fly(mapView, to: MapFocus(coordinate: Coordinate(latitude: cluster.coordinate.latitude,
                                                                 longitude: cluster.coordinate.longitude),
                                          distance: max(mapView.camera.centerCoordinateDistance * 0.35, 100_000)))
                return
            }
            guard let pin = view.annotation as? GlobeAnnotation else { return }
            switch pin.item {
            case .event, .chokepoint: Haptics.selection()
            case .place, .satellite: break
            }
            switch pin.item {
            case .event(let event):
                mapView.deselectAnnotation(pin, animated: false)
                parent.onSelectEvent(event)
            case .chokepoint(let point, _):
                mapView.deselectAnnotation(pin, animated: false)
                parent.onSelectChokepoint(point)
            case .place, .satellite:
                break
            }
        }

        /// "Strait of Gibraltar" is labelled "Gibraltar" on the globe; VoiceOver reads the full name.
        private static func shortName(_ name: String) -> String {
            ["Strait of ", " Strait", " Canal"].reduce(name) { $0.replacingOccurrences(of: $1, with: "") }
        }

        // MARK: Region

        func mapView(_ mapView: MKMapView, regionDidChangeAnimated animated: Bool) {
            if Diagnostics.variant == "late" { syncAnnotations(mapView) }
            Diagnostics.describe(mapView)
            if !parent.heat.isEmpty { syncAnnotations(mapView) }
            report(mapView)
        }

        private func report(_ map: MKMapView) {
            guard parent.onViewport != nil, map.bounds.width > 0 else { return }
            let next = GlobeViewport.viewport(center: map.region.center, span: map.region.span,
                                              distance: map.camera.centerCoordinateDistance)
            guard next != lastViewport else { return }
            lastViewport = next
            // Deferred: this can be reached while SwiftUI is updating views.
            Task { @MainActor [weak self] in self?.parent.onViewport?(next) }
        }

        // MARK: Overlays

        private func syncOverlays(_ map: MKMapView) {
            if parent.showPlates, plateOverlay == nil {
                let overlay = MKMultiPolyline(Self.plates.flatMap(Self.polylines))
                plateOverlay = overlay
                map.addOverlay(overlay, level: .aboveRoads)
            } else if !parent.showPlates, let overlay = plateOverlay {
                map.removeOverlay(overlay)
                plateOverlay = nil
            }

            var trackHasher = Hasher()
            trackHasher.combine(parent.track)
            let newTrack = trackHasher.finalize()
            if newTrack != trackVersion {
                trackVersion = newTrack
                if let overlay = trackOverlay { map.removeOverlay(overlay) }
                trackOverlay = nil
                if parent.track.count > 1 {
                    let overlay = MKMultiPolyline(Self.polylines(parent.track))
                    trackOverlay = overlay
                    map.addOverlay(overlay, level: .aboveLabels)
                }
            }

            var auroraHasher = Hasher()
            auroraHasher.combine(parent.aurora)
            let newAurora = auroraHasher.finalize()
            if newAurora != auroraVersion {
                auroraVersion = newAurora
                map.removeOverlays(auroraOverlays)
                auroraOverlays = Self.auroraBands(parent.aurora)
                map.addOverlays(auroraOverlays, level: .aboveRoads)
            }

            let circled = parent.showPlaceRadius ? parent.places : []
            var circleHasher = Hasher()
            circleHasher.combine(circled)
            let newCircles = circleHasher.finalize()
            if newCircles != circleVersion {
                circleVersion = newCircles
                map.removeOverlays(circleOverlays)
                circleOverlays = circled.map { MKCircle(center: $0.coordinate.globeCL, radius: $0.radiusKm * 1000) }
                map.addOverlays(circleOverlays, level: .aboveRoads)
            }
        }

        /// Splits a line where it crosses the antimeridian so it does not wrap the long way round.
        private static func polylines(_ line: [Coordinate]) -> [MKPolyline] {
            var parts: [[CLLocationCoordinate2D]] = [[]]
            var previous: Coordinate?
            for point in line {
                if let previous, abs(point.longitude - previous.longitude) > 180 { parts.append([]) }
                parts[parts.count - 1].append(point.globeCL)
                previous = point
            }
            return parts.filter { $0.count > 1 }.map { MKPolyline(coordinates: $0, count: $0.count) }
        }

        /// The aurora grid is binned into 6 by 3 degree tiles and drawn as three overlays, one per strength.
        private static func auroraBands(_ cells: [AuroraCell]) -> [MKMultiPolygon] {
            var bins: [Int: Int] = [:]
            for cell in cells {
                var longitude = cell.coordinate.longitude
                if longitude >= 180 { longitude -= 360 }
                let x = min(max(Int((longitude + 180) / 6), 0), 59)
                let y = min(max(Int((cell.coordinate.latitude + 90) / 3), 0), 59)
                bins[y * 60 + x] = max(bins[y * 60 + x] ?? 0, cell.probability)
            }
            var bands: [[MKPolygon]] = [[], [], []]
            for (key, probability) in bins where probability >= 5 {
                let west = Double(key % 60) * 6 - 180
                let south = Double(key / 60) * 3 - 90
                let north = min(south + 3, 85)
                guard north > south, south >= -85 else { continue }
                var corners = [
                    CLLocationCoordinate2D(latitude: south, longitude: west),
                    CLLocationCoordinate2D(latitude: south, longitude: west + 5.999),
                    CLLocationCoordinate2D(latitude: north, longitude: west + 5.999),
                    CLLocationCoordinate2D(latitude: north, longitude: west)
                ]
                bands[probability >= 50 ? 2 : (probability >= 20 ? 1 : 0)]
                    .append(MKPolygon(coordinates: &corners, count: corners.count))
            }
            return bands.enumerated().compactMap { index, polygons in
                guard !polygons.isEmpty else { return nil }
                let overlay = MKMultiPolygon(polygons)
                overlay.title = "aurora-\(index)"
                return overlay
            }
        }

        func mapView(_ mapView: MKMapView, rendererFor overlay: MKOverlay) -> MKOverlayRenderer {
            if let lines = overlay as? MKMultiPolyline {
                let renderer = MKMultiPolylineRenderer(multiPolyline: lines)
                let isTrack = lines === trackOverlay
                renderer.strokeColor = UIColor.white.withAlphaComponent(isTrack ? 0.8 : 0.28)
                renderer.lineWidth = isTrack ? 1.5 : 1
                if isTrack { renderer.lineDashPattern = [4, 4] }
                return renderer
            }
            if let polygons = overlay as? MKMultiPolygon {
                let renderer = MKMultiPolygonRenderer(multiPolygon: polygons)
                let alpha: CGFloat = polygons.title == "aurora-2" ? 0.55 : (polygons.title == "aurora-1" ? 0.35 : 0.18)
                renderer.fillColor = UIColor.systemGreen.withAlphaComponent(alpha)
                return renderer
            }
            if let circle = overlay as? MKCircle {
                let renderer = MKCircleRenderer(circle: circle)
                renderer.strokeColor = UIColor.white.withAlphaComponent(0.7)
                renderer.fillColor = UIColor.white.withAlphaComponent(0.06)
                renderer.lineWidth = 1
                return renderer
            }
            return MKOverlayRenderer(overlay: overlay)
        }
    }
}

/// Temporary: finds out why marker views are missing on CI.
@MainActor
enum Diagnostics {
    static var variant: String { UserDefaults.standard.string(forKey: "diag") ?? "" }

    private static var started = false

    /// "d55" moves the camera 55,000 km out; "dots55" also draws dots where convert() says the annotations are.
    static func run(_ map: MKMapView) {
        guard !started, variant.hasPrefix("d") else { return }
        started = true
        let digits = Double(variant.filter(\.isNumber)) ?? 14
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(3))
            map.setCamera(MKMapCamera(lookingAtCenter: CLLocationCoordinate2D(latitude: 27, longitude: 29),
                                      fromDistance: digits * 1_000_000, pitch: 0, heading: 0), animated: false)
            try? await Task.sleep(for: .seconds(4))
            describe(map)
            guard variant.hasPrefix("dots") else { return }
            for annotation in map.annotations {
                let point = map.convert(annotation.coordinate, toPointTo: map)
                print("DOT", annotation.title ?? "", point)
                guard point.x.isFinite, point.y.isFinite, map.bounds.contains(point) else { continue }
                let dot = UIView(frame: CGRect(x: point.x - 6, y: point.y - 6, width: 12, height: 12))
                dot.backgroundColor = .systemRed
                dot.layer.cornerRadius = 6
                map.addSubview(dot)
            }
        }
    }

    static func describe(_ map: MKMapView) {
        guard ProcessInfo.processInfo.arguments.contains("-demo") else { return }
        let all = map.annotations
        let views = all.compactMap { map.view(for: $0) }
        map.accessibilityIdentifier = "all=\(all.count) views=\(views.count) inRect=\(map.annotations(in: map.visibleMapRect).count) "
            + "size=\(Int(map.bounds.width))x\(Int(map.bounds.height)) distance=\(Int(map.camera.centerCoordinateDistance)) "
            + "center=\(Int(map.centerCoordinate.latitude)),\(Int(map.centerCoordinate.longitude)) "
            + "firstView=\(views.first.map { "\(Int($0.frame.midX)),\(Int($0.frame.midY)) \(Int($0.frame.width)) hidden=\($0.isHidden) alpha=\($0.alpha)" } ?? "none")"
    }
}
