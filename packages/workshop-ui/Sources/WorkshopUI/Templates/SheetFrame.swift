import SwiftUI
import UIBase
import WorkshopTheme

/// Standard sheet container combining `SheetHeader`, a `bg100` body region,
/// and an optional `bg200` footer bar separated by a `Hairline()`.
@available(macOS 14, *)
public struct SheetFrame<HeaderActions: View, BodyContent: View, Footer: View>: InspectableComponent {
    public let title: String
    public let subtitle: String?
    public let doneTitle: String
    public let showsFooter: Bool
    private let onDone: () -> Void
    private let headerActions: HeaderActions
    private let bodyContent: BodyContent
    private let footer: Footer

    @Environment(\.adeTheme) private var theme

    public init(
        title: String,
        subtitle: String? = nil,
        doneTitle: String = "Done",
        showsFooter: Bool = true,
        onDone: @escaping () -> Void,
        @ViewBuilder headerActions: () -> HeaderActions,
        @ViewBuilder content: () -> BodyContent,
        @ViewBuilder footer: () -> Footer
    ) {
        self.title = title
        self.subtitle = subtitle
        self.doneTitle = doneTitle
        self.showsFooter = showsFooter
        self.onDone = onDone
        self.headerActions = headerActions()
        self.bodyContent = content()
        self.footer = footer()
    }

    public var componentDescriptor: ComponentDescriptor {
        ComponentDescriptor(
            id: "template.sheet-frame",
            name: title,
            atomicLevel: .template,
            kind: .surface,
            properties: [
                ComponentProperty(name: "showsFooter", value: "\(showsFooter)", group: "Layout")
            ]
        )
    }

    public var componentBody: some View {
        VStack(spacing: 0) {
            SheetHeader(title: title, subtitle: subtitle, doneTitle: doneTitle, onDone: onDone) {
                headerActions
            }
            .background(theme.color(\.bg200))

            bodyContent
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .background(theme.color(\.bg100))

            if showsFooter {
                Hairline()
                footer
                    .padding(.horizontal, theme.space.s3)
                    .padding(.vertical, theme.space.s2_5)
                    .frame(maxWidth: .infinity)
                    .background(theme.color(\.bg200))
            }
        }
        .background(theme.color(\.bg100))
    }
}

@available(macOS 14, *)
public extension SheetFrame where HeaderActions == EmptyView {
    /// Creates a sheet frame with a footer and no extra header actions.
    init(
        title: String,
        subtitle: String? = nil,
        doneTitle: String = "Done",
        showsFooter: Bool = true,
        onDone: @escaping () -> Void,
        @ViewBuilder content: () -> BodyContent,
        @ViewBuilder footer: () -> Footer
    ) {
        self.init(
            title: title,
            subtitle: subtitle,
            doneTitle: doneTitle,
            showsFooter: showsFooter,
            onDone: onDone,
            headerActions: { EmptyView() },
            content: content,
            footer: footer
        )
    }
}

@available(macOS 14, *)
public extension SheetFrame where Footer == EmptyView {
    /// Creates a sheet frame without a bottom footer bar.
    init(
        title: String,
        subtitle: String? = nil,
        doneTitle: String = "Done",
        onDone: @escaping () -> Void,
        @ViewBuilder headerActions: () -> HeaderActions,
        @ViewBuilder content: () -> BodyContent
    ) {
        self.init(
            title: title,
            subtitle: subtitle,
            doneTitle: doneTitle,
            showsFooter: false,
            onDone: onDone,
            headerActions: headerActions,
            content: content,
            footer: { EmptyView() }
        )
    }
}

@available(macOS 14, *)
public extension SheetFrame where HeaderActions == EmptyView, Footer == EmptyView {
    /// Creates a minimal sheet frame with only a header and body content.
    init(
        title: String,
        subtitle: String? = nil,
        doneTitle: String = "Done",
        onDone: @escaping () -> Void,
        @ViewBuilder content: () -> BodyContent
    ) {
        self.init(
            title: title,
            subtitle: subtitle,
            doneTitle: doneTitle,
            showsFooter: false,
            onDone: onDone,
            headerActions: { EmptyView() },
            content: content,
            footer: { EmptyView() }
        )
    }
}

