import XCTest
@testable import PrismCore

func fixture(_ name: String) throws -> Data {
    let url = try XCTUnwrap(Bundle.module.url(forResource: name, withExtension: nil, subdirectory: "Fixtures"))
    return try Data(contentsOf: url)
}

final class FeedParserTests: XCTestCase {
    private func date(_ iso: String) -> Date { ISO8601DateFormatter().date(from: iso)! }

    func testDates() {
        XCTAssertEqual(FeedDate.iso("1970-01-01T00:00:00Z"), Date(timeIntervalSince1970: 0))
        XCTAssertEqual(FeedDate.iso("2027-01-01T16:45:00"), date("2027-01-01T16:45:00Z"))
        XCTAssertEqual(FeedDate.iso("2027-01-01T09:01:00-08:00"), date("2027-01-01T17:01:00Z"))
        XCTAssertEqual(FeedDate.iso("2028-02-29T23:59:00+01:30"), date("2028-02-29T22:29:00Z"))
        XCTAssertEqual(FeedDate.rfc822("Thu, 31 Dec 2026 02:17:00 GMT"), date("2026-12-31T02:17:00Z"))
        XCTAssertNil(FeedDate.iso("yesterday"))
    }

    func testUSGS() throws {
        let events = try USGSParser.parse(fixture("usgs.json"))
        XCTAssertEqual(events.count, 40)
        let first = try XCTUnwrap(events.first)
        XCTAssertEqual(first.id, "aka2027abheul")
        XCTAssertEqual(first.title, "28 km WSW of Anchorage, Alaska")
        XCTAssertEqual(first.magnitude, 2.6)
        XCTAssertEqual(first.depthKm, 20.6)
        XCTAssertEqual(first.feltReports, 2)
        XCTAssertEqual(first.tsunami, false)
        XCTAssertEqual(first.reviewed, false)
        XCTAssertEqual(first.coordinate, Coordinate(latitude: 61.148, longitude: -150.402))
        XCTAssertEqual(first.time.timeIntervalSince1970, 1798821306.757, accuracy: 0.001)
        XCTAssertNotNil(first.url)
    }

