import SwiftUI
import UIBase
import WorkshopTheme

/// Structured multi-value chip/token input backed by `FlowLayout` and `TokenDraftCommit`.
///
/// Commits individual values on Return or Tab rather than splitting comma-delimited strings.
@available(macOS 14, *)
public struct TokenInput: InspectableComponent {
    public let tokens: [TokenItem]
    public let placeholder: String
    public let error: String?
    public let radius: KeyPath<ThemeTokens.Radius, Double>
    @Binding private var draft: String
    private let onAdd: (String) -> Void
    private let onRemove: (TokenItem) -> Void

    @Environment(\.adeTheme) private var theme
    @Environment(\.isEnabled) private var isEnabled
    @FocusState private var isFocused: Bool
    @State private var duplicateMessage: String?

    public init(
        tokens: [TokenItem],
        draft: Binding<String>,
        placeholder: String = "Add item…",
        error: String? = nil,
        radius: KeyPath<ThemeTokens.Radius, Double> = \.square,
        onAdd: @escaping (String) -> Void,
        onRemove: @escaping (TokenItem) -> Void
    ) {
        self.tokens = tokens
        self._draft = draft
        self.placeholder = placeholder
        self.error = error
        self.radius = radius
        self.onAdd = onAdd
        self.onRemove = onRemove
    }

    /// Convenience initializer for plain string values.
    public init(
        values: [String],
        draft: Binding<String>,
        placeholder: String = "Add item…",
        error: String? = nil,
        radius: KeyPath<ThemeTokens.Radius, Double> = \.square,
        onAdd: @escaping (String) -> Void,
        onRemove: @escaping (String) -> Void
    ) {
        self.init(
            tokens: values.map { TokenItem(id: $0, label: $0) },
            draft: draft,
            placeholder: placeholder,
            error: error,
            radius: radius,
            onAdd: onAdd,
            onRemove: { token in onRemove(token.id) }
        )
    }

    public var componentDescriptor: ComponentDescriptor {
        ComponentDescriptor(
            id: "token-input",
            name: "Token Input",
            atomicLevel: .molecule,
            kind: .control,
            properties: [
                ComponentProperty(name: "count", value: "\(tokens.count)"),
                ComponentProperty(name: "hasError", value: activeError != nil ? "true" : "false"),
            ]
        )
    }

    /// The visible inline error message, preferring the caller-provided `error` over a local duplicate hint.
    public var activeError: String? {
        if let error, !error.isEmpty {
            return error
        }
        return duplicateMessage
    }

    public var componentBody: some View {
        let hasError = activeError != nil
        let borderRole: KeyPath<ThemeTokens.Colors, ThemeColor> =
            hasError ? \.rose : (isFocused ? \.accentText : \.line300)

        VStack(alignment: .leading, spacing: theme.space.s1) {
            FlowLayout(horizontalSpacing: theme.space.s1_5, verticalSpacing: theme.space.s1_5) {
                ForEach(tokens) { token in
                    tokenChip(token)
                }

                TextField(placeholder, text: $draft)
                    .textFieldStyle(.plain)
                    .font(theme.font(\.small))
                    .foregroundStyle(theme.color(\.text100))
                    .focused($isFocused)
                    .frame(minWidth: 110, idealWidth: 150, maxWidth: .infinity, minHeight: theme.size.tag, alignment: .leading)
                    .onSubmit {
                        commitDraft()
                    }
                    .onKeyPress(.tab) {
                        let trimmed = draft.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard !trimmed.isEmpty else { return .ignored }
                        commitDraft()
                        return .handled
                    }
                    .onChange(of: draft) { _, _ in
                        if duplicateMessage != nil {
                            duplicateMessage = nil
                        }
                    }
                    .accessibilityLabel(placeholder)
            }
            .padding(.horizontal, theme.space.s2)
            .padding(.vertical, theme.space.s1_5)
            .frame(maxWidth: .infinity, minHeight: theme.size.control, alignment: .leading)
            .surface(\.bg100, border: borderRole, radius: radius)
            .focusRing(isFocused: isFocused)
            .opacity(isEnabled ? 1 : Metrics.disabledOpacity)

            if let message = activeError {
                Text(message)
                    .font(theme.font(\.caption))
                    .foregroundStyle(theme.color(\.rose))
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityLabel("Error: \(message)")
            }
        }
        .accessibilityElement(children: .contain)
    }

    private func tokenChip(_ token: TokenItem) -> some View {
        HStack(spacing: theme.space.s1) {
            Text(verbatim: token.label)
                .font(theme.monospaced(\.caption, weight: .medium))
                .foregroundStyle(theme.color(\.text100))
                .lineLimit(1)
                .truncationMode(.middle)
            if let secondary = token.secondaryLabel, !secondary.isEmpty {
                Text(verbatim: secondary)
                    .font(theme.monospaced(\.axis))
                    .foregroundStyle(theme.color(\.text300))
                    .lineLimit(1)
            }
            Button {
                onRemove(token)
            } label: {
                Image(systemName: "xmark")
                    .font(theme.font(\.axis, weight: .semibold))
                    .foregroundStyle(theme.color(\.text300))
                    .frame(width: theme.size.logoSm, height: theme.size.logoSm)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(!isEnabled)
            .accessibilityLabel("Remove \(token.label)")
        }
        .padding(.horizontal, theme.space.s1_5)
        .frame(height: theme.size.tag)
        .surface(\.bg200, border: \.line200, radius: radius)
    }

    /// Evaluates the current draft using `TokenDraftCommit` and invokes `onAdd` when valid.
    public func commitDraft() {
        let decision = TokenDraftCommit.evaluate(draft: draft, existing: tokens)
        switch decision {
        case .add(let value):
            duplicateMessage = nil
            onAdd(value)
            if decision.clearsDraft {
                draft = ""
            }
        case .duplicate(let value):
            duplicateMessage = "\(value) is already added."
        case .empty:
            break
        }
    }
}
