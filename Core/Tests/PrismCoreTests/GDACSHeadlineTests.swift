import XCTest
@testable import PrismCore

final class GDACSHeadlineTests: XCTestCase {
    func testHeadlines() {
        XCTAssertEqual(
            GDACSParser.headline("Green earthquake (Magnitude 6M, Depth:67km) in South Of Java, Indonesia 31/12/2026 02:17 UTC, [unknown].", kind: .quake),
            "Earthquake, South Of Java, Indonesia")
        XCTAssertEqual(GDACSParser.headline("Green forest fire notification in Australia", kind: .wildfire),
                       "Forest fire, Australia")
        XCTAssertEqual(GDACSParser.headline("Red alert for tropical cyclone X", kind: .storm),
                       "Red alert for tropical cyclone X")
    }
}
