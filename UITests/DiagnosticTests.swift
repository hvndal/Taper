import XCTest

final class DiagnosticTests: XCTestCase {
    @MainActor func testMarkerVariants() {
        for variant in ["base", "hybrid", "flat", "plain", "late"] {
            let app = XCUIApplication()
            app.launchArguments = ["-screen", "grid", "-onboarded", "YES", "-diag", variant, "-demo"]
            app.launch()
            Thread.sleep(forTimeInterval: 10)
            let map = app.maps.firstMatch
            print("DIAG \(variant) map=[\(map.exists ? map.identifier : "no map element")]")
            let tagged = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'all='")).firstMatch
            print("DIAG \(variant) tagged=[\(tagged.exists ? tagged.identifier : "none")]")
            let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
            shot.name = "30-diag-\(variant)"
            shot.lifetime = .keepAlways
            add(shot)
            app.terminate()
        }
    }
}
