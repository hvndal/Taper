import SwiftUI
import UIKit
import UserNotifications
import PrismCore

struct SettingsView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openURL) private var openURL
    @State private var savedBytes: Int?
    @State private var confirmingClear = false
    @State private var notificationsDenied = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    IconButton(symbol: "arrow.left", label: String(localized: "Back")) { model.route = nil }
                        .padding(.horizontal, Theme.margin)
                        .padding(.top, 8)
                        .padding(.bottom, 16)
                    ScreenHeader(title: String(localized: "Settings"))
                    mapSection
                    alertSection
                    readingSection
                    dataSection
                    proSection
                }
                .padding(.bottom, 24)
            }
            .background(Theme.panel)
            .toolbar(.hidden, for: .navigationBar)
        }
        .task { savedBytes = await model.cache.sizeInBytes() }
        .task {
            // Permission can be withdrawn in iOS Settings after the switch was turned on.
            let settings = await UNUserNotificationCenter.current().notificationSettings()
            if model.notificationsEnabled && settings.authorizationStatus == .denied {
                model.notificationsEnabled = false
                notificationsDenied = true
            }
        }
        .confirmationDialog("Remove saved data?", isPresented: $confirmingClear, titleVisibility: .visible) {
            Button("Remove saved data", role: .destructive) {
                Task {
                    await model.cache.clear()
                    savedBytes = await model.cache.sizeInBytes()
                }
            }
        } message: {
            Text("Prism downloads it again the next time it checks.")
        }
    }

    @ViewBuilder
    private var mapSection: some View {
        SectionLabel(String(localized: "Map"))
        Menu {
            Picker("Units", selection: Binding(get: { model.units }, set: { model.units = $0 })) {
                Text("Metric").tag(UnitSystem.metric)
                Text("Imperial").tag(UnitSystem.imperial)
            }
        } label: {
            LinkRow(symbol: "slider.horizontal.3", title: String(localized: "Units"),
                    value: model.units == .metric ? String(localized: "Metric") : String(localized: "Imperial"))
        }
        Menu {
            Picker("Smallest earthquake",
                   selection: Binding(get: { model.filter.minimumMagnitude },
                                      set: { model.filter.minimumMagnitude = $0 })) {
                ForEach([2.5, 3.5, 4.5, 5.0, 6.0], id: \.self) { value in
                    Text(verbatim: Format.magnitude(value)).tag(value)
                }
            }
        } label: {
            LinkRow(symbol: "waveform.path.ecg", title: String(localized: "Smallest earthquake"),
                    value: Format.magnitude(model.filter.minimumMagnitude))
        }
        Menu {
            Picker("Show events from",
                   selection: Binding(get: { model.filter.maxAgeDays },
                                      set: { model.filter.maxAgeDays = $0 })) {
                ForEach([1, 3, 7, 30], id: \.self) { days in
                    Text(verbatim: daysText(days)).tag(days)
                }
            }
        } label: {
            LinkRow(symbol: "clock", title: String(localized: "Show events from"),
                    value: daysText(model.filter.maxAgeDays))
        }
    }

    private func daysText(_ days: Int) -> String {
        String(localized: "Last \(days) days")
    }

    @ViewBuilder
    private var alertSection: some View {
        SectionLabel(String(localized: "Notifications"))
        Toggle(isOn: Binding(get: { model.notificationsEnabled }, set: { setNotifications($0) })) {
            Text("Earthquakes near watched places")
                .font(.prismBody)
                .foregroundStyle(Theme.primary)
        }
        .tint(Theme.tertiary)
        .padding(.horizontal, Theme.margin)
        .padding(.vertical, 12)
        footnote(String(localized: "Prism checks when iOS allows it. It is not an emergency alert."))
        if notificationsDenied {
            footnote(String(localized: "Notifications are turned off for Prism in iOS Settings."))
            Button { openSystemSettings() } label: {
                LinkRow(symbol: "gear", title: String(localized: "Open iOS Settings"))
            }
            .pressable()
        }
    }

    @ViewBuilder
    private var readingSection: some View {
        SectionLabel(String(localized: "Reading"))
        Button { openSystemSettings() } label: {
            LinkRow(symbol: "textformat.size", title: String(localized: "Text size"),
                    value: String(localized: "Follows iOS"))
        }
        .pressable()
        Button { openSystemSettings() } label: {
            LinkRow(symbol: "accessibility", title: String(localized: "Motion"),
                    value: String(localized: "Follows iOS"))
        }
        .pressable()
    }

    @ViewBuilder
    private var dataSection: some View {
        SectionLabel(String(localized: "Data"))
        NavigationLink {
            SourcesView()
        } label: {
            LinkRow(symbol: "cylinder", title: String(localized: "Sources"), value: sourcesValue)
        }
        .pressable()
        Button { confirmingClear = true } label: {
            LinkRow(symbol: "icloud.slash", title: String(localized: "Saved for offline"),
                    value: savedBytes.map {
                        ByteCountFormatter.string(fromByteCount: Int64($0), countStyle: .file)
                    })
        }
        .pressable()
    }

    private var sourcesValue: String {
        guard !model.statuses.isEmpty else { return String(localized: "Not checked") }
        let working = model.statuses.values.filter { $0.health == .fresh }.count
        return String(localized: "\(working) of \(model.statuses.count) working")
    }

    @ViewBuilder
    private var proSection: some View {
        SectionLabel("Prism")
        NavigationLink {
            PaywallView()
        } label: {
            LinkRow(symbol: "star", title: "Prism Pro",
                    value: model.isPro ? String(localized: "Unlocked") : String(localized: "One payment"))
        }
        .pressable()
    }

    private func footnote(_ text: String) -> some View {
        Text(verbatim: text)
            .font(.prismLabel)
            .foregroundStyle(Theme.tertiary)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, Theme.margin)
            .padding(.bottom, 8)
    }

    private func openSystemSettings() {
        if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
    }

    private func setNotifications(_ isOn: Bool) {
        notificationsDenied = false
        guard isOn else {
            model.notificationsEnabled = false
            return
        }
        Task {
            let granted = await Notifications.requestPermission()
            model.notificationsEnabled = granted
            notificationsDenied = !granted
            if granted { BackgroundRefresh.schedule() }
        }
    }
}
