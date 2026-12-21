import SwiftUI
import UIBase
import WorkshopTheme

/// Resolved colours and focus accents for text inputs across rest, hover, focus, invalid, and disabled states.
@available(macOS 14, *)
public struct InputFieldAppearance: Sendable, Equatable {
    public let ground: ThemeColor
    public let border: ThemeColor
    public let symbol: ThemeColor
    public let showsAccentBar: Bool
    public let opacity: Double

    public static func resolve(
        theme: ThemeTokens,
        isHovered: Bool,
        isFocused: Bool,
        isInvalid: Bool,
        isEnabled: Bool
    ) -> InputFieldAppearance {
        let c = theme.colors
        let liveHover = isEnabled && isHovered
        let liveFocus = isEnabled && isFocused
        let ground: ThemeColor = (liveFocus || liveHover) ? c.bg200 : c.bg100
        let border: ThemeColor = if isInvalid {
            c.rose
        } else if liveFocus {
            c.accent
        } else if liveHover {
            c.accentText
        } else {
            c.line300
        }
        let symbol: ThemeColor = if liveFocus {
            c.accentText
        } else if liveHover {
            c.text200
        } else {
            c.text300
        }
        return InputFieldAppearance(
            ground: ground,
            border: border,
            symbol: symbol,
            showsAccentBar: liveFocus && !isInvalid,
            opacity: isEnabled ? 1 : Metrics.disabledOpacity
        )
    }
}

/// Token-driven square text field style for single-line inputs.
@available(macOS 14, *)
public struct SurfaceTextFieldStyle: TextFieldStyle {
    public let isInvalid: Bool
    public let isMonospaced: Bool

    public init(isInvalid: Bool = false, isMonospaced: Bool = false) {
        self.isInvalid = isInvalid
        self.isMonospaced = isMonospaced
    }

    public func _body(configuration: TextField<Self._Label>) -> some View {
        configuration.modifier(
            SurfaceTextFieldModifier(
                isInvalid: isInvalid,
                isMonospaced: isMonospaced
            )
        )
    }
}

@available(macOS 14, *)
extension TextFieldStyle where Self == SurfaceTextFieldStyle {
    /// Workshop square surface field style.
    public static func surface(
        isInvalid: Bool = false,
        isMonospaced: Bool = false
    ) -> SurfaceTextFieldStyle {
        SurfaceTextFieldStyle(isInvalid: isInvalid, isMonospaced: isMonospaced)
    }
}

@available(macOS 14, *)
private struct SurfaceTextFieldModifier: ViewModifier {
    let isInvalid: Bool
    let isMonospaced: Bool
    @Environment(\.adeTheme) private var theme
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isHovered = false
    @FocusState private var isFocused: Bool

    nonisolated init(isInvalid: Bool, isMonospaced: Bool) {
        self.isInvalid = isInvalid
        self.isMonospaced = isMonospaced
    }

    func body(content: Content) -> some View {
        let look = InputFieldAppearance.resolve(
            theme: theme,
            isHovered: isHovered,
            isFocused: isFocused,
            isInvalid: isInvalid,
            isEnabled: isEnabled
        )
        content
            .textFieldStyle(.plain)
            .font(isMonospaced ? theme.monospaced(\.small) : theme.font(\.small))
            .foregroundStyle(theme.color(\.text100))
            .focused($isFocused)
            .padding(.horizontal, theme.space.s2)
            .frame(maxWidth: .infinity, minHeight: theme.size.controlSm)
            .background(look.ground.color)
            .surfaceBorder(look.border)
            .overlay(alignment: .leading) {
                Rectangle()
                    .fill(look.showsAccentBar ? theme.color(\.accent) : .clear)
                    .frame(width: theme.space.s0_5)
            }
            .focusRing(isFocused: isFocused)
            .opacity(look.opacity)
            .animation(Motion.animation(\.fast, in: theme, reduceMotion: reduceMotion), value: isHovered)
            .onHover { isHovered = $0 }
    }
}

/// Single-line text input with optional leading glyph, optional clear button, validation border, and focus accent bar.
@available(macOS 14, *)
public struct TextInput: InspectableComponent {
    private let placeholder: String
    @Binding private var text: String
    private let leadingSymbol: String?
    private let isClearable: Bool
    private let isInvalid: Bool
    private let isMonospaced: Bool
    private let accessibilityLabelText: String

    @Environment(\.adeTheme) private var theme
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isHovered = false
    @FocusState private var isFocused: Bool

    public init(
        _ placeholder: String,
        text: Binding<String>,
        leadingSymbol: String? = nil,
        isClearable: Bool = false,
        isInvalid: Bool = false,
        isMonospaced: Bool = false,
        accessibilityLabel: String? = nil
    ) {
        self.placeholder = placeholder
        self._text = text
        self.leadingSymbol = leadingSymbol
        self.isClearable = isClearable
        self.isInvalid = isInvalid
        self.isMonospaced = isMonospaced
        self.accessibilityLabelText = accessibilityLabel ?? placeholder
    }

