import SwiftUI
import UIBase
import WorkshopTheme

/// Resolved colours for a ``Select`` control across rest, hover, focus, validation, and disabled states.
@available(macOS 14, *)
public struct SelectAppearance: Sendable, Equatable {
    public let ground: ThemeColor
    public let border: ThemeColor
    public let chevron: ThemeColor
    public let indicatorGround: ThemeColor
    public let opacity: Double

    public static func resolve(
        theme: ThemeTokens,
        isHovered: Bool,
        isFocused: Bool,
        isInvalid: Bool,
        isEnabled: Bool
    ) -> SelectAppearance {
        let c = theme.colors
        let liveHover = isEnabled && isHovered
        let liveFocus = isEnabled && isFocused
        let active = liveHover || liveFocus
        let border: ThemeColor = if isInvalid {
            c.rose
        } else if active {
            c.accent
        } else {
            c.line300
        }
        return SelectAppearance(
            ground: active ? c.bg200 : c.bg100,
            border: border,
            chevron: active ? c.accentText : c.text200,
            indicatorGround: active ? c.accentSoft : c.bg200,
            opacity: isEnabled ? 1 : Metrics.disabledOpacity
        )
    }
}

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
            SelectFace(title: title, isHovered: isHovered, isFocused: isFocused)
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .focused($isFocused)
        .modifier(SelectChrome(isHovered: isHovered, isFocused: isFocused, isInvalid: isInvalid))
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

/// What a select shows: the chosen title and an accented trailing disclosure zone. Pure SwiftUI, so snapshots can draw it.
@available(macOS 14, *)
struct SelectFace: View {
    static let chevronSymbol = "chevron.down"

    let title: String
    var isHovered: Bool = false
    var isFocused: Bool = false
    @Environment(\.workshopTheme) private var theme
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        let look = SelectAppearance.resolve(
            theme: theme,
            isHovered: isHovered,
            isFocused: isFocused,
            isInvalid: false,
            isEnabled: isEnabled
        )
        HStack(spacing: 0) {
            Text(verbatim: title)
                .lineLimit(1)
                .truncationMode(.middle)
                .padding(.horizontal, theme.space.s2)
                .frame(maxWidth: .infinity, alignment: .leading)

            Hairline(.vertical)

            Image(systemName: Self.chevronSymbol)
                .font(theme.font(\.axis, weight: .semibold))
                .foregroundStyle(look.chevron.color)
                .frame(width: theme.size.controlXs)
                .frame(minHeight: theme.size.controlSm)
                .background(look.indicatorGround.color)
                .accessibilityHidden(true)
        }
        .font(theme.font(\.small))
        .foregroundStyle(theme.color(\.text100))
    }
}

/// The field around a select: control height, inset ground and a hairline that turns accent on hover/focus or rose when invalid.
@available(macOS 14, *)
struct SelectChrome: ViewModifier {
    let isHovered: Bool
    var isFocused: Bool = false
    var isInvalid: Bool = false
    @Environment(\.workshopTheme) private var theme
    @Environment(\.isEnabled) private var isEnabled

    func body(content: Content) -> some View {
        let look = SelectAppearance.resolve(
            theme: theme,
            isHovered: isHovered,
            isFocused: isFocused,
            isInvalid: isInvalid,
            isEnabled: isEnabled
        )
        content
            .frame(maxWidth: .infinity, minHeight: theme.size.controlSm)
            .background(look.ground.color)
            .overlay {
                Rectangle().strokeBorder(
                    look.border.color,
                    lineWidth: Metrics.hairline
                )
            }
            .contentShape(Rectangle())
            .opacity(look.opacity)
    }
}
