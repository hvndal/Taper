import Foundation
import Observation
import StoreKit

/// The single one-time purchase, Prism Pro.
@MainActor
@Observable
final class Store {
    static let shared = Store()
    private static let productID = "com.hvndal.prism.pro"

    var product: Product?
    var isPurchasing = false
    var errorMessage: String?

    @ObservationIgnored private var updates: Task<Void, Never>?

    private init() {}

    func start(model: AppModel) async {
        if updates == nil {
            updates = Task { [weak self] in
                for await result in Transaction.updates {
                    if case .verified(let transaction) = result {
                        await transaction.finish()
                    }
                    await self?.refreshEntitlement(model: model)
                }
            }
        }
        await refreshEntitlement(model: model)
        #if DEBUG
        // The `-screen replay` launch can be routed to the paywall before the demo unlock above ran.
        if model.isPro && model.isDemo && model.route == .paywall && LaunchOptions.screen == "replay" {
            model.route = .replay
        }
        #endif
        await loadProduct()
    }

    func purchase(model: AppModel) async {
        guard !isPurchasing else { return }
        isPurchasing = true
        errorMessage = nil
        defer { isPurchasing = false }
        if product == nil { await loadProduct() }
        guard let product else {
            errorMessage = "The App Store is not available right now. Try again later."
            return
        }
        do {
            switch try await product.purchase() {
            case .success(let verification):
                if case .verified(let transaction) = verification {
                    await transaction.finish()
                    await refreshEntitlement(model: model)
                    if model.isPro { Haptics.purchase() }
                } else {
                    errorMessage = "The purchase could not be verified."
                }
            case .pending:
                errorMessage = "The purchase is waiting for approval."
            case .userCancelled:
                break
            @unknown default:
                break
            }
        } catch {
            errorMessage = "The purchase did not go through. \(error.localizedDescription)"
        }
    }

    func restore(model: AppModel) async {
        guard !isPurchasing else { return }
        isPurchasing = true
        errorMessage = nil
        defer { isPurchasing = false }
        do {
            try await AppStore.sync()
            await refreshEntitlement(model: model)
            if model.isPro {
                Haptics.purchase()
            } else {
                errorMessage = "No earlier purchase was found for this Apple Account."
            }
        } catch StoreKitError.userCancelled {
            // Closing the sign-in sheet is not a failure.
        } catch {
            errorMessage = "Could not restore purchases. \(error.localizedDescription)"
        }
    }

    private func loadProduct() async {
        product = try? await Product.products(for: [Self.productID]).first
    }

    private func refreshEntitlement(model: AppModel) async {
        var owned = false
        for await result in Transaction.currentEntitlements {
            if case .verified(let transaction) = result,
               transaction.productID == Self.productID,
               transaction.revocationDate == nil {
                owned = true
            }
        }
        #if DEBUG
        // UI tests only: unlock Pro screens for screenshots, and only with bundled demo data.
        if model.isDemo && ProcessInfo.processInfo.arguments.contains("-pro") { owned = true }
        #endif
        model.isPro = owned
        if var state = SharedStore.load(), state.isPro != owned {
            state.isPro = owned
            SharedStore.save(state)
        }
    }
}
