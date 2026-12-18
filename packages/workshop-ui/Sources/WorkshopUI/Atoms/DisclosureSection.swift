import SwiftUI
import UIBase
import WorkshopTheme

/// Expandable disclosure section with a rotating `chevron.right` header button, optional trailing slot, and content body.
@available(macOS 14, *)
public struct DisclosureSection<Trailing: View, Content: View>: InspectableComponent {
    private let title: String
    @Binding private var isExpanded: Bool
    private let trailing: Trailing
    private let content: Content

    @Environment(\.adeTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isHovered = false
    @FocusState private var isFocused: Bool

    public init(
        _ title: String,
        isExpanded: Binding<Bool>,
        @ViewBuilder trailing: () -> Trailing,
        @ViewBuilder content: () -> Content
    ) {
        self.title = title
        self._isExpanded = isExpanded
        self.trailing = trailing()
        self.content = content()
    }

    public var componentDescriptor: ComponentDescriptor {
        ComponentDescriptor(
            id: "disclosure-section.\(TextInput.slug(title))",
            name: title,
            atomicLevel: .atom,
            kind: .control
        )
    }

    public var componentBody: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: theme.space.s2) {
                Button {
                    withAnimation(Motion.animation(\.fast, in: theme, reduceMotion: reduceMotion)) {
                        isExpanded.toggle()
                    }
                } label: {
                    HStack(spacing: theme.space.s1_5) {
                        Image(systemName: "chevron.right")
                            .font(theme.font(\.axis, weight: .semibold))
                            .foregroundStyle(theme.color(\.text300))
                            .rotationEffect(.degrees(isExpanded ? 90 : 0))
                            .animation(
                                Motion.animation(\.fast, in: theme, reduceMotion: reduceMotion),
                                value: isExpanded
                            )
                            .accessibilityHidden(true)

                        Text(verbatim: title)
                            .font(theme.font(\.small, weight: .semibold))
                            .foregroundStyle(theme.color(\.text100))
                            .lineLimit(1)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .focused($isFocused)
                .workshopCursor(.pointingHand)
                .accessibilityAddTraits(.isHeader)
                .accessibilityLabel(title)
                .accessibilityValue(isExpanded ? "Expanded" : "Collapsed")

                trailing
            }
            .padding(.horizontal, theme.space.s2)
            .frame(minHeight: theme.size.controlSm)
            .background(isHovered ? theme.color(\.bg300) : .clear)
            .focusRing(isFocused: isFocused)
            .animation(Motion.animation(\.fast, in: theme, reduceMotion: reduceMotion), value: isHovered)
            .onHover { isHovered = $0 }

            if isExpanded {
                content
                    .padding(.top, theme.space.s1)
            }
        }
    }
}

@available(macOS 14, *)
extension DisclosureSection where Trailing == EmptyView {
    public init(
        _ title: String,
        isExpanded: Binding<Bool>,
        @ViewBuilder content: () -> Content
    ) {
        self.init(title, isExpanded: isExpanded, trailing: { EmptyView() }, content: content)
    }
}

#if DEBUG
#Preview("DisclosureSection") {
    ThemeGallery {
        VStack(alignment: .leading, spacing: 8) {
            DisclosureSection("Advanced Settings", isExpanded: .constant(true)) {
                Tag("2 items", tone: .neutral)
            } content: {
                Text("Section body content")
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
            }
            DisclosureSection("Collapsed Section", isExpanded: .constant(false)) {
                Text("Hidden")
            }
        }
    }
}
#endif
