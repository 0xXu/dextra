import SwiftUI

/// One vocabulary for movement: things pop out of the pointer, settle into place, or fade.
struct Motion: DynamicProperty {
    @Environment(\.accessibilityReduceMotion) var reduced

    /// Rows, the fold and cards moving to a new place.
    var settle: Animation? { reduced ? nil : .spring(duration: 0.34, bounce: 0.16) }
    /// A menu or the palette appearing.
    var pop: Animation { reduced ? .easeOut(duration: 0.1) : .spring(duration: 0.26, bounce: 0.24) }
    var fade: Animation { .easeOut(duration: reduced ? 0.1 : 0.15) }

    var reveal: AnyTransition {
        reduced ? .opacity : .asymmetric(insertion: .opacity.combined(with: .offset(y: 6)), removal: .opacity)
    }
    var drop: AnyTransition {
        reduced ? .opacity : .opacity.combined(with: .scale(scale: 0.96, anchor: .top)).combined(with: .offset(y: -10))
    }
    func page(forward: Bool) -> AnyTransition {
        reduced ? .opacity : .asymmetric(insertion: .opacity.combined(with: .offset(x: forward ? 22 : -22)),
                                         removal: .identity)
    }
}

/// Grows from its own corner when it appears, like a menu leaving the pointer.
struct PopIn: ViewModifier {
    var anchor = UnitPoint.topLeading
    @State private var shown = false
    private var motion = Motion()

    init(anchor: UnitPoint = .topLeading) { self.anchor = anchor }

    func body(content: Content) -> some View {
        content
            .scaleEffect(shown || motion.reduced ? 1 : 0.86, anchor: anchor)
            .opacity(shown ? 1 : 0)
            .onAppear { withAnimation(motion.pop) { shown = true } }
    }
}

struct QuietButtonStyle: ButtonStyle {
    var radius: CGFloat = 8

    func makeBody(configuration: Configuration) -> some View {
        QuietBody(configuration: configuration, radius: radius)
    }

    private struct QuietBody: View {
        let configuration: Configuration
        let radius: CGFloat
        @State private var hovered = false
        @Environment(\.isEnabled) private var enabled
        private var motion = Motion()

        init(configuration: Configuration, radius: CGFloat) {
            self.configuration = configuration
            self.radius = radius
        }

        var body: some View {
            configuration.label
                .background(.primary.opacity(configuration.isPressed ? 0.10 : hovered ? 0.055 : 0), in: .rect(cornerRadius: radius))
                .scaleEffect(configuration.isPressed && !motion.reduced ? 0.985 : 1)
                .opacity(enabled ? 1 : 0.35)
                .animation(.easeOut(duration: 0.1), value: configuration.isPressed)
                .animation(.easeOut(duration: 0.1), value: hovered)
                .onHover { hovered = $0 }
        }
    }
}

/// The single main action on a page: ink on marker yellow in both appearances.
struct MarkerButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(Color.markerInk)
            .padding(.horizontal, 13).frame(height: 28)
            .background(Color.marker, in: .rect(cornerRadius: 8))
            .brightness(configuration.isPressed ? -0.08 : 0)
            .opacity(enabled ? 1 : 0.45)
            .contentShape(Rectangle())
    }
}
