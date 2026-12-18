import SwiftUI
import UIBase
import WorkshopTheme

/// One real state that a light shows. A light always sits beside a word.
@available(macOS 14, *)
public enum StatusLightState: String, Sendable, CaseIterable, Equatable {
    case ok, warn, fail, busy, live, neutral, info

    /// The tone of a pill or notice that carries this state.
    public var tone: Tone {
        switch self {
        case .ok: .success
        case .warn: .warning
        case .fail: .danger
        case .busy: .accent
        case .live: .signal
        case .neutral: .neutral
        case .info: .info
        }
    }

    /// How the light moves.
    public var motion: StatusLightMotion {
        switch self {
        case .busy: .pulse
        case .live: .diamond
        case .ok, .warn, .fail, .neutral, .info: .steady
        }
    }

    /// The light's colour in a theme.
    public func color(in theme: ThemeTokens) -> ThemeColor {
        switch self {
        case .neutral: theme.colors.text300
        case .ok, .warn, .fail, .busy, .live, .info: theme.style(for: tone).foreground
        }
    }
}

/// The movement of a status light.
@available(macOS 14, *)
public enum StatusLightMotion: Sendable, Equatable {
    /// A still square.
    case steady
    /// A square that pulses while a request is in flight.
    case pulse
    /// A still square turned 45°, for something happening now.
    case diamond
}

/// A 6pt square light, always paired with its word.
@available(macOS 14, *)
public struct StatusLight: InspectableComponent {
    private let state: StatusLightState
    private let word: String
    @Environment(\.workshopTheme) private var theme

    /// - Parameters:
    ///   - state: The state the light shows.
    ///   - word: The state in words. The light never carries meaning alone.
    public init(state: StatusLightState, word: String) {
        self.state = state
        self.word = word
    }

    public var componentDescriptor: ComponentDescriptor {
        ComponentDescriptor(
            id: "atom.status-light.\(state.rawValue)",
            name: "StatusLight",
            atomicLevel: .atom,
            kind: .control,
            properties: [
                ComponentProperty(name: "state", value: state.rawValue, group: "state"),
                ComponentProperty(name: "word", value: word, group: "content"),
            ]
        )
    }

    public var componentBody: some View {
        HStack(spacing: theme.space.s1_5) {
            StatusLightMark(state: state)
            Text(word)
                .font(theme.font(\.caption))
                .foregroundStyle(theme.color(\.text200))
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(word)
    }
}

/// The light alone, for places that draw the word themselves. It is hidden from assistive technology.
@available(macOS 14, *)
public struct StatusLightMark: View {
    private let state: StatusLightState
    private let colorOverride: ThemeColor?
    @Environment(\.workshopTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// - Parameters:
    ///   - state: The state the light shows.
    ///   - color: Replaces the state's colour, for example with an agent's colour in a roster.
    public init(state: StatusLightState, color: ThemeColor? = nil) {
        self.state = state
        self.colorOverride = color
    }

    public var body: some View {
        Rectangle()
            .fill((colorOverride ?? state.color(in: theme)).color)
            .frame(width: theme.size.led, height: theme.size.led)
            .rotationEffect(.degrees(state.motion == .diamond ? 45 : 0))
            .modifier(PulseModifier(isActive: state.motion == .pulse && !reduceMotion, period: theme.duration.pulse))
            .animation(Motion.animation(\.slow, in: theme, reduceMotion: reduceMotion), value: state)
            .accessibilityHidden(true)
    }
}

/// Pulses the opacity of its content once per period while active.
@available(macOS 14, *)
struct PulseModifier: ViewModifier {
    let isActive: Bool
    let period: Double

    /// The lowest opacity of a pulse.
    static let floor: Double = 0.35

    func body(content: Content) -> some View {
        if isActive {
            content.phaseAnimator([1, Self.floor]) { view, opacity in
                view.opacity(opacity)
            } animation: { _ in
                .easeInOut(duration: period / 2)
            }
        } else {
            content
        }
    }
}

/// A square pill that carries a light and a word on its tone's soft ground.
@available(macOS 14, *)
public struct StatusPill: InspectableComponent {
    private let state: StatusLightState
    private let label: String
    @Environment(\.workshopTheme) private var theme

    /// - Parameters:
    ///   - state: The state, which also picks the tone.
    ///   - label: The state in words, such as "Connected" or "Update ready".
    public init(state: StatusLightState, label: String) {
        self.state = state
        self.label = label
    }

    public var componentDescriptor: ComponentDescriptor {
        ComponentDescriptor(
            id: "atom.status-pill.\(state.rawValue)",
            name: "StatusPill",
            atomicLevel: .atom,
            kind: .control,
            properties: [
                ComponentProperty(name: "state", value: state.rawValue, group: "state"),
                ComponentProperty(name: "label", value: label, group: "content"),
            ]
        )
    }

    public var componentBody: some View {
        let style = theme.style(for: state.tone)
        HStack(spacing: theme.space.s1_5) {
            StatusLightMark(state: state)
            Text(label).font(theme.font(\.caption))
        }
        .foregroundStyle(style.foreground.color)
        .padding(.horizontal, theme.space.s2)
        .frame(height: theme.size.tag)
        .background(style.ground.color)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(label)
    }
}
