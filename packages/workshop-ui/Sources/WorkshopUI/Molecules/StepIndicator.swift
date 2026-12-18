import SwiftUI
import UIBase
import WorkshopTheme

/// Numbered workflow steps joined by hairlines, with an automatic compact fallback (`Step X of N · <Title>`)
/// when horizontal space is narrow. Completed steps render a clean checkmark with muted text (never strikethrough).
@available(macOS 14, *)
public struct StepIndicator: InspectableComponent {
    public let titles: [String]
    public let current: Int

    @Environment(\.adeTheme) private var theme

    public init(titles: [String], current: Int) {
        self.titles = titles
        self.current = current
    }

    /// The current 0-based step index clamped safely into `titles.indices` (or `0` when empty).
    public var clampedCurrent: Int {
        guard !titles.isEmpty else { return 0 }
        return min(max(0, current), titles.count - 1)
    }

    /// Compact single-line summary used in narrow containers and accessibility descriptions.
    public var compactSummary: String {
        guard !titles.isEmpty else { return "Step 0 of 0" }
        let stepNumber = clampedCurrent + 1
        return "Step \(stepNumber) of \(titles.count) · \(titles[clampedCurrent])"
    }

    public var componentDescriptor: ComponentDescriptor {
        ComponentDescriptor(
            id: "step-indicator",
            name: "Step Indicator",
            atomicLevel: .molecule,
            kind: .control,
            properties: [
                ComponentProperty(name: "step", value: "\(clampedCurrent + 1)"),
                ComponentProperty(name: "total", value: "\(titles.count)"),
            ]
        )
    }

    public var componentBody: some View {
        ViewThatFits(in: .horizontal) {
            expandedTrack
            compactTrack
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(compactSummary)
    }

    private var expandedTrack: some View {
        HStack(spacing: theme.space.s2) {
            ForEach(Array(titles.enumerated()), id: \.offset) { index, title in
                if index > 0 {
                    Rectangle()
                        .fill(theme.color(index <= clampedCurrent ? \.accent : \.line200))
                        .frame(width: theme.space.s6, height: Metrics.hairline)
                        .accessibilityHidden(true)
                }
                HStack(spacing: theme.space.s1_5) {
                    stepBadge(index: index)
                    Text(verbatim: title)
                        .font(theme.font(\.caption, weight: index == clampedCurrent ? .semibold : .regular))
                        .foregroundStyle(index == clampedCurrent ? theme.color(\.text100) : theme.color(\.text300))
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                }
            }
        }
    }

    private var compactTrack: some View {
        HStack(spacing: theme.space.s1_5) {
            if !titles.isEmpty {
                stepBadge(index: clampedCurrent)
            }
            Text(verbatim: compactSummary)
                .font(theme.font(\.caption, weight: .semibold))
                .foregroundStyle(theme.color(\.text100))
                .lineLimit(1)
                .truncationMode(.tail)
        }
    }

    private func stepBadge(index: Int) -> some View {
        let isReached = index <= clampedCurrent
        let isCompleted = index < clampedCurrent
        return ZStack {
            Rectangle()
                .fill(isReached ? theme.color(\.accentSoft) : theme.color(\.bg200))
            Rectangle()
                .strokeBorder(
                    theme.color(isReached ? \.accent : \.line300),
                    lineWidth: Metrics.hairline
                )
            if isCompleted {
                Image(systemName: "checkmark")
                    .font(theme.font(\.label, weight: .bold))
            } else {
                Text(verbatim: String(index + 1))
                    .font(theme.monospaced(\.label, weight: .semibold))
            }
        }
        .foregroundStyle(isReached ? theme.color(\.accentText) : theme.color(\.text300))
        .frame(width: theme.size.tag, height: theme.size.tag)
    }
}
