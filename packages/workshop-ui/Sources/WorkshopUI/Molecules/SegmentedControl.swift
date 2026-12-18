import SwiftUI
import UIBase
import WorkshopTheme

/// A row of joined square buttons where exactly one is pressed.
@available(macOS 14, *)
public struct SegmentedControl<Value: Hashable & Sendable>: InspectableComponent {
    private let label: String
    private let options: SegmentOptions<Value>
    @Binding private var selection: Value
    @Environment(\.workshopTheme) private var theme

    /// - Parameters:
    ///   - label: The group's accessible name, such as "Show plugins".
    ///   - options: The validated choices.
    ///   - selection: The pressed choice. The caller owns it.
    public init(_ label: String, options: SegmentOptions<Value>, selection: Binding<Value>) {
        self.label = label
        self.options = options
        _selection = selection
    }

    public var componentDescriptor: ComponentDescriptor {
        ComponentDescriptor(
            id: "molecule.segmented-control.\(TextInput.slug(label))",
            name: "SegmentedControl (\(label))",
            atomicLevel: .molecule,
            kind: .control,
            properties: [
                ComponentProperty(name: "options", value: "\(options.options.count)", group: "content")
            ]
        )
    }

    public var componentBody: some View {
        HStack(spacing: 0) {
            ForEach(Array(options.options.enumerated()), id: \.element.id) { index, option in
                if index > 0 { Hairline(.vertical) }
                SegmentButton(option: option, isPressed: option.value == selection) { selection = option.value }
            }
        }
        .fixedSize()
        .surfaceBorder(theme.colors.line300)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(label)
    }
}

@available(macOS 14, *)
struct SegmentButton<Value: Hashable & Sendable>: View {
    let option: SegmentOption<Value>
    let isPressed: Bool
    let select: () -> Void
    @Environment(\.workshopTheme) private var theme
    @State private var isHovered = false

    var body: some View {
        Button(action: select) {
            HStack(spacing: theme.space.s1) {
                Text(option.label)
                if let count = option.count {
                    Text("\(count)").fontWeight(.semibold).foregroundStyle(theme.color(\.signal))
                }
            }
            .font(theme.font(\.caption, weight: .medium))
            .foregroundStyle(isPressed ? theme.color(\.accentText) : theme.color(\.text200))
            .padding(.horizontal, theme.space.s3)
            .frame(height: theme.size.controlSm)
            .background(isPressed ? theme.color(\.accentSoft) : (isHovered ? theme.color(\.bg300) : .clear))
            .overlay(alignment: .bottom) {
                Rectangle().fill(isPressed ? theme.color(\.accent) : .clear).frame(height: theme.space.s0_5)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .workshopCursor(.pointingHand)
        .accessibilityAddTraits(isPressed ? [.isSelected] : [])
    }
}
