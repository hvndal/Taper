import UIKit

/// Haptics for key moments only: selection snap, place added, error, purchase.
@MainActor
enum Haptics {
    /// Something snapped into place: a marker, a sheet detent, a lens.
    static func selection() {
        UISelectionFeedbackGenerator().selectionChanged()
    }

    /// A place was added to the watchlist.
    static func success() {
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }

    static func error() {
        UINotificationFeedbackGenerator().notificationOccurred(.error)
    }

    /// Pro was purchased or restored.
    static func purchase() {
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }
}
