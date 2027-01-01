import XCTest
@testable import PrismCore

final class LogicTests: XCTestCase {
    let now = Date(timeIntervalSince1970: 1_798_821_900) // 2027-01-01T16:45:00Z

    func at(_ lat: Double, _ lon: Double) -> Coordinate { Coordinate(latitude: lat, longitude: lon) }

    func event(_ id: String, _ kind: EventKind = .quake, hoursAgo: Double = 1, magnitude: Double? = 5,
               title: String = "Somewhere", lat: Double = 0, lon: Double = 0) -> GeoEvent {
        GeoEvent(id: id, source: .usgs, kind: kind, title: title, coordinate: at(lat, lon),
                 time: now.addingTimeInterval(-hoursAgo * 3600), magnitude: magnitude)
    }

    func testGeo() {
        XCTAssertEqual(Geo.distanceKm(at(0, 0), at(0, 1)), 111.19, accuracy: 0.1)
        XCTAssertEqual(Geo.distanceKm(at(0, 179.5), at(0, -179.5)), 111.19, accuracy: 0.1)
        XCTAssertEqual(Geo.bearing(at(0, 0), at(0, 1)), 90, accuracy: 0.001)
        XCTAssertEqual(Geo.bearing(at(0, 0), at(-1, 0)), 180, accuracy: 0.001)
        XCTAssertEqual(Geo.normalizeLongitude(190), -170)
        XCTAssertEqual(Geo.normalizeLongitude(-190), 170)
        XCTAssertEqual(Geo.normalizeLongitude(180), 180)
        XCTAssertEqual(Geo.normalizeLongitude(720), 0)
    }

    func testViewportAntimeridian() {
        let fiji = Viewport(center: at(-18, 179), latitudeSpan: 20, longitudeSpan: 20)
        XCTAssertTrue(fiji.contains(at(-18, -175)))
        XCTAssertTrue(fiji.contains(at(-18, 170)))
        XCTAssertFalse(fiji.contains(at(-18, -160)))
        XCTAssertFalse(fiji.contains(at(0, 179)))
        for lat in stride(from: -90.0, through: 90, by: 45) {
            for lon in stride(from: -180.0, through: 180, by: 60) {
                XCTAssertTrue(Viewport.world.contains(at(lat, lon)))
            }
        }
    }

    func testFilter() throws {
        let events = [event("small", magnitude: 3), event("big"), event("old", hoursAgo: 200),
                      event("volcano", .volcano, hoursAgo: 900, magnitude: nil),
                      event("fire", .wildfire, hoursAgo: 900, magnitude: nil),
                      event("storm", .storm, magnitude: nil)]
        XCTAssertEqual(EventFilter.default.apply(events, now: now).map(\.id), ["big", "volcano", "fire", "storm"])
        XCTAssertEqual(EventFilter(kinds: [.quake], minimumMagnitude: 2).apply(events, now: now).map(\.id),
                       ["small", "big"])
        let data = try JSONEncoder().encode(EventFilter.default)
        XCTAssertEqual(try JSONDecoder().decode(EventFilter.self, from: data), .default)
    }

    // ISS-like: 15.5 rev/day is a 92.9 minute period, a = (mu/n^2)^(1/3) = 6795 km.
    func testOrbit() {
        let epoch = Date(timeIntervalSince1970: 946_728_000) // J2000, GMST 280.4606 deg
        let iss = OrbitalElements(id: 25544, name: "ISS", epoch: epoch, meanMotion: 15.5, eccentricity: 0.0005,
                                  inclination: 51.64, raan: 0, argumentOfPericenter: 0, meanAnomaly: 0)
        XCTAssertEqual(1440 / iss.meanMotion, 92.9, accuracy: 0.05)
        // At epoch the satellite is at its ascending node: on the equator, longitude -GMST.
        let start = Orbit.position(of: iss, at: epoch)
        XCTAssertEqual(start.coordinate.latitude, 0, accuracy: 0.001)
        XCTAssertEqual(start.coordinate.longitude, 360 - 280.46061837, accuracy: 0.001)
        XCTAssertEqual(start.id, 25544)
        // A quarter period later it is at its northernmost point.
        let quarter = Orbit.position(of: iss, at: epoch.addingTimeInterval(86_400 / 15.5 / 4))
        XCTAssertEqual(quarter.coordinate.latitude, 51.64, accuracy: 0.2)
        let samples = (0...1440).map { Orbit.position(of: iss, at: epoch.addingTimeInterval(Double($0) * 60)) }
        for sample in samples {
            XCTAssertTrue((400...430).contains(sample.altitudeKm), "\(sample.altitudeKm)")
            XCTAssertLessThanOrEqual(abs(sample.coordinate.latitude), 51.64)
            XCTAssertLessThanOrEqual(abs(sample.coordinate.longitude), 180)
        }
        XCTAssertGreaterThan(samples.map(\.coordinate.latitude).max() ?? 0, 51)
        XCTAssertEqual(Orbit.groundTrack(of: iss, from: epoch, minutes: 90, step: 1).count, 91)
        XCTAssertEqual(Orbit.groundTrack(of: iss, from: epoch, minutes: 90, step: 0), [])
    }

