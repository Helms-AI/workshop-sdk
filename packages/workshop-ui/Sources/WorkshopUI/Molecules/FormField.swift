import SwiftUI
import UIBase
import WorkshopTheme

/// A labeled form field with a persistent visible label above the control and a reserved inline
/// validation or hint slot below it.
@available(macOS 14, *)
public struct FormField<Control: View>: InspectableComponent {
    public let label: String
    public let isRequired: Bool
    public let hint: String?
    public let validation: ValidationState
    private let control: Control

    @Environment(\.adeTheme) private var theme

    public init(
        label: String,
        isRequired: Bool = false,
        hint: String? = nil,
        validation: ValidationState = .idle,
        @ViewBuilder control: () -> Control
    ) {
        self.label = label
        self.isRequired = isRequired
        self.hint = hint
        self.validation = validation
        self.control = control()
    }

    public var componentDescriptor: ComponentDescriptor {
        let slug = label.lowercased().replacingOccurrences(of: " ", with: "-")
        return ComponentDescriptor(
            id: "form-field.\(slug)",
            name: label,
            atomicLevel: .molecule,
            kind: .control,
            properties: [
                ComponentProperty(name: "required", value: isRequired ? "true" : "false"),
                ComponentProperty(name: "invalid", value: validation.isInvalid ? "true" : "false"),
            ]
        )
    }

    public var componentBody: some View {
        VStack(alignment: .leading, spacing: theme.space.s1) {
            HStack(spacing: theme.space.s0_5) {
                Text(label)
                    .font(theme.font(\.caption, weight: .medium))
                    .foregroundStyle(theme.color(\.text200))
                if isRequired {
                    Text(verbatim: "*")
                        .font(theme.font(\.caption, weight: .semibold))
                        .foregroundStyle(theme.color(\.rose))
                        .accessibilityLabel("required")
                }
            }

            control

            messageSlot
                .frame(minHeight: theme.fontSize.caption + theme.space.s0_5, alignment: .leading)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(accessibilityTitle)
    }

    @ViewBuilder
    private var messageSlot: some View {
        if let errorMessage = validation.errorMessage {
            HStack(alignment: .firstTextBaseline, spacing: theme.space.s1) {
                Image(systemName: "exclamationmark.circle")
                    .font(theme.font(\.axis, weight: .semibold))
                    .accessibilityHidden(true)
                Text(errorMessage)
                    .font(theme.font(\.caption))
                    .fixedSize(horizontal: false, vertical: true)
            }
            .foregroundStyle(theme.color(\.rose))
            .accessibilityLabel("Error: \(errorMessage)")
        } else if let hint, !hint.isEmpty {
            Text(hint)
                .font(theme.font(\.caption))
                .foregroundStyle(theme.color(\.text300))
                .fixedSize(horizontal: false, vertical: true)
        } else {
            Color.clear
                .frame(height: theme.fontSize.caption)
                .accessibilityHidden(true)
        }
    }

    private var accessibilityTitle: String {
        if isRequired {
            return "\(label), required"
        }
        return label
    }
}