    func testUSGSSkipsMalformedRows() throws {
        let json = """
        {"features":[
          {"id":"bad"}, 7,
          {"id":"nopos","properties":{"time":1},"geometry":{"coordinates":[1]}},
          {"id":"blast","properties":{"time":1,"type":"quarry blast"},"geometry":{"coordinates":[1,2,3]}},
          {"id":"ok","properties":{"time":1000,"mag":null},"geometry":{"coordinates":[190,2]}}
        ]}
        """
        let events = try USGSParser.parse(Data(json.utf8))
        XCTAssertEqual(events.map(\.id), ["ok"])
        XCTAssertNil(events[0].magnitude)
        XCTAssertNil(events[0].depthKm)
        XCTAssertEqual(events[0].coordinate.longitude, -170)
        XCTAssertThrowsError(try USGSParser.parse(Data("<html>".utf8)))
        XCTAssertThrowsError(try USGSParser.parse(Data(#"{"features":[{"id":"x"}]}"#.utf8)))
    }

    func testEONET() throws {
        let events = try EONETParser.parse(fixture("eonet.json"))
        XCTAssertEqual(events.count, 17)
        XCTAssertEqual(events.filter { $0.kind == .volcano }.count, 4)
        XCTAssertTrue(events.filter { $0.title.hasPrefix("Prescribed Fire") }.allSatisfy { $0.kind == .other })
        XCTAssertTrue(events.contains { $0.kind == .wildfire && $0.acres != nil })
    }

    func testEONETUsesLatestGeometry() throws {
        let json = """
        {"events":[{"id":"E1","title":"Storm","categories":[{"id":"severeStorms"}],"geometry":[
          {"date":"2026-09-02T00:00:00Z","type":"Point","coordinates":[10,20],"magnitudeValue":60,"magnitudeUnit":"kts"},
          {"date":"2026-09-01T00:00:00Z","type":"Point","coordinates":[0,0]}]},
          {"id":"E2","title":"Empty","geometry":[]},
          {"id":"E3","title":"Ice","categories":[{"id":"seaLakeIce"}],"geometry":[
          {"date":"2026-09-01T00:00:00Z","type":"Polygon","coordinates":[[[179,0],[-179,0],[-179,2],[179,2],[179,0]]]}]}]}
        """
        let events = try EONETParser.parse(Data(json.utf8))
        XCTAssertEqual(events.map(\.id), ["E1", "E3"])
        XCTAssertEqual(events[0].windKnots, 60)
        XCTAssertEqual(events[0].coordinate, Coordinate(latitude: 20, longitude: 10))
        XCTAssertEqual(abs(events[1].coordinate.longitude), 180, accuracy: 0.01)
        XCTAssertEqual(events[1].coordinate.latitude, 1, accuracy: 0.01)
    }

    func testNHC() throws {
        XCTAssertEqual(try NHCParser.parse(fixture("nhc_empty.json")), [])
        let storms = try NHCParser.parse(fixture("nhc_storms.json"))
        XCTAssertEqual(storms.map(\.title), ["Hurricane Example", "Tropical Storm Sample"])
        XCTAssertEqual(storms[0].windKnots, 85)
        XCTAssertEqual(storms[1].coordinate, Coordinate(latitude: 15, longitude: -110.5))
        XCTAssertEqual(storms[0].url?.host, "www.nhc.noaa.gov")
    }

    func testNWSSkipsAlertsWithoutGeometry() throws {
        let events = try NWSParser.parse(fixture("nws.json"))
        XCTAssertEqual(events.count, 8)
        XCTAssertTrue(events.allSatisfy { $0.kind == .alert && $0.severity != nil && $0.url != nil })
        let zonesOnly = #"{"features":[{"geometry":null,"properties":{"id":"a","event":"Flood Warning","sent":"2027-01-01T00:00:00Z"}}]}"#
        XCTAssertEqual(try NWSParser.parse(Data(zonesOnly.utf8)), [])
    }

    func testFIRMSKeepsHighestPower() throws {
        let all = try FIRMSParser.parse(fixture("firms.csv"))
        XCTAssertEqual(all.count, 300)
        XCTAssertTrue(all.allSatisfy { $0.kind == .heat && $0.source == .firms })
        XCTAssertEqual(Set(all.map(\.id)).count, 300)

        let csv = """
        latitude,longitude,acq_date,acq_time,satellite,frp
        1,1,2026-12-31,0015,N20,5
        2,2,2026-12-31,15,N20,50
        garbage
        3,3,2026-12-31,1230,N20,x
        99,3,2026-12-31,1230,N20,9
        4,4,2026-12-31,2359,N20,20
        """.replacingOccurrences(of: "\n", with: "\r\n")
        let top = try FIRMSParser.parse(Data(csv.utf8), limit: 2)
        XCTAssertEqual(top.map(\.coordinate.latitude), [2, 4])
        XCTAssertEqual(top[0].time, date("2026-12-31T00:15:00Z"))
        XCTAssertThrowsError(try FIRMSParser.parse(Data("<!DOCTYPE html>".utf8)))
        XCTAssertEqual(try FIRMSParser.parse(Data("latitude,longitude,acq_date,acq_time,frp\n".utf8)), [])
    }

    func testGDACS() throws {
        let events = try GDACSParser.parse(fixture("gdacs.xml"))
        XCTAssertGreaterThanOrEqual(events.count, 6)
        let quake = try XCTUnwrap(events.first { $0.id == "gdacs-EQ1585305" })
        XCTAssertEqual(quake.kind, .quake)
        XCTAssertEqual(quake.magnitude, 6)
        XCTAssertEqual(quake.depthKm, 67)
        XCTAssertEqual(quake.severity, "Green")
        XCTAssertEqual(quake.coordinate, Coordinate(latitude: -9.4194, longitude: 111.8264))
        XCTAssertEqual(quake.time, date("2026-12-31T02:17:00Z"))
        XCTAssertFalse(quake.title.contains("[unknown]"))
        XCTAssertNotNil(quake.url)
        XCTAssertTrue(events.contains { $0.kind == .drought })
        XCTAssertTrue(events.contains { $0.kind == .wildfire && $0.acres != nil })
    }

    func testGDACSSkipsBadItemsAndRejectsNonRSS() throws {
        let xml = """
        <rss xmlns:geo="g" xmlns:gdacs="d"><channel>
        <item><title>No position</title><guid>A</guid></item>
        <item><title>Cyclone</title><guid>B</guid><pubDate>Thu, 31 Dec 2026 02:17:00 GMT</pubDate>
        <gdacs:eventtype>TC</gdacs:eventtype><geo:Point><geo:lat>1</geo:lat><geo:long>2</geo:long></geo:Point>
        <gdacs:severity unit="km/h" value="185.2">x</gdacs:severity></item>
        </channel></rss>
        """
        let events = try GDACSParser.parse(Data(xml.utf8))
        XCTAssertEqual(events.map(\.id), ["gdacs-B"])
        XCTAssertEqual(events[0].windKnots ?? 0, 100, accuracy: 0.001)
        XCTAssertThrowsError(try GDACSParser.parse(Data("<html><body/></html>".utf8)))
        XCTAssertThrowsError(try GDACSParser.parse(Data("<rss><channel><item>".utf8)))
    }

    func testKp() throws {
        let readings = try KpParser.parse(fixture("kp.json"))
        XCTAssertGreaterThan(readings.count, 30)
        XCTAssertEqual(readings.first, KpReading(time: date("2026-12-25T00:00:00Z"), kp: 3.33))
        let partial = #"[["time_tag","Kp"],{"time_tag":"bad","Kp":1},{"time_tag":"2026-12-25T00:00:00","Kp":"2.00"}]"#
        XCTAssertEqual(try KpParser.parse(Data(partial.utf8)).map(\.kp), [2])
    }

    func testAurora() throws {
        let cells = try AuroraParser.parse(fixture("aurora.json"))
        XCTAssertFalse(cells.isEmpty)
        XCTAssertTrue(cells.allSatisfy { $0.probability >= 5 && abs($0.coordinate.longitude) <= 180 })
        let small = #"{"coordinates":[[359,60,5],[0,60,4],[1],[2,60,"x"]]}"#
        XCTAssertEqual(try AuroraParser.parse(Data(small.utf8)),
                       [AuroraCell(coordinate: Coordinate(latitude: 60, longitude: -1), probability: 5)])
    }

    func testOMM() throws {
        let elements = try OMMParser.parse(fixture("stations.csv"))
        XCTAssertEqual(elements.map(\.id), [25544, 48274])
        XCTAssertEqual(elements[0].name, "ISS (ZARYA)")
        XCTAssertEqual(elements[0].inclination, 51.6389)
        XCTAssertEqual(elements[0].eccentricity, 0.0006123, accuracy: 1e-12)
        XCTAssertEqual(elements[0].epoch.timeIntervalSince(date("2026-12-31T18:25:43Z")), 0.123456, accuracy: 0.001)
        XCTAssertEqual(CSV.fields(#""A, B",1,"say ""hi""""#[...]), ["A, B", "1", #"say "hi""#])
        XCTAssertThrowsError(try OMMParser.parse(Data("GP data has not updated".utf8)))
    }

    func testCatalogOfFeeds() {
        XCTAssertEqual(Feed.all.map(\.source), SourceID.allCases)
        XCTAssertEqual(Feed.for(.firms).urls.count, 2)
        XCTAssertFalse(Feed.for(.nws).urls[0].absoluteString.contains("limit"))
        XCTAssertGreaterThanOrEqual(Feed.for(.celestrak).minInterval, 7200)
    }
}