    func testReplay() {
        let events = [event("a", hoursAgo: 0), event("b", hoursAgo: 2.5), event("c", hoursAgo: 71.9),
                      event("d", hoursAgo: 72), event("future", hoursAgo: -1)]
        XCTAssertEqual(Replay.window(events, end: now).map(\.id), ["c", "b", "a"])
        let counts = Replay.hourlyCounts(events, end: now)
        XCTAssertEqual(counts.count, 72)
        XCTAssertEqual(counts.reduce(0, +), 3)
        XCTAssertEqual(counts[71], 1)
        XCTAssertEqual(counts[69], 1)
        XCTAssertEqual(counts[0], 1)
        XCTAssertEqual(Replay.visible(events, at: now).map(\.id), ["b", "a"])
    }

    func testWatch() {
        let place = WatchPlace(name: "Home", coordinate: at(0, 0), radiusKm: 300)
        let events = [event("near", lon: 1), event("far", lon: 20), event("volcano", .volcano)]
        let status = Watch.status(for: place, events: events)
        XCTAssertEqual(status.nearest?.id, "near")
        XCTAssertEqual(status.nearestKm ?? 0, 111.19, accuracy: 0.1)
        XCTAssertEqual(status.inside.map(\.id), ["near"])
        XCTAssertEqual(Watch.newMatches(places: [place], events: events, seen: []).map { $0.1.id }, ["near"])
        XCTAssertTrue(Watch.newMatches(places: [place], events: events, seen: ["near"]).isEmpty)
        XCTAssertNil(Watch.status(for: place, events: []).nearest)
    }

    func testSummary() {
        let events = [
            event("1", hoursAgo: 38, magnitude: 6, title: "144 km S of Boyolangu, Indonesia"),
            event("2", magnitude: 4.6, title: "Banda Sea"),
            event("k", .volcano, title: "Karangetang Volcano, Indonesia"),
            event("r", .volcano, title: "Krakatau Volcano, Indonesia"),
            event("t", .volcano, title: "Tengger Caldera Volcano, Indonesia"),
        ]
        XCTAssertEqual(Summary.region(name: "Indonesia", events: events, now: now), [
            "2 earthquakes in the last 7 days. The strongest was magnitude 6.0, 144 km south of Boyolangu, 38 hours ago.",
            "3 volcanoes have open reports: Karangetang, Krakatau and Tengger Caldera.",
        ])
        let one = [event("1", hoursAgo: 1, title: "M 5.0 - 10 km NNE of X, Chile"),
                   event("v", .volcano, title: "Etna Volcano, Italy"),
                   event("a", .alert)]
        XCTAssertEqual(Summary.region(name: "Chile", events: one, now: now), [
            "1 earthquake in the last 7 days. It was magnitude 5.0, 10 km north-northeast of X, 1 hour ago.",
            "1 volcano has an open report: Etna.",
            "1 weather alert is active.",
        ])
        XCTAssertEqual(Summary.region(name: "X", events: [], now: now), ["No earthquakes in the last 7 days."])
    }

    func testFormat() {
        XCTAssertEqual(Format.magnitude(6), "6.0")
        XCTAssertEqual(Format.distance(km: 764.2, units: .metric), "764 km")
        XCTAssertEqual(Format.distance(km: 100, units: .imperial), "62 mi")
        XCTAssertEqual(Format.distance(km: 12_345, units: .metric), "12,345 km")
        XCTAssertEqual(Format.depth(km: 483, units: .imperial), "300 mi")
        XCTAssertEqual(Format.age(from: now.addingTimeInterval(-240), to: now), "4 min")
        XCTAssertEqual(Format.age(from: now.addingTimeInterval(-38 * 3600), to: now), "38 h")
        XCTAssertEqual(Format.age(from: now.addingTimeInterval(-5 * 86_400), to: now), "5 d")
        XCTAssertEqual(Format.ago(from: now.addingTimeInterval(-30), to: now), "just now")
        XCTAssertEqual(Format.coordinate(at(-7.94, 110.4)), "7.9° S, 110.4° E")
    }

    func testCatalog() {
        XCTAssertEqual(Catalog.chokepoints.count, 9)
        XCTAssertEqual(Set(Catalog.chokepoints.map(\.id)).count, 9)
        let plates = Catalog.plateBoundaries()
        XCTAssertFalse(plates.isEmpty)
        XCTAssertTrue(plates.joined().allSatisfy { abs($0.latitude) <= 90 && abs($0.longitude) <= 180 })
    }
}
