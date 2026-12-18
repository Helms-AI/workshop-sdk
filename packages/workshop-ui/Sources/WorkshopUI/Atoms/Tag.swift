import SwiftUI
import UIBase
import WorkshopTheme

/// The tones a tag may carry.
@available(macOS 14, *)
public enum TagTone: String, Sendable, CaseIterable, Equatable {
    case neutral, accent, success, warning, danger, info, signal, proposed

    /// The shared tone this tag tone resolves to.
    public var tone: Tone {
        switch self {
        case .neutral: .neutral
        case .accent: .accent
        case .success: .success
        case .warning: .warning
        case .danger: .danger
        case .info: .info
        case .signal: .signal
        case .proposed: .proposed
        }
    }
}

/// A short mono label for one fact: a state, a count, a role, or (with `preserveCase: true`) a technical identifier.
/// Never a button.
@available(macOS 14, *)
public struct Tag: InspectableComponent {
    public let text: String
    public let tone: TagTone
    public let preserveCase: Bool
    @Environment(\.workshopTheme) private var theme

    /// - Parameters:
    ///   - text: One or two words, or a case-sensitive identifier when `preserveCase` is `true`.
    ///   - tone: The meaning. Proposed draws a dashed outline for parts whose contract does not exist yet.
    ///   - preserveCase: Keeps the exact casing of `text` instead of uppercasing it (use for contract IDs, paths, flags, and git refs).
    public init(_ text: String, tone: TagTone = .neutral, preserveCase: Bool = false) {
        self.text = text
        self.tone = tone
        self.preserveCase = preserveCase
    }

    /// The exact string rendered inside the tag.
    public var displayText: String {
        preserveCase ? text : text.uppercased()
    }

    public var componentDescriptor: ComponentDescriptor {
        ComponentDescriptor(
            id: "atom.tag.\(text)",
            name: "Tag",
            atomicLevel: .atom,
            kind: .control,
            properties: [
                ComponentProperty(name: "tone", value: tone.rawValue, group: "style"),
                ComponentProperty(name: "preserveCase", value: preserveCase ? "true" : "false", group: "style"),
            ]
        )
    }

    public var componentBody: some View {
        let style = theme.style(for: tone.tone)
        Text(verbatim: displayText)
            .font(theme.monospaced(\.label, weight: .medium))
            .foregroundStyle(style.foreground.color)
            .lineLimit(1)
            .truncationMode(preserveCase ? .middle : .tail)
            .padding(.horizontal, theme.space.s1_5)
            .frame(height: theme.size.tag)
            .background(style.ground.color)
            .surfaceBorder(tone == .neutral ? theme.colors.line200 : style.rule, dashed: style.isDashed)
            .accessibilityLabel(text)
    }
}

/// Convenience tag for technical identifiers (contract IDs, file paths, git refs, CLI flags) that always preserves exact casing.
@available(macOS 14, *)
public struct CodeTag: View {
    public let text: String
    public let tone: TagTone

    public init(_ text: String, tone: TagTone = .neutral) {
        self.text = text
        self.tone = tone
    }

    public var body: some View {
        Tag(text, tone: tone, preserveCase: true)
    }
}

/// A 1px rule in `line-200`.
@available(macOS 14, *)
public struct Hairline: View {
    private let axis: Axis
    @Environment(\.workshopTheme) private var theme

    /// - Parameter axis: Horizontal draws a full-width rule, vertical a full-height one.
    public init(_ axis: Axis = .horizontal) {
        self.axis = axis
    }

    public var body: some View {
        Rectangle()
            .fill(theme.color(\.line200))
            .frame(
                width: axis == .vertical ? Metrics.hairline : nil,
                height: axis == .horizontal ? Metrics.hairline : nil
            )
            .accessibilityHidden(true)
    }
}