/// Multi-step wizard sheet frame that enforces Workshop's Anti-AI-Slop wizard invariants by construction:
/// hides `Previous` on Step 0 (`Step 1 of N`) and renders `disabledReason` inline beside the primary CTA
/// whenever `!isPrimaryEnabled`.
@available(macOS 14, *)
public struct WizardFrame<StepContent: View>: InspectableComponent {
    public let title: String
    public let subtitle: String?
    public let steps: [String]
    public let currentStep: Int
    public let primaryTitle: String
    public let backTitle: String
    public let cancelTitle: String
    public let isPrimaryEnabled: Bool
    public let disabledReason: String?
    private let onBack: () -> Void
    private let onPrimary: () -> Void
    private let onCancel: () -> Void
    private let content: StepContent

    @Environment(\.adeTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(
        title: String,
        subtitle: String? = nil,
        steps: [String],
        currentStep: Int,
        primaryTitle: String,
        backTitle: String = "Previous",
        cancelTitle: String = "Cancel",
        isPrimaryEnabled: Bool = true,
        disabledReason: String? = nil,
        onBack: @escaping () -> Void,
        onPrimary: @escaping () -> Void,
        onCancel: @escaping () -> Void,
        @ViewBuilder content: () -> StepContent
    ) {
        self.title = title
        self.subtitle = subtitle
        self.steps = steps
        self.currentStep = currentStep
        self.primaryTitle = primaryTitle
        self.backTitle = backTitle
        self.cancelTitle = cancelTitle
        self.isPrimaryEnabled = isPrimaryEnabled
        self.disabledReason = disabledReason
        self.onBack = onBack
        self.onPrimary = onPrimary
        self.onCancel = onCancel
        self.content = content()
    }

    /// Zero-based active step index clamped to the available `steps` bounds.
    nonisolated public var clampedStep: Int {
        guard !steps.isEmpty else { return 0 }
        return min(max(currentStep, 0), steps.count - 1)
    }

    /// Total step count (at least 1).
    nonisolated public var totalSteps: Int {
        max(steps.count, 1)
    }

    /// `false` on Step 0 (`Step 1 of N`) so the wizard never shows a dead Previous button.
    nonisolated public var showsPreviousButton: Bool {
        clampedStep > 0
    }

    /// Human-readable step counter such as `"Step 1 of 3"`.
    nonisolated public var stepProgressLabel: String {
        "Step \(clampedStep + 1) of \(totalSteps)"
    }

    /// Inline explanation shown beside the disabled primary CTA when `!isPrimaryEnabled`.
    nonisolated public var visibleDisabledReason: String? {
        guard !isPrimaryEnabled, let disabledReason else { return nil }
        let trimmed = disabledReason.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    public var componentDescriptor: ComponentDescriptor {
        ComponentDescriptor(
            id: "template.wizard-frame",
            name: title,
            atomicLevel: .template,
            kind: .surface,
            properties: [
                ComponentProperty(name: "step", value: "\(clampedStep + 1)/\(totalSteps)", group: "State"),
                ComponentProperty(name: "showsPrevious", value: "\(showsPreviousButton)", group: "State"),
                ComponentProperty(name: "primaryEnabled", value: "\(isPrimaryEnabled)", group: "State"),
            ]
        )
    }

    public var componentBody: some View {
        SheetFrame(
            title: title,
            subtitle: subtitle,
            doneTitle: cancelTitle,
            showsFooter: true,
            onDone: onCancel,
            headerActions: {
                Text(verbatim: stepProgressLabel)
                    .font(theme.monospaced(\.label, weight: .medium))
                    .foregroundStyle(theme.color(\.text300))
                    .lineLimit(1)
            },
            content: {
                VStack(alignment: .leading, spacing: 0) {
                    if !steps.isEmpty {
                        stepStrip
                        Hairline()
                    }
                    content
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                }
            },
            footer: {
                HStack(spacing: theme.space.s3) {
                    if showsPreviousButton {
                        Button(backTitle, action: onBack)
                            .buttonStyle(.workshop(.default, size: .regular))
                    }

                    Spacer(minLength: theme.space.s2)

                    if let reason = visibleDisabledReason {
                        Text(verbatim: reason)
                            .font(theme.font(\.caption))
                            .foregroundStyle(theme.color(\.text300))
                            .lineLimit(1)
                            .truncationMode(.tail)
                            .accessibilityLabel(Text(reason))
                    }

                    Button(primaryTitle, action: onPrimary)
                        .buttonStyle(.workshop(.primary, size: .regular))
                        .disabled(!isPrimaryEnabled)
                }
                .animation(theme.animation(\.fast, reduceMotion: reduceMotion), value: clampedStep)
            }
        )
    }

    private var stepStrip: some View {
        HStack(spacing: theme.space.s3) {
            ForEach(Array(steps.enumerated()), id: \.offset) { index, label in
                let isCurrent = index == clampedStep
                let isCompleted = index < clampedStep
                HStack(spacing: theme.space.s1_5) {
                    stepMarker(index: index, isCurrent: isCurrent, isCompleted: isCompleted)
                    Text(verbatim: label)
                        .font(theme.font(\.caption, weight: isCurrent ? .semibold : .regular))
                        .foregroundStyle(theme.color(isCurrent ? \.text100 : \.text300))
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, theme.space.s3)
        .padding(.vertical, theme.space.s2)
        .background(theme.color(\.bg100))
    }

    @ViewBuilder
    private func stepMarker(index: Int, isCurrent: Bool, isCompleted: Bool) -> some View {
        if isCompleted {
            Image(systemName: "checkmark")
                .font(theme.font(\.axis, weight: .semibold))
                .foregroundStyle(theme.color(\.success))
                .accessibilityHidden(true)
        } else {
            Text(verbatim: "\(index + 1)")
                .font(theme.monospaced(\.axis, weight: isCurrent ? .bold : .medium))
                .foregroundStyle(theme.color(isCurrent ? \.signal : \.text300))
                .accessibilityHidden(true)
        }
    }
}

/// Consistent themed popover container on `bg200` with a `line300` surface border,
/// `space.s3` padding, and `Escape` dismissal handling.
@available(macOS 14, *)
public struct PopoverFrame<Content: View>: InspectableComponent {
    public let title: String?
    private let onDismiss: (() -> Void)?
    private let content: Content

    @Environment(\.adeTheme) private var theme

    public init(
        title: String? = nil,
        onDismiss: (() -> Void)? = nil,
        @ViewBuilder content: () -> Content
    ) {
        self.title = title
        self.onDismiss = onDismiss
        self.content = content()
    }

    public var componentDescriptor: ComponentDescriptor {
        ComponentDescriptor(
            id: "template.popover-frame",
            name: title ?? "Popover Frame",
            atomicLevel: .template,
            kind: .surface
        )
    }

    public var componentBody: some View {
        VStack(alignment: .leading, spacing: theme.space.s2) {
            if let title {
                Text(verbatim: title)
                    .font(theme.font(\.small, weight: .semibold))
                    .foregroundStyle(theme.color(\.text100))
                    .accessibilityAddTraits(.isHeader)
            }
            content
        }
        .padding(theme.space.s3)
        .background(theme.color(\.bg200))
        .surfaceBorder(theme.colors.line300)
        .onKeyPress(.escape) {
            guard let onDismiss else { return .ignored }
            onDismiss()
            return .handled
        }
        .onExitCommand {
            onDismiss?()
        }
    }
}
