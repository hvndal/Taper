import SwiftUI
import Network
import PrismCore

@main
@MainActor
struct PrismApp: App {
    @State private var model: AppModel
    @State private var loaded = false
    /// An event link that arrived before its event had been downloaded.
    @State private var pendingEvent: String?
    @State private var connectivity = Connectivity()
    @Environment(\.scenePhase) private var scenePhase

    init() {
        let model = AppModel()
        _model = State(initialValue: model)
        // Background tasks must be registered before launch finishes.
        BackgroundRefresh.register(model: model)
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(model)
                .task { await start() }
                // Refresh on return to the app and every five minutes while it is open.
                .task(id: scenePhase) { await keepFresh() }
                .onChange(of: scenePhase) { _, phase in
                    if phase == .background { BackgroundRefresh.schedule() }
                }
                .onChange(of: model.isOffline) { _, offline in
                    guard !offline, loaded else { return }
                    Task {
                        await model.service.retryUnreachable()
                        await model.refresh(force: false)
                    }
                }
                .onOpenURL { open($0) }
        }
    }

    private func start() async {
        guard !loaded else { return }
        let screen = LaunchOptions.screen
        if let screen { model.hasOnboarded = screen != "welcome" && screen != "choose" }
        if !model.isDemo { connectivity.start(model: model) }
        Task { await Store.shared.start(model: model) }
        #if DEBUG
        // UI tests ask for Pro screens before the store has answered.
        if model.isDemo && ProcessInfo.processInfo.arguments.contains("-pro") { model.isPro = true }
        #endif
        await model.load()
        loaded = true
        if let screen { show(screen) }
        // Open facing the strongest recent earthquake rather than empty ocean.
        // `-noFocus` tests markers added at launch with no camera move, so this one is skipped there.
        let movesCamera = !(model.isDemo && ProcessInfo.processInfo.arguments.contains("-noFocus"))
        if movesCamera, model.lens == .earth, let strongest = model.events.filter({ $0.kind == .quake })
            .max(by: { ($0.magnitude ?? 0) < ($1.magnitude ?? 0) }) {
            model.focus = MapFocus(coordinate: strongest.coordinate, distance: GlobeView.worldDistance)
        }
        openPendingEvent()
        await Notifications.check(model: model)
    }

    private func keepFresh() async {
        guard scenePhase == .active else { return }
        while !Task.isCancelled {
            if loaded {
                await model.refresh(force: false)
                await Notifications.check(model: model)
            }
            try? await Task.sleep(for: .seconds(300))
        }
    }

    /// `prism://earth`, `prism://replay`, ... and `prism://event/<id>`.
    private func open(_ url: URL) {
        guard url.scheme == "prism", let name = url.host() else { return }
        if name == "event" {
            pendingEvent = url.pathComponents.dropFirst().joined(separator: "/")
            openPendingEvent()
            // A widget may know about an event the app has not fetched yet.
            if loaded && pendingEvent != nil {
                Task {
                    await model.refresh(force: false)
                    openPendingEvent()
                    pendingEvent = nil
                }
            }
            return
        }
        guard model.hasOnboarded else { return }
        show(name)
    }

    private func openPendingEvent() {
        guard let id = pendingEvent,
              let event = (model.allEvents + model.notices).first(where: { $0.id == id }) else { return }
        model.route = .eventDetail(event)
        pendingEvent = nil
    }

    private func show(_ screen: String) {
        switch screen {
        case "earth", "sky", "grid", "pulse", "watchlist":
            model.route = nil
            model.selected = nil
            model.lens = Lens(rawValue: screen) ?? .earth
        case "detail":
            if let event = model.events.first(where: \.isStrong) ?? model.events.first {
                model.route = .eventDetail(event)
            }
        case "chokepoint":
            if let point = Catalog.chokepoints.first(where: { $0.id == "suez" }) {
                model.route = .chokepoint(point)
            }
        case "search": model.route = .search
        case "layers": model.route = .layers
        case "settings": model.route = .settings
        case "sources": model.route = .sources
        case "paywall": model.route = .paywall
        case "replay": model.route = model.isPro ? .replay : .paywall
        case "summary": model.route = .textSummary
        case "addplace":
            let demo = model.isDemo ? model.places.first : nil
            model.route = .addPlace(name: demo?.name ?? "", coordinate: demo?.coordinate ?? model.viewport.center)
        default: break
        }
    }
}

/// Keeps `model.isOffline` in step with the network path.
private final class Connectivity {
    private let monitor = NWPathMonitor()
    private var started = false

    @MainActor
    func start(model: AppModel) {
        guard !started else { return }
        started = true
        monitor.pathUpdateHandler = { path in
            let offline = path.status != .satisfied
            Task { @MainActor in
                if model.isOffline != offline { model.isOffline = offline }
            }
        }
        monitor.start(queue: DispatchQueue(label: "com.hvndal.prism.network"))
    }
}
