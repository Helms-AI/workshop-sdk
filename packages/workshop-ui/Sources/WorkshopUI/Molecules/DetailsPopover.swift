import SwiftUI
import UIBase
import WorkshopTheme

/// One raw value shown in a details popover, such as an id, digest or URL.
@available(macOS 14, *)
public struct DetailField: Identifiable, Sendable, Equatable {
    public var id: String { label }
    public let label: String
    public let value: String

    public init(label: String, value: String) {
        self.label = label
        self.value = value
    }
}

/// The content of a details popover: a title and label–value rows, each with a copy button.
@available(macOS 14, *)
public struct DetailsList: InspectableComponent {
    private let title: String
    private let fields: [DetailField]
    private let clipboard: any ClipboardWriting
    @Environment(\.workshopTheme) private var theme

    public init(title: String, fields: [DetailField], clipboard: any ClipboardWriting = SystemClipboard()) {
        self.title = title
        self.fields = fields
        self.clipboard = clipboard
    }

    public var componentDescriptor: ComponentDescriptor {
        ComponentDescriptor(
            id: "molecule.details-list.\(TextInput.slug(title))",
            name: "DetailsList (\(title))",
            atomicLevel: .molecule,
            kind: .surface,
            properties: [
                ComponentProperty(name: "fields", value: "\(fields.count)", group: "content")
            ]
        )
    }

    public var componentBody: some View {
        VStack(alignment: .leading, spacing: theme.space.s2) {
            Text(title.uppercased())
                .font(theme.monospaced(\.label, weight: .medium))
                .foregroundStyle(theme.color(\.text300))
                .accessibilityAddTraits(.isHeader)
            Grid(alignment: .leading, horizontalSpacing: theme.space.s3, verticalSpacing: theme.space.s1) {
                ForEach(fields) { field in
                    GridRow {
                        Text(field.label)
                            .font(theme.font(\.caption))
                            .foregroundStyle(theme.color(\.text300))
                        Text(field.value)
                            .font(theme.monospaced(\.caption))
                            .foregroundStyle(theme.color(\.text100))
                            .lineLimit(1)
                            .truncationMode(.middle)
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        CopyButton(
                            value: field.value, accessibilityName: field.label.lowercased(),
                            clipboard: clipboard)
                    }
                }
            }
        }
        .padding(theme.space.s3)
        .background(theme.color(\.bg200))
    }
}

/// A trigger that opens raw ids and digests in a floating popover, out of the way of the main view.
@available(macOS 14, *)
public struct DetailsPopover<Label: View>: InspectableComponent {
    private let title: String
    private let fields: [DetailField]
    private let clipboard: any ClipboardWriting
    private let label: Label
    @Environment(\.workshopTheme) private var theme
    @State private var isPresented = false

    /// - Parameters:
    ///   - title: The popover's heading, such as "Tags details".
    ///   - fields: The raw values.
    ///   - clipboard: Where copy buttons write.
    ///   - label: The trigger's content.
    public init(
        title: String, fields: [DetailField], clipboard: any ClipboardWriting = SystemClipboard(),
        @ViewBuilder label: () -> Label
    ) {
        self.title = title
        self.fields = fields
        self.clipboard = clipboard
        self.label = label()
    }

    public var componentDescriptor: ComponentDescriptor {
        ComponentDescriptor(
            id: "molecule.details-popover.\(TextInput.slug(title))",
            name: "DetailsPopover (\(title))",
            atomicLevel: .molecule,
            kind: .control,
            properties: [
                ComponentProperty(name: "fields", value: "\(fields.count)", group: "content"),
                ComponentProperty(name: "presented", value: isPresented ? "true" : "false", group: "state"),
            ]
        )
    }

    public var componentBody: some View {
        Button { toggle() } label: { label }
            .buttonStyle(.workshop(.quiet, size: .small))
            .accessibilityLabel(title)
            .popover(isPresented: $isPresented, arrowEdge: .bottom) {
                DetailsList(title: title, fields: fields, clipboard: clipboard)
                    .environment(\.workshopTheme, theme)
            }
    }

    private func toggle() {
        isPresented.toggle()
    }
}
