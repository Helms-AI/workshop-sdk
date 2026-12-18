import SwiftUI
import UIBase
import WorkshopTheme

/// Compact, token-driven circular progress gauge Atom for usage windows (`5h`, `7d`) and context meters.
/// Uses explicit semantic tint colors or ``Tone`` tokens so each gauge remains distinct across all Workshop themes.
@available(macOS 14, *)
public struct CircularGauge: InspectableComponent {
    @Environment(\.workshopTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public let fraction: Double
    public let tint: Color?
    public let tone: Tone?
    public let trackColor: Color?
    public let diameter: CGFloat
    public let lineWidth: CGFloat
    public let prefixLabel: String?
    public let valueText: String?
    public let accessibilityTitle: String

    public init(
        fraction: Double,
        tint: Color,
        trackColor: Color? = nil,
        diameter: CGFloat = 15,
        lineWidth: CGFloat = 2.2,
        prefixLabel: String? = nil,
        valueText: String? = nil,
        accessibilityTitle: String = "Usage"
    ) {
        self.fraction = min(1.0, max(0.0, fraction))
        self.tint = tint
        self.tone = nil
        self.trackColor = trackColor
        self.diameter = diameter
        self.lineWidth = lineWidth
        self.prefixLabel = prefixLabel
        self.valueText = valueText
        self.accessibilityTitle = accessibilityTitle
    }

    public init(
        fraction: Double,
        tone: Tone,
        trackColor: Color? = nil,
        diameter: CGFloat = 15,
        lineWidth: CGFloat = 2.2,
        prefixLabel: String? = nil,
        valueText: String? = nil,
        accessibilityTitle: String = "Usage"
    ) {
        self.fraction = min(1.0, max(0.0, fraction))
        self.tint = nil
        self.tone = tone
        self.trackColor = trackColor
        self.diameter = diameter
        self.lineWidth = lineWidth
        self.prefixLabel = prefixLabel
        self.valueText = valueText
        self.accessibilityTitle = accessibilityTitle
    }

    private var renderedArc: Double {
        if fraction <= 0 { return 0.0 }
        return max(0.04, fraction)
    }

    private var resolvedTint: Color {
        if let tone {
            return theme.style(for: tone).foreground.color
        }
        return tint ?? theme.color(\.accent)
    }

    public var componentDescriptor: ComponentDescriptor {
        var props: [ComponentProperty] = [
            ComponentProperty(name: "percent", value: "\(Int((fraction * 100).rounded()))%", group: "content")
        ]
        if let tone {
            props.append(ComponentProperty(name: "tone", value: tone.rawValue, group: "style"))
        }
        if let prefixLabel, !prefixLabel.isEmpty {
            props.append(ComponentProperty(name: "prefix", value: prefixLabel, group: "content"))
        }
        return ComponentDescriptor(
            id: "atom.circular-gauge.\(TextInput.slug(accessibilityTitle))",
            name: "CircularGauge",
            atomicLevel: .atom,
            kind: .control,
            properties: props
        )
    }

    public var componentBody: some View {
        HStack(spacing: theme.space.s1) {
            if let prefixLabel, !prefixLabel.isEmpty {
                Text(prefixLabel)
                    .font(theme.monospaced(\.axis, weight: .semibold))
                    .foregroundStyle(theme.color(\.text300))
            }

            ZStack {
                Circle()
                    .stroke(trackColor ?? theme.color(\.line200), lineWidth: lineWidth)
                Circle()
                    .trim(from: 0, to: renderedArc)
                    .stroke(
                        resolvedTint,
                        style: StrokeStyle(lineWidth: lineWidth, lineCap: .round)
                    )
                    .rotationEffect(.degrees(-90))
            }
            .frame(width: diameter, height: diameter)
            .animation(Motion.animation(\.base, in: theme, reduceMotion: reduceMotion), value: renderedArc)

            if let valueText, !valueText.isEmpty {
                Text(valueText)
                    .font(theme.monospaced(\.axis))
                    .foregroundStyle(theme.color(\.text200))
                    .monospacedDigit()
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityTitle)
        .accessibilityValue(valueText ?? "\(Int((fraction * 100).rounded()))%")
    }
}

#if DEBUG
#Preview("CircularGauge") {
    ThemeGallery {
        HStack(spacing: 12) {
            CircularGauge(fraction: 0.01, tone: .signal, prefixLabel: "5h", valueText: "1%", accessibilityTitle: "5h usage")
            CircularGauge(fraction: 1.0, tone: .accent, prefixLabel: "7d", valueText: "100%", accessibilityTitle: "7d usage")
            CircularGauge(fraction: 0.34, tone: .info, valueText: "34%", accessibilityTitle: "Context usage")
        }
    }
}
#endif
