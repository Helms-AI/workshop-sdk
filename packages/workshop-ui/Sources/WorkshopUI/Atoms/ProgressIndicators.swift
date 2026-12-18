import SwiftUI
import UIBase
import WorkshopTheme

/// Determinate (`0...1`) or indeterminate (`nil`) square progress bar that respects Reduce Motion.
@available(macOS 14, *)
public struct ProgressBar: InspectableComponent {
    public let value: Double?
    public let tone: Tone
    private let accessibilityLabelText: String

    @Environment(\.adeTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isSweeping = false

    public init(
        value: Double? = nil,
        tone: Tone = .accent,
        accessibilityLabel: String
    ) {
        self.value = value.map { min(1, max(0, $0)) }
        self.tone = tone
        self.accessibilityLabelText = accessibilityLabel
    }

    public var componentDescriptor: ComponentDescriptor {
        ComponentDescriptor(
            id: "progress-bar.\(TextInput.slug(accessibilityLabelText))",
            name: accessibilityLabelText,
            atomicLevel: .atom,
            kind: .control
        )
    }

    public var componentBody: some View {
        let style = theme.style(for: tone)
        GeometryReader { proxy in
            let width = max(0, proxy.size.width)
            ZStack(alignment: .leading) {
                Rectangle()
                    .fill(theme.color(\.bg300))
                if let value {
                    Rectangle()
                        .fill(style.rule.color)
                        .frame(width: width * value)
                        .animation(Motion.animation(\.base, in: theme, reduceMotion: reduceMotion), value: value)
                } else {
                    let segmentWidth = width * 0.35
                    let travel = max(0, width - segmentWidth)
                    Rectangle()
                        .fill(style.rule.color)
                        .frame(width: segmentWidth)
                        .offset(x: reduceMotion ? travel / 2 : (isSweeping ? travel : 0))
                        .onAppear {
                            guard !reduceMotion else { return }
                            withAnimation(.easeInOut(duration: theme.duration.pulse).repeatForever(autoreverses: true)) {
                                isSweeping = true
                            }
                        }
                }
            }
            .clipped()
        }
        .frame(height: theme.space.s1_5)
        .surfaceBorder(theme.colors.line200)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityLabelText)
        .accessibilityValue(accessibilityValueText)
        .accessibilityAddTraits(.updatesFrequently)
    }

    private var accessibilityValueText: String {
        if let value {
            return "\(Int((value * 100).rounded()))%"
        }
        return "In progress"
    }
}

/// Token-tinted rotating arc activity indicator that degrades cleanly under Reduce Motion.
@available(macOS 14, *)
public struct ActivitySpinner: InspectableComponent {
    public let tone: Tone
    private let diameter: Double?
    private let accessibilityLabelText: String

    @Environment(\.adeTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isSpinning = false

    public init(
        tone: Tone = .accent,
        diameter: Double? = nil,
        accessibilityLabel: String = "Loading"
    ) {
        self.tone = tone
        self.diameter = diameter
        self.accessibilityLabelText = accessibilityLabel
    }

    public var componentDescriptor: ComponentDescriptor {
        ComponentDescriptor(
            id: "activity-spinner.\(TextInput.slug(accessibilityLabelText))",
            name: accessibilityLabelText,
            atomicLevel: .atom,
            kind: .control
        )
    }

    public var componentBody: some View {
        let size = diameter ?? theme.size.icon
        let style = theme.style(for: tone)
        ZStack {
            Circle()
                .stroke(theme.color(\.line200), lineWidth: Metrics.focusRingWidth)
            Circle()
                .trim(from: 0, to: 0.28)
                .stroke(
                    style.foreground.color,
                    style: StrokeStyle(lineWidth: Metrics.focusRingWidth, lineCap: .square)
                )
                .rotationEffect(.degrees(reduceMotion ? -90 : (isSpinning ? 270 : -90)))
                .onAppear {
                    guard !reduceMotion else { return }
                    withAnimation(.linear(duration: theme.duration.blink).repeatForever(autoreverses: false)) {
                        isSpinning = true
                    }
                }
        }
        .frame(width: size, height: size)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityLabelText)
        .accessibilityAddTraits(.updatesFrequently)
    }
}

/// Pulsing `bg300` skeleton placeholder rectangle that respects Reduce Motion.
@available(macOS 14, *)
public struct SkeletonBlock: InspectableComponent {
    private let width: CGFloat?
    private let height: CGFloat?
    private let accessibilityLabelText: String

    @Environment(\.adeTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(
        width: CGFloat? = nil,
        height: CGFloat? = nil,
        accessibilityLabel: String = "Loading"
    ) {
        self.width = width
        self.height = height
        self.accessibilityLabelText = accessibilityLabel
    }

    public var componentDescriptor: ComponentDescriptor {
        ComponentDescriptor(
            id: "skeleton-block.\(TextInput.slug(accessibilityLabelText))",
            name: accessibilityLabelText,
            atomicLevel: .atom,
            kind: .control
        )
    }

    public var componentBody: some View {
        Rectangle()
            .fill(theme.color(\.bg300))
            .frame(width: width, height: height ?? theme.space.s2)
            .phaseAnimator(reduceMotion ? [1.0] : [1.0, 0.55]) { view, opacity in
                view.opacity(opacity)
            } animation: { _ in
                .easeInOut(duration: theme.duration.pulse / 2)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(accessibilityLabelText)
            .accessibilityAddTraits(.updatesFrequently)
    }
}

/// Pulsing placeholder rows shown while data has not yet arrived. Respects Reduce Motion.
@available(macOS 14, *)
public struct SkeletonRows: InspectableComponent {
    public let label: String
    public let count: Int

    @Environment(\.adeTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(label: String, count: Int = 5) {
        self.label = label
        self.count = max(0, count)
    }

    public var componentDescriptor: ComponentDescriptor {
        ComponentDescriptor(
            id: "skeleton-rows.\(TextInput.slug(label))",
            name: label,
            atomicLevel: .atom,
            kind: .control
        )
    }

    public var componentBody: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(0..<count, id: \.self) { index in
                HStack(spacing: theme.space.s2) {
                    Rectangle()
                        .fill(theme.color(\.bg300))
                        .frame(width: theme.size.avatar, height: theme.size.avatar)
                    VStack(alignment: .leading, spacing: theme.space.s1) {
                        Rectangle()
                            .fill(theme.color(\.bg300))
                            .frame(height: theme.space.s2)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.trailing, theme.space.s10 + theme.space.s4 * Double(index % 3))
                        Rectangle()
                            .fill(theme.color(\.bg200))
                            .frame(width: theme.space.s10 + theme.space.s8, height: theme.space.s2)
                    }
                }
                .padding(.horizontal, theme.space.s2_5)
                .frame(minHeight: theme.size.row + theme.space.s3)
            }
        }
        .phaseAnimator(reduceMotion ? [1.0] : [1.0, 0.6]) { view, opacity in
            view.opacity(opacity)
        } animation: { _ in
            .easeInOut(duration: theme.duration.pulse / 2)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
        .accessibilityAddTraits(.updatesFrequently)
    }
}

#if DEBUG
#Preview("Progress Indicators") {
    ThemeGallery {
        VStack(alignment: .leading, spacing: 12) {
            ProgressBar(value: 0.65, tone: .accent, accessibilityLabel: "Build progress")
            ProgressBar(value: nil, tone: .signal, accessibilityLabel: "Syncing")
            HStack(spacing: 12) {
                ActivitySpinner(tone: .accent)
                SkeletonBlock(width: 120)
            }
            SkeletonRows(label: "Loading workspaces", count: 3)
        }
    }
}
#endif
