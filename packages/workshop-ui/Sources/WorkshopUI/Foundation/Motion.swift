import SwiftUI
import WorkshopTheme

/// Animations derived from the theme's durations. Every helper returns nil under Reduce Motion.
@available(macOS 14, *)
public enum Motion {
    /// The theme's standard ease-out over one of its durations.
    public static func animation(
        _ duration: KeyPath<ThemeTokens.Duration, Double>, in theme: ThemeTokens, reduceMotion: Bool
    ) -> Animation? {
        theme.animation(duration, reduceMotion: reduceMotion)
    }

    /// The ease-out for a revealed block, started after its stagger delay.
    public static func reveal(index: Int, in theme: ThemeTokens, reduceMotion: Bool) -> Animation? {
        guard let base = animation(\.reveal, in: theme, reduceMotion: reduceMotion) else { return nil }
        return base.delay(revealDelay(index: index, in: theme))
    }

    /// The stagger delay of the block at `index`. Blocks after the eighth start together.
    public static func revealDelay(index: Int, in theme: ThemeTokens) -> Double {
        Double(min(max(index, 0), maximumStagger)) * theme.duration.stagger
    }

    /// The index after which revealed blocks stop staggering.
    public static let maximumStagger = 8
}

/// Fades a block in and lifts it by a small offset the first time it appears.
@available(macOS 14, *)
public struct RevealModifier: ViewModifier {
    private let index: Int
    @Environment(\.workshopTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isShown: Bool

    /// - Parameters:
    ///   - index: The block's position, used for the stagger delay.
    ///   - isInitiallyShown: Starts the block in place. Snapshots and tests use it.
    public init(index: Int, isInitiallyShown: Bool = false) {
        self.index = index
        _isShown = State(initialValue: isInitiallyShown)
    }

    public func body(content: Content) -> some View {
        let visible = isShown || reduceMotion
        content
            .opacity(visible ? 1 : 0)
            .offset(y: visible ? 0 : theme.space.s1)
            .onAppear { show() }
    }

    private func show() {
        withAnimation(Motion.reveal(index: index, in: theme, reduceMotion: reduceMotion)) { isShown = true }
    }
}

@available(macOS 14, *)
extension View {
    /// Fades and lifts the view into place once. Under Reduce Motion the view is simply there.
    public func reveal(index: Int = 0) -> some View {
        modifier(RevealModifier(index: index))
    }
}
