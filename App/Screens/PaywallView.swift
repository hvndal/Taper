import SwiftUI
import StoreKit
import PrismCore

struct PaywallView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    private var store: Store { Store.shared }

    var body: some View {
        ZStack(alignment: .topLeading) {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    PhotoHeader(name: "citylights", height: 400)
                        .overlay {
                            LinearGradient(colors: [.clear, Theme.space], startPoint: .center, endPoint: .bottom)
                        }
                    Text("Keep watch on more of the world")
                        .font(.prismDisplay)
                        .foregroundStyle(Theme.primary)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, Theme.margin)
                        .padding(.bottom, 16)
                        .accessibilityAddTraits(.isHeader)
                    feature("bookmark", String(localized: "As many places as you like"),
                            String(localized: "The free app includes one."))
                    feature("clock", String(localized: "Replay the last 72 hours"),
                            String(localized: "See events in the order they happened."))
                    feature("square.grid.2x2", String(localized: "Home and Lock Screen widgets"),
                            String(localized: "For any place on your watchlist."))
                }
                .padding(.bottom, 16)
            }
            .ignoresSafeArea(edges: .top)

            IconButton(symbol: "xmark", label: String(localized: "Close")) { close() }
                .padding(.horizontal, Theme.margin)
                .padding(.top, 12)
        }
        .background(Theme.space)
        .safeAreaInset(edge: .bottom) { actions }
        .onAppear { store.errorMessage = nil }
        .onChange(of: store.errorMessage) { _, error in
            if error != nil { Haptics.error() }
        }
        .toolbar(.hidden, for: .navigationBar)
    }

    private func close() {
        if model.route == .paywall {
            model.route = nil
        } else {
            dismiss()
        }
    }

    private func feature(_ symbol: String, _ title: String, _ detail: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: symbol)
                .foregroundStyle(Theme.primary)
                .frame(width: 22)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(verbatim: title)
                    .font(.prismBodyStrong)
                    .foregroundStyle(Theme.primary)
                Text(verbatim: detail)
                    .font(.prismLabel)
                    .foregroundStyle(Theme.secondary)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, Theme.margin)
        .padding(.vertical, 8)
        .accessibilityElement(children: .combine)
    }

    /// The price is always the store's own localized string.
    private var buyTitle: String {
        if store.isPurchasing { return String(localized: "Working…") }
        if let price = store.product?.displayPrice { return String(localized: "Buy once for \(price)") }
        return String(localized: "Buy once")
    }

    private var actions: some View {
        VStack(spacing: 8) {
            if model.isPro {
                Label("You have Prism Pro.", systemImage: "checkmark")
                    .font(.prismBodyStrong)
                    .foregroundStyle(Theme.primary)
                PrismButton(String(localized: "Done"), style: .secondary) { close() }
            } else {
                if let error = store.errorMessage {
                    Label(error, systemImage: "exclamationmark.triangle")
                        .font(.prismLabel)
                        .foregroundStyle(Theme.primary)
                }
                PrismButton(buyTitle) {
                    Task { await store.purchase(model: model) }
                }
                .disabled(store.isPurchasing)
                Text("No subscription. Earthquakes, fires, storms and every other hazard stay free.")
                    .font(.prismLabel)
                    .foregroundStyle(Theme.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                PrismButton(String(localized: "Restore purchase"), style: .quiet) {
                    Task { await store.restore(model: model) }
                }
                .disabled(store.isPurchasing)
            }
        }
        .padding(.horizontal, Theme.margin)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity)
        .background(Theme.space)
    }
}
