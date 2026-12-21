import SwiftUI
import UIBase
import WorkshopTheme

/// Token-driven numeric stepper and progress track atom (`[-] [ 8s ] [+]`).
/// Replaces raw system `Stepper` and `Slider` controls so numeric fields stay themed across all Helms palettes.
@available(macOS 14, *)
public struct StepperField: InspectableComponent {
    private let accessibilityName: String
    private let range: ClosedRange<Double>
    private let step: Double
    private let unit: String
    private let signed: Bool
    @Binding private var value: Double
    @Environment(\.workshopTheme) private var theme
    @Environment(\.isEnabled) private var isEnabled

    public init(
        _ accessibilityName: String,
        value: Binding<Double>,
        in range: ClosedRange<Double>,
        step: Double = 1,
        unit: String = "",
        signed: Bool = false
    ) {
        self.accessibilityName = accessibilityName
        self._value = value
        self.range = range
        self.step = step > 0 ? step : 1
        self.unit = unit
        self.signed = signed
    }

    public var componentDescriptor: ComponentDescriptor {
        ComponentDescriptor(
            id: "atom.stepper-field.\(TextInput.slug(accessibilityName))",
            name: accessibilityName,
            atomicLevel: .atom,
            kind: .control,
            properties: [
                ComponentProperty(name: "value", value: formattedValue, group: "state")
            ]
        )
    }

    ///Formatted display string for the current value.
    public var formattedValue: String {
        Self.defaultFormat(value: value, step: step, unit: unit, signed: signed)
    }

    /// Advances or decrements the bound value by `steps * step`, clamped and snapped to `range`.
    public func stepBy(_ steps: Int) {
        value = Self.snapped(value + Double(steps) * step, in: range, step: step)
    }

    /// Clamps and snaps `raw` to `range` at `step` increments.
    nonisolated public static func snapped(
        _ raw: Double,
        in range: ClosedRange<Double>,
        step: Double
    ) -> Double {
        let clamped = min(range.upperBound, max(range.lowerBound, raw))
        guard step > 0 else { return clamped }
        let offset = ((clamped - range.lowerBound) / step).rounded() * step
        let snappedValue = range.lowerBound + offset
        return min(range.upperBound, max(range.lowerBound, (snappedValue * 10_000).rounded() / 10_000))
    }

    /// Normalized `[0, 1]` progress of `raw` inside `range`.
    nonisolated public static func normalizedProgress(
        _ raw: Double,
        in range: ClosedRange<Double>
    ) -> Double {
        let span = range.upperBound - range.lowerBound
        guard span > 0 else { return 0 }
        return min(1, max(0, (raw - range.lowerBound) / span))
    }

    /// Formats `value` cleanly according to `step` precision without Foundation locale dependencies.
    nonisolated public static func defaultFormat(
        value: Double,
        step: Double,
        unit: String = "",
        signed: Bool = false
    ) -> String {
        let decimals: Int = if abs(step.rounded() - step) < 0.0001 {
            0
        } else if abs((step * 10).rounded() - (step * 10)) < 0.0001 {
            1
        } else {
            2
        }
        let factor: Double = decimals == 0 ? 1 : (decimals == 1 ? 10 : 100)
        let scaled = Int((value * factor).rounded())
        let isNegative = scaled < 0
        let magnitude = abs(scaled)
        let signPrefix: String = if isNegative {
            "-"
        } else if signed && magnitude > 0 {
            "+"
        } else {
            ""
        }
        let digits: String
        if decimals == 0 {
            digits = "\(magnitude)"
        } else if decimals == 1 {
            digits = "\(magnitude / 10).\(magnitude % 10)"
        } else {
            let frac = magnitude % 100
            let padded = frac < 10 ? "0\(frac)" : "\(frac)"
            digits = "\(magnitude / 100).\(padded)"
        }
        return "\(signPrefix)\(digits)\(unit)"
    }

    public var componentBody: some View {
        let progress = Self.normalizedProgress(value, in: range)
        let canDecrement = isEnabled && value > range.lowerBound + 0.00001
        let canIncrement = isEnabled && value < range.upperBound - 0.00001

        HStack(spacing: 0) {
            Button {
                stepBy(-1)
            } label: {
                Image(systemName: "minus")
                    .font(theme.font(\.axis, weight: .semibold))
                    .foregroundStyle(theme.color(canDecrement ? \.text100 : \.text300))
                    .frame(width: theme.size.controlSm, height: theme.size.controlSm)
                    .background(theme.color(\.bg200))
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(!canDecrement)
            .workshopCursor(.pointingHand)
            .accessibilityLabel("Decrease \(accessibilityName)")

            Hairline(.vertical)

            Text(verbatim: formattedValue)
                .font(theme.monospaced(\.caption, weight: .medium))
                .foregroundStyle(theme.color(\.text100))
                .lineLimit(1)
                .padding(.horizontal, theme.space.s2_5)
                .frame(minWidth: theme.size.bar, minHeight: theme.size.controlSm)
                .background(alignment: .leading) {
                    GeometryReader { proxy in
                        Rectangle()
                            .fill(theme.color(\.accentSoft))
                            .frame(width: proxy.size.width * progress)
                    }
                }
                .overlay(alignment: .bottomLeading) {
                    GeometryReader { proxy in
                        Rectangle()
                            .fill(theme.color(\.accent))
                            .frame(width: proxy.size.width * progress, height: theme.space.s0_5)
                            .frame(maxHeight: .infinity, alignment: .bottomLeading)
                    }
                }

            Hairline(.vertical)

            Button {
                stepBy(1)
            } label: {
                Image(systemName: "plus")
                    .font(theme.font(\.axis, weight: .semibold))
                    .foregroundStyle(theme.color(canIncrement ? \.text100 : \.text300))
                    .frame(width: theme.size.controlSm, height: theme.size.controlSm)
                    .background(theme.color(\.bg200))
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(!canIncrement)
            .workshopCursor(.pointingHand)
            .accessibilityLabel("Increase \(accessibilityName)")
        }
        .fixedSize(horizontal: true, vertical: false)
        .frame(height: theme.size.controlSm)
        .background(theme.color(\.bg100))
        .surfaceBorder(theme.colors.line300)
        .opacity(isEnabled ? 1 : Metrics.disabledOpacity)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(accessibilityName)
        .accessibilityValue(formattedValue)
        .accessibilityAdjustableAction { direction in
            stepBy(direction == .increment ? 1 : -1)
        }
    }
}
