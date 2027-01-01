import SwiftUI

/// Quiet and crisp: short eases, no bounce, exits faster than entrances.
enum Motion {
    static let quickDuration: Double = 0.14
    static let standardDuration: Double = 0.22
    static let slowDuration: Double = 0.34
    static let pressDuration: Double = 0.12
    static let fadeDuration: Double = 0.2
    static let pressScale: CGFloat = 0.97

    static let quick = Animation.easeOut(duration: quickDuration)
    static let standard = Animation.easeOut(duration: standardDuration)
    static let slow = Animation.easeInOut(duration: slowDuration)
    static let enter = Animation.easeOut(duration: standardDuration)
    static let exit = Animation.easeIn(duration: quickDuration)

    /// Under Reduce Motion every animation becomes a short fade-paced ease.
    static func animation(_ animation: Animation, reduceMotion: Bool) -> Animation {
        reduceMotion ? .easeInOut(duration: fadeDuration) : animation
    }

    /// Slides in from an edge; only fades under Reduce Motion. Leaves faster than it arrives.
    static func transition(edge: Edge, reduceMotion: Bool) -> AnyTransition {
        let base: AnyTransition = reduceMotion ? .opacity : .move(edge: edge).combined(with: .opacity)
        return .asymmetric(
            insertion: base.animation(animation(enter, reduceMotion: reduceMotion)),
            removal: base.animation(animation(exit, reduceMotion: reduceMotion))
        )
    }
}

/// The app's one signature motion: a thin ring spreading once, like a seismic wave.
/// It plays each time `active` becomes true (or on appear if already true) and never loops.
/// Put it in an overlay or background of the thing it marks; it takes that size.
struct PulseRing: View {
    var active: Bool
    var color: Color = Theme.primary

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var spread = false

    var body: some View {
        Circle()
            .stroke(color, lineWidth: 1)
            .scaleEffect(reduceMotion ? 1.4 : (spread ? 2.4 : 1))
            .opacity(active && !spread ? 0.9 : 0)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .task(id: active) {
                var reset = Transaction()
                reset.disablesAnimations = true
                withTransaction(reset) { spread = false }
                guard active else { return }
                // One frame at the start state, otherwise there is nothing to animate from.
                try? await Task.sleep(for: .milliseconds(30))
                guard !Task.isCancelled else { return }
                withAnimation(.easeOut(duration: 0.9)) { spread = true }
            }
    }
}

/// Press feedback on finger down.
struct PressableButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        PressableBody(configuration: configuration)
    }

    private struct PressableBody: View {
        let configuration: ButtonStyleConfiguration
        @Environment(\.accessibilityReduceMotion) private var reduceMotion

        var body: some View {
            let pressed = configuration.isPressed
            configuration.label
                .scaleEffect(pressed && !reduceMotion ? Motion.pressScale : 1)
                .opacity(pressed ? 0.75 : 1)
                .animation(.easeOut(duration: pressed ? Motion.pressDuration : 0.1), value: pressed)
        }
    }
}

extension View {
    /// Apply to a Button, Link, NavigationLink or ShareLink (or a container of them).
    func pressable() -> some View {
        buttonStyle(PressableButtonStyle())
    }
}
