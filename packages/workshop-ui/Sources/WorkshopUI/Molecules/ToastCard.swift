import SwiftUI
import UIBase
import WorkshopTheme

/// One action button rendered inside a `ToastCard`.
@available(macOS 14, *)
public struct ToastAction: Identifiable, Sendable, Equatable {
    public let id: String
    public let label: String
    public let isPrimary: Bool

    public init(id: String, label: String, isPrimary: Bool = false) {
        self.id = id
        self.label = label
        self.isPrimary = isPrimary
    }
}

/// A themed floating notification card with tone bar, optional source label, linear progress,
/// action buttons, dismiss affordance, and hover callback for pause-on-hover timers.
@available(macOS 14, *)
public struct ToastCard: InspectableComponent {
    public let tone: Tone
    public let title: String
    public let message: String
    public let sourceLabel: String?
    public let symbol: String?
    public let progress: Double?
    public let actions: [ToastAction]
    public let radius: KeyPath<ThemeTokens.Radius, Double>
    private let onAction: (String) -> Void
    private let onDismiss: () -> Void
    private let onHoverChanged: ((Bool) -> Void)?

    @Environment(\.adeTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(
        tone: Tone,
        title: String,
        message: String,
        sourceLabel: String? = nil,
        symbol: String? = nil,
        progress: Double? = nil,
        actions: [ToastAction] = [],
        radius: KeyPath<ThemeTokens.Radius, Double> = \.sm,
        onAction: @escaping (String) -> Void,
        onDismiss: @escaping () -> Void,
        onHoverChanged: ((Bool) -> Void)? = nil
    ) {
        self.tone = tone
        self.title = title
        self.message = message
        self.sourceLabel = sourceLabel
        self.symbol = symbol
        self.progress = progress
        self.actions = actions
        self.radius = radius
        self.onAction = onAction
        self.onDismiss = onDismiss
        self.onHoverChanged = onHoverChanged
    }

    public var componentDescriptor: ComponentDescriptor {
        ComponentDescriptor(
            id: "toast-card.\(tone.rawValue)",
            name: title,
            atomicLevel: .molecule,
            kind: .surface,
            properties: [
                ComponentProperty(name: "tone", value: tone.rawValue),
                ComponentProperty(name: "actions", value: "\(actions.count)"),
            ]
        )
    }

    /// Resolved SF Symbol name for the card header icon.
    public var resolvedSymbol: String {
        if let symbol, !symbol.isEmpty {
            return symbol
        }
        return Self.defaultSymbol(for: tone)
    }

    /// Progress clamped into `0...1`, or `nil` when indeterminate/absent.
    public var clampedProgress: Double? {
        guard let progress, progress.isFinite else { return nil }
        return min(max(0, progress), 1)
    }

    public static func defaultSymbol(for tone: Tone) -> String {
        switch tone {
        case .neutral: "bell"
        case .accent: "sparkles"
        case .success: "checkmark.circle"
        case .warning: "exclamationmark.triangle"
        case .danger: "xmark.octagon"
        case .info: "info.circle"
        case .signal: "bolt.circle"
        case .proposed: "square.dashed"
        }
    }

    public var componentBody: some View {
        let style = theme.style(for: tone)

        VStack(alignment: .leading, spacing: theme.space.s2) {
            HStack(alignment: .firstTextBaseline, spacing: theme.space.s2) {
                Image(systemName: resolvedSymbol)
                    .font(theme.font(\.small, weight: .semibold))
                    .foregroundStyle(style.foreground.color)
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: theme.space.s0_5) {
                    HStack(spacing: theme.space.s1_5) {
                        Text(title)
                            .font(theme.font(\.ui, weight: .semibold))
                            .foregroundStyle(theme.color(\.text100))
                            .lineLimit(1)
                        if let sourceLabel, !sourceLabel.isEmpty {
                            Text(verbatim: sourceLabel)
                                .font(theme.monospaced(\.label))
                                .foregroundStyle(theme.color(\.text300))
                                .lineLimit(1)
                                .truncationMode(.middle)
                        }
                    }

                    Text(message)
                        .font(theme.font(\.small))
                        .foregroundStyle(theme.color(\.text200))
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                Button(action: onDismiss) {
                    Image(systemName: "xmark")
                        .font(theme.font(\.axis, weight: .semibold))
                        .foregroundStyle(theme.color(\.text300))
                        .frame(width: theme.size.tag, height: theme.size.tag)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .workshopCursor(.pointingHand)
                .accessibilityLabel("Dismiss notification")
            }

            if let fraction = clampedProgress {
                GeometryReader { proxy in
                    ZStack(alignment: .leading) {
                        Rectangle()
                            .fill(theme.color(\.bg300))
                        Rectangle()
                            .fill(style.rule.color)
                            .frame(width: proxy.size.width * fraction)
                            .animation(Motion.animation(\.fast, in: theme, reduceMotion: reduceMotion), value: fraction)
                    }
                }
                .frame(height: theme.space.s0_5)
                .accessibilityLabel("Progress \(Int(fraction * 100)) percent")
            }

            if !actions.isEmpty {
                HStack(spacing: theme.space.s2) {
                    ForEach(actions) { action in
                        Button(action.label) {
                            onAction(action.id)
                        }
                        .buttonStyle(.workshop(action.isPrimary ? .primary : .default, size: .small))
                    }
                }
            }
        }
        .padding(.vertical, theme.space.s2_5)
        .padding(.trailing, theme.space.s3)
        .padding(.leading, theme.space.s3 + theme.space.s0_5)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .leading) {
            Rectangle()
                .fill(style.rule.color)
                .frame(width: theme.space.s0_5)
                .accessibilityHidden(true)
        }
        .surface(\.bg200, border: \.line200, radius: radius)
        .onHover { isOver in
            onHoverChanged?(isOver)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("\(title): \(message)")
    }
}