    public var componentDescriptor: ComponentDescriptor {
        ComponentDescriptor(
            id: "text-input.\(Self.slug(accessibilityLabelText))",
            name: accessibilityLabelText,
            atomicLevel: .atom,
            kind: .control
        )
    }

    public var componentBody: some View {
        let look = InputFieldAppearance.resolve(
            theme: theme,
            isHovered: isHovered,
            isFocused: isFocused,
            isInvalid: isInvalid,
            isEnabled: isEnabled
        )
        HStack(spacing: theme.space.s1_5) {
            if let leadingSymbol {
                Image(systemName: leadingSymbol)
                    .font(theme.font(\.caption))
                    .foregroundStyle(look.symbol.color)
                    .accessibilityHidden(true)
            }

            ZStack(alignment: .leading) {
                if text.isEmpty {
                    Text(verbatim: placeholder)
                        .font(fieldFont)
                        .foregroundStyle(theme.color(\.text300))
                        .lineLimit(1)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }

                TextField("", text: $text)
                    .textFieldStyle(.plain)
                    .font(fieldFont)
                    .foregroundStyle(theme.color(\.text100))
                    .focused($isFocused)
                    .accessibilityLabel(accessibilityLabelText)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            if isClearable, !text.isEmpty, isEnabled {
                Button {
                    text = ""
                } label: {
                    Image(systemName: "xmark")
                        .font(theme.font(\.axis, weight: .semibold))
                        .foregroundStyle(theme.color(\.text300))
                        .frame(width: theme.size.icon, height: theme.size.icon)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .workshopCursor(.pointingHand)
                .help("Clear \(accessibilityLabelText)")
                .accessibilityLabel("Clear \(accessibilityLabelText)")
            }
        }
        .padding(.horizontal, theme.space.s2)
        .frame(maxWidth: .infinity, minHeight: theme.size.controlSm)
        .background(look.ground.color)
        .surfaceBorder(look.border)
        .overlay(alignment: .leading) {
            Rectangle()
                .fill(look.showsAccentBar ? theme.color(\.accent) : .clear)
                .frame(width: theme.space.s0_5)
        }
        .focusRing(isFocused: isFocused)
        .opacity(look.opacity)
        .animation(Motion.animation(\.fast, in: theme, reduceMotion: reduceMotion), value: isHovered)
        .onHover { isHovered = $0 }
    }

    private var fieldFont: Font {
        isMonospaced ? theme.monospaced(\.small) : theme.font(\.small)
    }

    nonisolated static func slug(_ label: String) -> String {
        let lowered = label.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        let mapped = lowered.replacingOccurrences(of: " ", with: "-")
        return mapped.isEmpty ? "field" : mapped
    }
}

/// Single-line secret input with the same square chrome as ``TextInput`` and an optional reveal toggle.
@available(macOS 14, *)
public struct SecureInput: InspectableComponent {
    private let placeholder: String
    @Binding private var text: String
    private let leadingSymbol: String?
    private let isRevealable: Bool
    private let isInvalid: Bool
    private let isMonospaced: Bool
    private let accessibilityLabelText: String

    @Environment(\.adeTheme) private var theme
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isHovered = false
    @State private var isRevealed = false
    @FocusState private var isFocused: Bool

    public init(
        _ placeholder: String,
        text: Binding<String>,
        leadingSymbol: String? = nil,
        isRevealable: Bool = true,
        isInvalid: Bool = false,
        isMonospaced: Bool = false,
        accessibilityLabel: String? = nil
    ) {
        self.placeholder = placeholder
        self._text = text
        self.leadingSymbol = leadingSymbol
        self.isRevealable = isRevealable
        self.isInvalid = isInvalid
        self.isMonospaced = isMonospaced
        self.accessibilityLabelText = accessibilityLabel ?? placeholder
    }

    public var componentDescriptor: ComponentDescriptor {
        ComponentDescriptor(
            id: "secure-input.\(TextInput.slug(accessibilityLabelText))",
            name: accessibilityLabelText,
            atomicLevel: .atom,
            kind: .control
        )
    }

    public var componentBody: some View {
        let look = InputFieldAppearance.resolve(
            theme: theme,
            isHovered: isHovered,
            isFocused: isFocused,
            isInvalid: isInvalid,
            isEnabled: isEnabled
        )
        HStack(spacing: theme.space.s1_5) {
            if let leadingSymbol {
                Image(systemName: leadingSymbol)
                    .font(theme.font(\.caption))
                    .foregroundStyle(look.symbol.color)
                    .accessibilityHidden(true)
            }

            ZStack(alignment: .leading) {
                if text.isEmpty {
                    Text(verbatim: placeholder)
                        .font(fieldFont)
                        .foregroundStyle(theme.color(\.text300))
                        .lineLimit(1)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }

                if isRevealed {
                    TextField("", text: $text)
                        .textFieldStyle(.plain)
                        .font(fieldFont)
                        .foregroundStyle(theme.color(\.text100))
                        .focused($isFocused)
                        .accessibilityLabel(accessibilityLabelText)
                } else {
                    SecureField("", text: $text)
                        .textFieldStyle(.plain)
                        .font(fieldFont)
                        .foregroundStyle(theme.color(\.text100))
                        .focused($isFocused)
                        .accessibilityLabel(accessibilityLabelText)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            if isRevealable, isEnabled {
                Button {
                    isRevealed.toggle()
                } label: {
                    Image(systemName: isRevealed ? "eye.slash" : "eye")
                        .font(theme.font(\.caption))
                        .foregroundStyle(theme.color(\.text300))
                        .frame(width: theme.size.icon, height: theme.size.icon)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .workshopCursor(.pointingHand)
                .help(isRevealed ? "Hide \(accessibilityLabelText)" : "Reveal \(accessibilityLabelText)")
                .accessibilityLabel(isRevealed ? "Hide \(accessibilityLabelText)" : "Reveal \(accessibilityLabelText)")
            }
        }
        .padding(.horizontal, theme.space.s2)
        .frame(maxWidth: .infinity, minHeight: theme.size.controlSm)
        .background(look.ground.color)
        .surfaceBorder(look.border)
        .overlay(alignment: .leading) {
            Rectangle()
                .fill(look.showsAccentBar ? theme.color(\.accent) : .clear)
                .frame(width: theme.space.s0_5)
        }
        .focusRing(isFocused: isFocused)
        .opacity(look.opacity)
        .animation(Motion.animation(\.fast, in: theme, reduceMotion: reduceMotion), value: isHovered)
        .onHover { isHovered = $0 }
    }

    private var fieldFont: Font {
        isMonospaced ? theme.monospaced(\.small) : theme.font(\.small)
    }
}

/// Multi-line text editor wrapped in Workshop's square surface chrome.
@available(macOS 14, *)
public struct TextArea: InspectableComponent {
    private let placeholder: String
    @Binding private var text: String
    private let minHeight: CGFloat?
    private let isInvalid: Bool
    private let isMonospaced: Bool
    private let accessibilityLabelText: String

    @Environment(\.adeTheme) private var theme
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isHovered = false
    @FocusState private var isFocused: Bool

    public init(
        _ placeholder: String = "",
        text: Binding<String>,
        minHeight: CGFloat? = nil,
        isInvalid: Bool = false,
        isMonospaced: Bool = false,
        accessibilityLabel: String
    ) {
        self.placeholder = placeholder
        self._text = text
        self.minHeight = minHeight
        self.isInvalid = isInvalid
        self.isMonospaced = isMonospaced
        self.accessibilityLabelText = accessibilityLabel
    }

    public var componentDescriptor: ComponentDescriptor {
        ComponentDescriptor(
            id: "text-area.\(TextInput.slug(accessibilityLabelText))",
            name: accessibilityLabelText,
            atomicLevel: .atom,
            kind: .control
        )
    }

    public var componentBody: some View {
        let resolvedMinHeight = minHeight ?? (theme.size.control * 3)
        let look = InputFieldAppearance.resolve(
            theme: theme,
            isHovered: isHovered,
            isFocused: isFocused,
            isInvalid: isInvalid,
            isEnabled: isEnabled
        )
        ZStack(alignment: .topLeading) {
            TextEditor(text: $text)
                .scrollContentBackground(.hidden)
                .font(fieldFont)
                .lineSpacing(theme.space.s1)
                .foregroundStyle(theme.color(\.text100))
                .focused($isFocused)
                .padding(.horizontal, theme.space.s1_5)
                .padding(.vertical, theme.space.s1_5)
                .accessibilityLabel(accessibilityLabelText)

            if text.isEmpty, !placeholder.isEmpty {
                Text(verbatim: placeholder)
                    .font(fieldFont)
                    .foregroundStyle(theme.color(\.text300))
                    .padding(.horizontal, theme.space.s2_5)
                    .padding(.vertical, theme.space.s2)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
        .frame(maxWidth: .infinity, minHeight: resolvedMinHeight, alignment: .topLeading)
        .background(look.ground.color)
        .surfaceBorder(look.border)
        .overlay(alignment: .leading) {
            Rectangle()
                .fill(look.showsAccentBar ? theme.color(\.accent) : .clear)
                .frame(width: theme.space.s0_5)
        }
        .focusRing(isFocused: isFocused)
        .opacity(look.opacity)
        .animation(Motion.animation(\.fast, in: theme, reduceMotion: reduceMotion), value: isHovered)
        .onHover { isHovered = $0 }
    }

    private var fieldFont: Font {
        isMonospaced ? theme.monospaced(\.small) : theme.font(\.small)
    }
}

#if DEBUG
#Preview("Text Inputs") {
    ThemeGallery {
        VStack(alignment: .leading, spacing: 8) {
            TextInput("Search plugins…", text: .constant(""), leadingSymbol: "magnifyingglass", isClearable: true)
            TextInput("Invalid value", text: .constant("bad-ref"), isInvalid: true, isMonospaced: true)
            SecureInput("API token…", text: .constant("secret"), leadingSymbol: "key")
            TextArea("Add notes…", text: .constant(""), accessibilityLabel: "Notes")
        }
    }
}
#endif
