import SwiftUI
import UIBase
import WorkshopTheme

/// One choice in a `Select`: the value it sets and the words it shows.
@available(macOS 14, *)
public struct SelectOption<Value: Hashable & Sendable>: Identifiable, Sendable, Equatable {
    public var id: Value { value }
    public let value: Value
    public let title: String

    public init(_ value: Value, title: String) {
        self.value = value
        self.title = title
    }
}

/// The Workshop select: a themed field that opens a menu of choices. Use it instead of a native `Picker`, which
/// draws a system pop-up button that ignores the theme.
@available(macOS 14, *)
public struct Select<Value: Hashable & Sendable>: InspectableComponent {
    private let accessibilityName: String
    private let options: [SelectOption<Value>]
    private let placeholder: String
    private let isInvalid: Bool
    @Binding private var selection: Value
    @Environment(\.workshopTheme) private var theme
    @State private var isHovered = false
    @FocusState private var isFocused: Bool

    /// - Parameters:
    ///   - accessibilityName: What the field chooses, such as "Connection".
    ///   - selection: The chosen value.
    ///   - options: The choices, in display order.
    ///   - placeholder: The words shown when the selection matches no option.
    ///   - isInvalid: Highlights the field border in `rose` when validation fails.
    public init(
        _ accessibilityName: String,
        selection: Binding<Value>,
        options: [SelectOption<Value>],
        placeholder: String = "Choose…",
        isInvalid: Bool = false
    ) {
        self.accessibilityName = accessibilityName
        self._selection = selection
        self.options = options
        self.placeholder = placeholder
        self.isInvalid = isInvalid
    }

    public var componentDescriptor: ComponentDescriptor {
        ComponentDescriptor(
            id: "select.\(accessibilityName.lowercased().replacingOccurrences(of: " ", with: "-"))",
            name: accessibilityName,
            atomicLevel: .atom,
            kind: .control
        )
    }

    public var componentBody: some View {
        let title = Self.title(for: selection, in: options, placeholder: placeholder)
        Menu {
            Picker(accessibilityName, selection: $selection) {
                ForEach(options) { option in
                    Text(verbatim: option.title).tag(option.value)
                }
            }
            .pickerStyle(.inline)
            .labelsHidden()
        } label: {
            SelectFace(title: title)
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .focused($isFocused)
        .modifier(SelectChrome(isHovered: isHovered, isInvalid: isInvalid))
        .focusRing(isFocused: isFocused)
        .onHover { isHovered = $0 }
        .workshopCursor(.pointingHand)
        .accessibilityLabel(accessibilityName)
        .accessibilityValue(title)
    }

    /// The words the field shows: the selected option's title, or the placeholder when nothing matches.
    nonisolated public static func title(
        for value: Value?, in options: [SelectOption<Value>], placeholder: String
    ) -> String {
        options.first { $0.value == value }?.title ?? placeholder
    }
}

/// What a select shows: the chosen title and a disclosure chevron. Pure SwiftUI, so snapshots can draw it.
@available(macOS 14, *)
struct SelectFace: View {
    static let chevronSymbol = "chevron.down"

    let title: String
    @Environment(\.workshopTheme) private var theme

    var body: some View {
        HStack(spacing: theme.space.s2) {
            Text(verbatim: title)
                .lineLimit(1)
                .truncationMode(.middle)
                .frame(maxWidth: .infinity, alignment: .leading)
            Image(systemName: Self.chevronSymbol)
                .font(theme.font(\.axis, weight: .semibold))
                .foregroundStyle(theme.color(\.text300))
                .accessibilityHidden(true)
        }
        .font(theme.font(\.small))
        .foregroundStyle(theme.color(\.text100))
    }
}

/// The field around a select: control height, inset ground and a hairline that turns accent on hover or rose when invalid.
@available(macOS 14, *)
struct SelectChrome: ViewModifier {
    let isHovered: Bool
    var isInvalid: Bool = false
    @Environment(\.workshopTheme) private var theme
    @Environment(\.isEnabled) private var isEnabled

    func body(content: Content) -> some View {
        content
            .padding(.horizontal, theme.space.s2)
            .frame(maxWidth: .infinity, minHeight: theme.size.controlSm)
            .background(theme.color(\.bg100))
            .overlay {
                Rectangle().strokeBorder(
                    borderColor,
                    lineWidth: Metrics.hairline
                )
            }
            .contentShape(Rectangle())
            .opacity(isEnabled ? 1 : Metrics.disabledOpacity)
    }

    private var borderColor: Color {
        if isInvalid {
            return theme.color(\.rose)
        }
        return isEnabled && isHovered ? theme.color(\.accentText) : theme.color(\.line300)
    }
}
