import SwiftUI
import CoreLocation
import PrismCore

/// Start-up choices passed by UI tests as `-screen <name>`.
enum LaunchOptions {
    static var screen: String? {
        let arguments = ProcessInfo.processInfo.arguments
        guard let index = arguments.firstIndex(of: "-screen"), index + 1 < arguments.count else { return nil }
        return arguments[index + 1]
    }
}

struct RootView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        Group {
            if model.hasOnboarded {
                AtlasView()
            } else {
                WelcomeView()
            }
        }
        .background(Theme.space.ignoresSafeArea())
    }
}

enum SheetDetent: Int, CaseIterable {
    case collapsed, half, full
}

/// The globe, the draggable sheet and the lens bar.
private struct AtlasView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var detent: SheetDetent = .collapsed
    @State private var chip: EventKind?
    @State private var skyShowsGlobe = false
    @State private var regionName: String?
    @State private var refreshPulse = false
    @ScaledMetric(relativeTo: .body) private var collapsedHeight: CGFloat = 154

    var body: some View {
        VStack(spacing: 0) {
            GeometryReader { proxy in
                stage(height: proxy.size.height)
            }
            PrismLensBar(selection: Binding(get: { model.lens }, set: { choose($0) }))
                .zIndex(1)
        }
        .sheet(item: Binding(get: { model.route }, set: { model.route = $0 })) { route in
            destination(route)
                .environment(model)
        }
        .onChange(of: model.route, initial: true) { _, route in
            // Replay is part of Pro wherever it is asked for from.
            if route == .replay && !model.isPro { model.route = .paywall }
        }
        .onAppear { detent = model.lens == .earth ? .collapsed : .half }
        .onChange(of: model.lens) { _, lens in
            // Lens changes made elsewhere (deep links) still need a sheet tall enough to read.
            if lens != .earth && detent == .collapsed { move(to: .half) }
            if lens == .grid { turnToStraits() }
        }
        .onChange(of: model.selected) { _, selected in
            guard selected != nil else { return }
            if model.lens != .earth && model.lens != .grid { model.lens = .earth }
            move(to: .half)
        }
        .onChange(of: model.focus) { _, focus in
            guard focus != nil else { return }
            if model.lens == .pulse || model.lens == .watchlist { model.lens = .earth }
            if model.lens == .sky { skyShowsGlobe = true }
            if detent == .full { move(to: .half) }
        }
        .onChange(of: model.isRefreshing) { was, isNow in
            guard was, !isNow else { return }
            refreshPulse = true
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(1))
                refreshPulse = false
            }
        }
        .task(id: model.viewport) { await updateRegionName() }
    }

    // MARK: Layout

    private func choose(_ lens: Lens) {
        model.selected = nil
        skyShowsGlobe = false
        model.lens = lens
        move(to: lens == .earth ? .collapsed : .half)
    }

    /// The straits are densest around Europe and the Middle East, so the whole-globe view turns there.
    private func turnToStraits() {
        guard model.viewport.latitudeSpan >= 70 else { return }
        model.focus = MapFocus(coordinate: Coordinate(latitude: 30, longitude: 30), distance: 14_000_000)
    }

    private func heights(_ available: CGFloat) -> [CGFloat] {
        let full = max(available - 4, 0)
        let collapsed = min(max(collapsedHeight, 150), full * 0.5)
        let half = max(min(available * 0.52, full), collapsed)
        return [collapsed, half, full]
    }

    private func stage(height: CGFloat) -> some View {
        let stops = heights(height)
        let current = stops[detent.rawValue]
        let inset = detent == .full ? stops[SheetDetent.half.rawValue] : current

        return ZStack(alignment: .bottom) {
            globe(bottomInset: inset)
                .ignoresSafeArea(edges: .top)
                .accessibilityElement(children: .contain)
                .accessibilityLabel(Text(verbatim: globeSummary))

            if model.lens == .sky && !skyShowsGlobe {
                Color.clear
                    .overlay { Image("aurora").resizable().scaledToFill() }
                    .clipped()
                    .ignoresSafeArea(edges: .top)
                    .accessibilityHidden(true)
                    .transition(.opacity)
            }

            if model.lens == .pulse {
                VStack(spacing: 0) {
                    topBar
                    PulseView()
                }
                .background(Theme.panel.ignoresSafeArea(edges: .top))
            } else if model.lens == .watchlist {
                WatchlistView()
                    .background(Theme.panel.ignoresSafeArea(edges: .top))
            } else {
                if detent != .full {
                    topBar.frame(maxHeight: .infinity, alignment: .top)
                    floatingButtons
                        .padding(.bottom, current + 16)
                        .padding(.trailing, Theme.margin)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                }
                AtlasSheet(detent: $detent, heights: stops) {
                    sheetContent
                }
                .frame(height: height, alignment: .bottom)
                .clipped()
            }
        }
    }

    private func globe(bottomInset: CGFloat) -> some View {
        // Satellites move; redraw them every ten seconds while the sky lens is on screen.
        TimelineView(.periodic(from: .now, by: model.lens == .sky && skyShowsGlobe ? 10 : 3600)) { context in
            makeGlobe(bottomInset: bottomInset, date: model.isDemo ? model.now : context.date)
        }
    }

    private func makeGlobe(bottomInset: CGFloat, date: Date) -> GlobeView {
        var globe = GlobeView()
        globe.bottomInset = bottomInset
        globe.focus = model.focus
        globe.selected = model.selected
        globe.showPlates = model.showPlates
        globe.onViewport = { viewport in
            if model.viewport != viewport { model.viewport = viewport }
        }
        globe.onSelectEvent = { model.select($0) }
        globe.onSelectChokepoint = { model.route = .chokepoint($0) }

        switch model.lens {
        case .earth, .pulse, .watchlist:
            let events = model.events
            globe.events = chip.map { kind in events.filter { $0.kind == kind } } ?? events
            if model.filter.kinds.contains(.wildfire), chip == nil || chip == .wildfire {
                globe.heat = model.heat
            }
            globe.places = model.places
            globe.showPlaceRadius = true
            globe.chokepoints = model.showStraits ? Catalog.chokepoints : []
        case .grid:
            globe.chokepoints = Catalog.chokepoints
            globe.labelChokepoints = true
        case .sky:
            guard skyShowsGlobe else { break }
            let orbits = model.orbits
            globe.satellites = orbits.prefix(150).map { Orbit.position(of: $0, at: date) }
            if let station = orbits.first(where: { $0.name.hasPrefix("ISS") }) {
                globe.track = Orbit.groundTrack(of: station, from: date, minutes: 95, step: 1)
            }
            globe.aurora = model.aurora
        }
        return globe
    }

    // MARK: Chrome

    private var title: String {
        if model.lens == .earth, let regionName { return regionName }
        return model.lens.title
    }

    /// What VoiceOver says when the globe takes focus.
    private var globeSummary: String {
        let count = model.visibleEvents.count
        return "Globe, \(count) \(count == 1 ? "event" : "events") in view. The map title opens this view in words."
    }

    private var shownFetchedAt: Date? {
        switch model.lens {
        case .sky: model.fetchedAt(.swpcKp)
        case .pulse: model.fetchedAt(.gdacs)
        case .earth, .grid, .watchlist: model.fetchedAt
        }
    }

    private var topBar: some View {
        HStack(alignment: .top, spacing: 8) {
            VStack(alignment: .leading, spacing: 4) {
                // The map title opens the view written out in sentences.
                Button {
                    model.route = .textSummary
                } label: {
                    Text(verbatim: title)
                        .font(.prismTitle)
                        .foregroundStyle(Theme.primary)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                        .contentShape(Rectangle())
                }
                .pressable()
                .accessibilityHint("Shows this view in words")
                .accessibilityAddTraits(.isHeader)
                FreshnessLabel(fetchedAt: shownFetchedAt, isOffline: model.isOffline, now: model.now)
            }
            Spacer(minLength: 0)
            IconButton(symbol: "magnifyingglass", label: "Search") { model.route = .search }
            IconButton(symbol: "square.3.layers.3d", label: "Layers") { model.route = .layers }
        }
        .padding(.horizontal, Theme.margin)
        .padding(.top, 8)
        .padding(.bottom, 12)
        .background {
            LinearGradient(colors: [Theme.space.opacity(0.75), Theme.space.opacity(0)],
                           startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea(edges: .top)
                .allowsHitTesting(false)
        }
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
    }

    private var floatingButtons: some View {
        VStack(spacing: 8) {
            if model.lens == .sky {
                IconButton(symbol: skyShowsGlobe ? "photo" : "globe",
                           label: skyShowsGlobe ? "Show the aurora photo" : "Show satellites and aurora on the globe") {
                    withAnimation(Motion.animation(Motion.standard, reduceMotion: reduceMotion)) {
                        skyShowsGlobe.toggle()
                    }
                }
            }
            IconButton(symbol: "scope", label: "Show the whole globe") {
                model.selected = nil
                if model.lens == .sky { skyShowsGlobe = true }
                model.focus = MapFocus(coordinate: model.viewport.center, distance: GlobeView.worldDistance)
            }
            .overlay { PulseRing(active: refreshPulse).frame(width: 36, height: 36) }
        }
    }

    // MARK: Sheet

    @ViewBuilder
    private var sheetContent: some View {
        if let selected = model.selected {
            SelectionCard(event: selected)
        } else {
            switch model.lens {
            case .earth, .pulse: EarthSheet(detent: detent, chip: $chip)
            case .sky: SkyView()
            case .grid: GridSheet(detent: detent)
            case .watchlist: EmptyView()
            }
        }
    }

    private func move(to target: SheetDetent) {
        withAnimation(Motion.animation(Motion.slow, reduceMotion: reduceMotion)) { detent = target }
    }

    /// Names the country or sea in the middle of the screen once zoomed in.
    private func updateRegionName() async {
        let viewport = model.viewport
        guard viewport.latitudeSpan < 40, !model.isOffline else {
            regionName = nil
            return
        }
        try? await Task.sleep(for: .milliseconds(700))
        guard !Task.isCancelled else { return }
        let location = CLLocation(latitude: viewport.center.latitude, longitude: viewport.center.longitude)
        let placemark = try? await CLGeocoder().reverseGeocodeLocation(location).first
        guard !Task.isCancelled else { return }
        regionName = placemark?.country ?? placemark?.ocean
    }

    // MARK: Routes

    @ViewBuilder
    private func destination(_ route: Route) -> some View {
        switch route {
        case .eventDetail(let event): EventDetailView(event: event)
        case .chokepoint(let point): ChokepointDetailView(chokepoint: point)
        case .search: SearchView()
        case .layers: LayersView()
        case .settings: SettingsView()
        case .sources: SourcesView()
        case .paywall: PaywallView()
        case .replay: ReplayView().interactiveDismissDisabled()
        case .textSummary: TextSummaryView()
        case .addPlace(let name, let coordinate): AddPlaceView(name: name, coordinate: coordinate)
        }
    }
}

