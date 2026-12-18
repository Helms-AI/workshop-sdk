import SwiftUI
import UIBase
import WorkshopTheme

/// The tones of an inline notice.
@available(macOS 14, *)
public enum NoticeTone: String, Sendable, CaseIterable, Equatable {
    case info, success, warning, danger

    /// The shared tone.
    public var tone: Tone {
        switch self {
        case .info: .info
        case .success: .success
        case .warning: .warning
        case .danger: .danger
        }
    }

    /// The SF Symbol that repeats the tone, so state never rests on colour alone.
    public var symbol: String {
        switch self {
        case .info: "info.circle"
        case .success: "checkmark.circle"
        case .warning: "exclamationmark.triangle"
        case .danger: "xmark.octagon"
        }
    }

    /// The spoken prefix for assistive technology.
    public var spokenName: String {
        switch self {
        case .info: "Note"
        case .success: "Done"
        case .warning: "Warning"
        case .danger: "Error"
        }
    }
}

/// One or two sentences about the state of a page or form, with a bar on its left edge.
@available(macOS 14, *)
public struct InlineNotice: InspectableComponent {
    private let tone: NoticeTone
    private let message: String
    private let onDismiss: (() -> Void)?
    @Environment(\.workshopTheme) private var theme

    /// - Parameters:
    ///   - tone: The meaning.
    ///   - message: What happened and what to do next.
    ///   - onDismiss: Shows a close button when set.
    public init(tone: NoticeTone, message: String, onDismiss: (() -> Void)? = nil) {
        self.tone = tone
        self.message = message
        self.onDismiss = onDismiss
    }

    public var componentDescriptor: ComponentDescriptor {
        ComponentDescriptor(
            id: "molecule.inline-notice.\(tone.rawValue)",
            name: "InlineNotice",
            atomicLevel: .molecule,
            kind: .surface,
            properties: [
                ComponentProperty(name: "tone", value: tone.rawValue, group: "style"),
                ComponentProperty(name: "dismissible", value: onDismiss != nil ? "true" : "false", group: "behavior"),
            ]
        )
    }

    public var componentBody: some View {
        let style = theme.style(for: tone.tone)
        HStack(alignment: .firstTextBaseline, spacing: theme.space.s2) {
            Image(systemName: tone.symbol).accessibilityHidden(true)
            Text(message)
                .foregroundStyle(theme.color(\.text100))
                .frame(maxWidth: .infinity, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)
            if let onDismiss {
                Button(action: onDismiss) { Image(systemName: "xmark") }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Dismiss")
            }
        }
        .font(theme.font(\.small))
        .foregroundStyle(style.foreground.color)
        .padding(.vertical, theme.space.s2)
        .padding(.horizontal, theme.space.s3)
        .background(style.ground.color)
        .overlay(alignment: .leading) {
            Rectangle().fill(style.rule.color).frame(width: theme.space.s0_5)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("\(tone.spokenName): \(message)")
    }
}

/// Where an empty state sits, which sets its padding.
@available(macOS 14, *)
public enum EmptyStatePlacement: String, Sendable, CaseIterable, Equatable {
    /// On a page or sheet: `space-5` padding.
    case standalone
    /// Inside a panel: `space-4` padding.
    case panel
}

/// Plain for "nothing here yet", error for "could not load".
@available(macOS 14, *)
public enum EmptyStateVariant: String, Sendable, CaseIterable, Equatable {
    case plain, error
}

/// A labelled action with its handler.
@available(macOS 14, *)
public struct ActionItem {
    public let title: String
    public let perform: () -> Void

    public init(_ title: String, perform: @escaping () -> Void) {
        self.title = title
        self.perform = perform
    }
}

/// One framed container that holds a title, a sentence and at most one action.
@available(macOS 14, *)
public struct EmptyState: InspectableComponent {
    private let variant: EmptyStateVariant
    private let placement: EmptyStatePlacement
    private let title: String
    private let message: String
    private let action: ActionItem?
    @Environment(\.workshopTheme) private var theme

    public init(
        _ variant: EmptyStateVariant = .plain, placement: EmptyStatePlacement = .standalone,
        title: String, message: String, action: ActionItem? = nil
    ) {
        self.variant = variant
        self.placement = placement
        self.title = title
        self.message = message
        self.action = action
    }

    public var componentDescriptor: ComponentDescriptor {
        ComponentDescriptor(
            id: "molecule.empty-state.\(variant.rawValue)",
            name: "EmptyState (\(title))",
            atomicLevel: .molecule,
            kind: .surface,
            properties: [
                ComponentProperty(name: "variant", value: variant.rawValue, group: "style"),
                ComponentProperty(name: "placement", value: placement.rawValue, group: "layout"),
            ]
        )
    }

    public var componentBody: some View {
        let isError = variant == .error
        VStack(alignment: .leading, spacing: theme.space.s2) {
            Text(title)
                .font(theme.font(\.ui, weight: .semibold))
                .foregroundStyle(isError ? theme.color(\.rose) : theme.color(\.text100))
            Text(message)
                .font(theme.font(\.small))
                .foregroundStyle(theme.color(\.text200))
                .fixedSize(horizontal: false, vertical: true)
            if let action {
                Button(action.title, action: action.perform).buttonStyle(.workshop(.default, size: .small))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(placement == .panel ? theme.space.s4 : theme.space.s5)
        .background(isError ? theme.color(\.roseSoft) : .clear)
        .surfaceBorder(isError ? theme.colors.rose : theme.colors.line300, dashed: !isError)
        .accessibilityElement(children: .contain)
    }
}
