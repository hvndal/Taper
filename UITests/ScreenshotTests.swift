import XCTest

/// Opens every screen on bundled demo data and keeps a screenshot of each.
final class ScreenshotTests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor func test01Welcome() { capture("welcome", as: "01-welcome", onboarded: false) }
    @MainActor func test02Choose() { capture("choose", as: "02-choose", onboarded: false) }
    @MainActor func test03Earth() { capture("earth", as: "03-earth", settle: 10) }
    @MainActor func test04Sky() { capture("sky", as: "04-sky", settle: 8) }
    @MainActor func test05Grid() { capture("grid", as: "05-grid", settle: 8) }
    @MainActor func test06Pulse() { capture("pulse", as: "06-pulse") }
    @MainActor func test07Watchlist() { capture("watchlist", as: "07-watchlist", pro: true) }
    @MainActor func test08Detail() { capture("detail", as: "08-detail", settle: 8) }
    @MainActor func test09Chokepoint() { capture("chokepoint", as: "09-chokepoint") }
    @MainActor func test10Search() { capture("search", as: "10-search") }
    @MainActor func test11Layers() { capture("layers", as: "11-layers") }
    @MainActor func test12Settings() { capture("settings", as: "12-settings") }
    @MainActor func test13Sources() { capture("sources", as: "13-sources") }
    @MainActor func test14Paywall() { capture("paywall", as: "14-paywall") }
    @MainActor func test15Replay() { capture("replay", as: "15-replay", pro: true, settle: 8) }
    @MainActor func test16Summary() { capture("summary", as: "16-summary") }
    @MainActor func test17AddPlace() { capture("addplace", as: "17-addplace", settle: 8) }

    @MainActor func test18LargeText() {
        capture("watchlist", as: "18-watchlist-large-text", pro: true,
                extra: ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"])
    }

    /// Screenshots alone cannot fail, so this asserts that individual markers are on the map.
    @MainActor func test19MarkersAreDrawn() {
        let app = XCUIApplication()
        app.launchArguments = ["-screen", "grid", "-onboarded", "YES", "-demo"]
        app.launch()
        Thread.sleep(forTimeInterval: 10)
        let markers = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label BEGINSWITH 'Strait or canal'"))
        if markers.count == 0 { print(app.debugDescription) }
        XCTAssertGreaterThan(markers.count, 0, "no strait markers on the Grid globe")
        let first = markers.firstMatch
        print("first marker: \(first.identifier) \(first.frame) \(first.label)")
        XCTAssertGreaterThan(first.frame.width, 10)
    }

    /// Cached data is on the globe from launch and nothing moves the camera for it.
    /// The launch without the nudge is only reported: it shows whether the other one proves anything.
    @MainActor func test20LaunchMarkersAreDrawn() {
        for extra in [["-noNudge"], []] {
            let app = XCUIApplication()
            app.launchArguments = ["-screen", "earth", "-onboarded", "YES", "-noFocus"] + extra + ["-demo"]
            app.launch()
            Thread.sleep(forTimeInterval: 12)
            // The screenshot comes first, so it survives if counting the markers stalls.
            let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
            attachment.name = extra.isEmpty ? "19-launch-markers" : "20-launch-markers-without-fix"
            attachment.lifetime = .keepAlways
            add(attachment)
            let quakes = app.descendants(matching: .any)
                .matching(NSPredicate(format: "label BEGINSWITH 'Earthquake, magnitude'"))
            let count = quakes.count
            print("LAUNCH \(extra.first ?? "nudge") quake markers: \(count)")
            if extra.isEmpty { XCTAssertGreaterThan(count, 0, "no earthquake markers at launch") }
            app.terminate()
        }
    }

    @MainActor
    private func capture(_ screen: String, as name: String, onboarded: Bool = true, pro: Bool = false,
                         settle: TimeInterval = 4, extra: [String] = []) {
        let app = XCUIApplication()
        var arguments = ["-screen", screen, "-onboarded", onboarded ? "YES" : "NO"] + extra
        if pro { arguments.append("-pro") }
        arguments.append("-demo")
        app.launchArguments = arguments
        app.launch()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 30), "\(screen) did not launch")
        // Map tiles and sheet transitions have no element to wait on.
        Thread.sleep(forTimeInterval: settle)
        XCTAssertEqual(app.state, .runningForeground, "\(screen) stopped running")

        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
