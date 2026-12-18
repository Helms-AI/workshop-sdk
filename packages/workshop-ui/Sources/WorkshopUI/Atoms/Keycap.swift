import SwiftUI
import UIBase
import WorkshopTheme

/// Monospaced keyboard shortcut chip (for example `⌘K` or `⇧⌘P`).
@available(macOS 14, *)
public struct Keycap: InspectableComponent {
    public let keys: String
    private let accessibilityLabelText: String
    @Environment(\.adeTheme) private var theme

    public init(_ keys: String, accessibilityLabel: String? = nil) {
        self.keys = keys
        self.accessibilityLabelText = accessibilityLabel ?? "Keyboard shortcut \(keys)"
    }

    public var componentDescriptor: ComponentDescriptor {
        ComponentDescriptor(
            id: "keycap.\(TextInput.slug(keys))",
            name: keys,
            atomicLevel: .atom,
            kind: .control
        )
    }

    public var componentBody: some View {
        Text(verbatim: keys)
            .font(theme.monospaced(\.axis, weight: .medium))
            .foregroundStyle(theme.color(\.text200))
            .lineLimit(1)
            .fixedSize(horizontal: true, vertical: false)
            .padding(.horizontal, theme.space.s1_5)
            .frame(minHeight: theme.size.kind)
            .background(theme.color(\.bg300))
            .surfaceBorder(theme.colors.line200)
            .accessibilityLabel(accessibilityLabelText)
    }
}

#if DEBUG
#Preview("Keycap") {
    ThemeGallery {
        HStack(spacing: 8) {
            Keycap("⌘K")
            Keycap("⇧⌘P")
            Keycap("⎋", accessibilityLabel: "Escape")
        }
    }
}
#endif