/// A three-detent sheet that follows the finger and keeps its speed when let go.
private struct AtlasSheet<Content: View>: View {
    @Binding var detent: SheetDetent
    let heights: [CGFloat]
    @ViewBuilder var content: Content

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var translation: CGFloat = 0

    private var height: CGFloat {
        let raw = heights[detent.rawValue] - translation
        let low = heights[0]
        let high = heights[heights.count - 1]
        // Resist past the ends.
        if raw > high { return high + (raw - high) * 0.15 }
        if raw < low { return low - (low - raw) * 0.3 }
        return raw
    }

    var body: some View {
        VStack(spacing: 0) {
            handle
                // A 44 point touch target that takes no extra room above the title.
                .padding(.bottom, -20)
                .zIndex(1)
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                .scrollDisabled(detent != .full)
                .clipped()
        }
        .frame(height: max(height, 0), alignment: .top)
        .background(Theme.panel)
        .clipShape(UnevenRoundedRectangle(topLeadingRadius: Theme.sheetRadius,
                                          topTrailingRadius: Theme.sheetRadius))
        .contentShape(Rectangle())
        // At full height the content scrolls, and only the handle drags the sheet.
        .gesture(drag, including: detent == .full ? .subviews : .all)
    }

    private var handle: some View {
        Capsule()
            .fill(Theme.strong)
            .frame(width: 36, height: 4)
            .padding(.top, 10)
            .frame(width: 120, height: 44, alignment: .top)
            .contentShape(Rectangle())
            .gesture(drag)
            .onTapGesture { settle(on: detent == .full ? .half : .full, velocity: 0) }
            .accessibilityElement()
            .accessibilityLabel("Sheet size")
            .accessibilityValue(detent == .collapsed ? "Small" : (detent == .half ? "Half" : "Full"))
            .accessibilityAddTraits(.isButton)
            .accessibilityAdjustableAction { direction in
                let step = direction == .increment ? 1 : -1
                if let next = SheetDetent(rawValue: detent.rawValue + step) { settle(on: next, velocity: 0) }
            }
            .accessibilityAction { settle(on: detent == .full ? .half : .full, velocity: 0) }
    }

    private var drag: some Gesture {
        DragGesture(minimumDistance: 8, coordinateSpace: .global)
            .onChanged { translation = $0.translation.height }
            .onEnded { value in
                let projected = heights[detent.rawValue] - value.predictedEndTranslation.height
                let target = SheetDetent.allCases.min {
                    abs(heights[$0.rawValue] - projected) < abs(heights[$1.rawValue] - projected)
                } ?? detent
                settle(on: target, velocity: -value.velocity.height)
            }
    }

    /// `velocity` is in points per second, positive upwards.
    private func settle(on target: SheetDetent, velocity: CGFloat) {
        let distance = heights[target.rawValue] - height
        let relative = abs(distance) > 1 ? min(max(velocity / distance, -30), 30) : 0
        let spring = Animation.interpolatingSpring(mass: 1, stiffness: 320, damping: 36,
                                                   initialVelocity: Double(relative))
        if target != detent { Haptics.selection() }
        withAnimation(Motion.animation(spring, reduceMotion: reduceMotion)) {
            detent = target
            translation = 0
        }
    }
}
