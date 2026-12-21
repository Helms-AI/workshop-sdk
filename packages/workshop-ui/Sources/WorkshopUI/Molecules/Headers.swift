import SwiftUI
import UIBase
import WorkshopTheme

/// A section title with an optional count and one trailing action slot.
@available(macOS 14, *)
public struct SectionHeader<Trailing: View>: InspectableComponent {
    private let title: String
    private let count: Int?
    private let trailing: Trailing
    @Environment(\.workshopTheme) private var theme

    /// - Parameters:
    ///   - title: The section's name.
    ///   - count: How many items the section holds, shown as a tag.
    ///   - trailing: One action, usually a small default button.
    public init(_ title: String, count: Int? = nil, @ViewBuilder trailing: () -> Trailing) {
        self.title = title
        self.count = count
        self.trailing = trailing()
    }

    public var componentDescriptor: ComponentDescriptor {
        var props: [ComponentProperty] = []
        if let count {
            props.append(ComponentProperty(name: "count", value: "\(count)", group: "content"))
        }
        return ComponentDescriptor(
            id: "molecule.section-header.\(TextInput.slug(title))",
            name: "SectionHeader (\(title))",
            atomicLevel: .molecule,
            kind: .control,
            properties: props
        )
    }

    public var componentBody: some View {
        HStack(spacing: theme.space.s2) {
            Text(title)
                .font(theme.font(\.ui, weight: .semibold))
                .foregroundStyle(theme.color(\.text100))
                .accessibilityAddTraits(.isHeader)
            if let count {
                Tag("\(count)")
            }
            Spacer(minLength: theme.space.s2)
            trailing
        }
        .frame(minHeight: theme.size.control)
    }
}

@available(macOS 14, *)
extension SectionHeader where Trailing == EmptyView {
    /// A section header with no action.
    public init(_ title: String, count: Int? = nil) {
        self.init(title, count: count) { EmptyView() }
    }
}

/// The top of a sheet: title, optional subtitle, optional trailing actions, and Done, above a hairline.
@available(macOS 14, *)
public struct SheetHeader<Actions: View>: InspectableComponent {
    private let title: String
    private let subtitle: String?
    private let doneTitle: String
    private let onDone: () -> Void
    private let actions: Actions
    @Environment(\.workshopTheme) private var theme

    public init(
        title: String,
        subtitle: String? = nil,
        doneTitle: String = "Done",
        onDone: @escaping () -> Void,
        @ViewBuilder actions: () -> Actions
    ) {
        self.title = title
        self.subtitle = subtitle
        self.doneTitle = doneTitle
        self.onDone = onDone
        self.actions = actions()
    }

    public var componentDescriptor: ComponentDescriptor {
        ComponentDescriptor(
            id: "molecule.sheet-header.\(TextInput.slug(title))",
            name: "SheetHeader (\(title))",
            atomicLevel: .molecule,
            kind: .control,
            properties: [
                ComponentProperty(name: "doneTitle", value: doneTitle, group: "content")
            ]
        )
    }

    public var componentBody: some View {
        VStack(spacing: 0) {
            HStack(spacing: theme.space.s3) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(title)
                        .font(theme.font(\.input, weight: .semibold))
                        .foregroundStyle(theme.color(\.text100))
                        .accessibilityAddTraits(.isHeader)
                    if let subtitle {
                        Text(subtitle)
                            .font(theme.font(\.caption))
                            .foregroundStyle(theme.color(\.text200))
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                actions
                Button(doneTitle, action: onDone)
                    .buttonStyle(.workshop(.default, size: .small))
                    .keyboardShortcut(.cancelAction)
            }
            .padding(theme.space.s3)
            Hairline()
        }
    }
}

@available(macOS 14, *)
extension SheetHeader where Actions == EmptyView {
    public init(
        title: String,
        subtitle: String? = nil,
        doneTitle: String = "Done",
        onDone: @escaping () -> Void
    ) {
        self.init(title: title, subtitle: subtitle, doneTitle: doneTitle, onDone: onDone) {
            EmptyView()
        }
    }
}

/// A square surface with a 1px `line-200` border, optional leading accent bar, and no shadow.
@available(macOS 14, *)
public struct Card<Content: View>: InspectableComponent {
    public let accent: TagTone?
    private let content: Content
    @Environment(\.workshopTheme) private var theme

    public init(@ViewBuilder content: () -> Content) {
        self.accent = nil
        self.content = content()
    }

    public init(accent: TagTone?, @ViewBuilder content: () -> Content) {
        self.accent = accent
        self.content = content()
    }

    public var componentDescriptor: ComponentDescriptor {
        var props: [ComponentProperty] = []
        if let accent {
            props.append(ComponentProperty(name: "accent", value: accent.rawValue, group: "style"))
        }
        return ComponentDescriptor(
            id: "molecule.card",
            name: "Card",
            atomicLevel: .molecule,
            kind: .surface,
            properties: props
        )
    }

    public var componentBody: some View {
        let accentStyle = accent.map { theme.style(for: $0.tone) }
        content
            .background(theme.color(\.bg200))
            .surfaceBorder(accentStyle?.rule ?? theme.colors.line200)
            .overlay(alignment: .leading) {
                Rectangle()
                    .fill(accentStyle?.rule.color ?? .clear)
                    .frame(width: theme.space.s0_5)
            }
    }
}

/// An editorial `// SECTION` eyebrow header: orange `//` prefix,
/// uppercase monospaced label, optional count badge, and optional trailing accessory slot.
@available(macOS 14, *)
public struct SectionKicker<Trailing: View>: InspectableComponent {
    private let title: String
    private let count: Int?
    private let trailing: Trailing
    @Environment(\.workshopTheme) private var theme

    public init(_ title: String, count: Int? = nil, @ViewBuilder trailing: () -> Trailing) {
        self.title = title
        self.count = count
        self.trailing = trailing()
    }

    public var componentDescriptor: ComponentDescriptor {
        var props: [ComponentProperty] = []
        if let count {
            props.append(ComponentProperty(name: "count", value: "\(count)", group: "content"))
        }
        return ComponentDescriptor(
            id: "molecule.section-kicker.\(TextInput.slug(title))",
            name: "SectionKicker (\(title))",
            atomicLevel: .molecule,
            kind: .control,
            properties: props
        )
    }

    public var componentBody: some View {
        HStack(spacing: theme.space.s1_5) {
            Text("//")
                .font(theme.monospaced(\.label, weight: .bold))
                .foregroundStyle(theme.color(\.signal))
                .accessibilityHidden(true)
            Text(title.uppercased())
                .font(theme.monospaced(\.label, weight: .semibold))
                .foregroundStyle(theme.color(\.text300))
                .lineLimit(1)
            if let count {
                Tag("\(count)")
            }
            Spacer(minLength: theme.space.s1)
            trailing
        }
    }
}

@available(macOS 14, *)
extension SectionKicker where Trailing == EmptyView {
    /// A section kicker with no trailing accessory.
    public init(_ title: String, count: Int? = nil) {
        self.init(title, count: count) { EmptyView() }
    }
}
