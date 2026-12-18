import SwiftUI
import UIBase
import WorkshopTheme

/// A themed search input with leading search glyph, clear button when non-empty,
/// debounced query notifications, keyboard focus ring, and optional trailing slot.
@available(macOS 14, *)
public struct SearchBar<Trailing: View>: InspectableComponent {
    public let placeholder: String
    public let debounce: Duration
    public let radius: KeyPath<ThemeTokens.Radius, Double>
    @Binding private var query: String
    private let onQueryChange: ((String) -> Void)?
    private let trailing: Trailing

    @Environment(\.adeTheme) private var theme
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @FocusState private var isFocused: Bool
    @State private var hasInitialized = false

    public init(
        query: Binding<String>,
        placeholder: String = "Search…",
        debounce: Duration = .milliseconds(250),
        radius: KeyPath<ThemeTokens.Radius, Double> = \.square,
        onQueryChange: ((String) -> Void)? = nil,
        @ViewBuilder trailing: () -> Trailing
    ) {
        self._query = query
        self.placeholder = placeholder
        self.debounce = debounce
        self.radius = radius
        self.onQueryChange = onQueryChange
        self.trailing = trailing()
    }

    public var componentDescriptor: ComponentDescriptor {
        ComponentDescriptor(
            id: "search-bar",
            name: "Search Bar",
            atomicLevel: .molecule,
            kind: .control,
            properties: [
                ComponentProperty(name: "placeholder", value: placeholder),
                ComponentProperty(name: "hasQuery", value: query.isEmpty ? "false" : "true"),
            ]
        )
    }

    public var componentBody: some View {
        HStack(spacing: theme.space.s1_5) {
            Image(systemName: "magnifyingglass")
                .font(theme.font(\.caption, weight: .medium))
                .foregroundStyle(isFocused ? theme.color(\.accentText) : theme.color(\.text300))
                .accessibilityHidden(true)

            TextField(placeholder, text: $query)
                .textFieldStyle(.plain)
                .font(theme.font(\.small))
                .foregroundStyle(theme.color(\.text100))
                .focused($isFocused)
                .accessibilityLabel(placeholder)

            if !query.isEmpty {
                Button {
                    query = ""
                    onQueryChange?("")
                } label: {
                    Image(systemName: "xmark")
                        .font(theme.font(\.axis, weight: .semibold))
                        .foregroundStyle(theme.color(\.text300))
                        .frame(width: theme.size.tag, height: theme.size.tag)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .workshopCursor(.pointingHand)
                .disabled(!isEnabled)
                .accessibilityLabel("Clear search")
            }

            trailing
        }
        .padding(.horizontal, theme.space.s2)
        .frame(maxWidth: .infinity, minHeight: theme.size.controlSm)
        .surface(\.bg100, border: isFocused ? \.accentText : \.line300, radius: radius)
        .focusRing(isFocused: isFocused)
        .opacity(isEnabled ? 1 : Metrics.disabledOpacity)
        .animation(Motion.animation(\.fast, in: theme, reduceMotion: reduceMotion), value: query.isEmpty)
        .task(id: query) {
            guard onQueryChange != nil else { return }
            if !hasInitialized {
                hasInitialized = true
                return
            }
            if debounce > .zero {
                try? await Task.sleep(for: debounce)
            }
            guard !Task.isCancelled else { return }
            onQueryChange?(query)
        }
        .accessibilityElement(children: .contain)
    }
}

@available(macOS 14, *)
extension SearchBar where Trailing == EmptyView {
    /// A search bar with no trailing accessory view.
    public init(
        query: Binding<String>,
        placeholder: String = "Search…",
        debounce: Duration = .milliseconds(250),
        radius: KeyPath<ThemeTokens.Radius, Double> = \.square,
        onQueryChange: ((String) -> Void)? = nil
    ) {
        self.init(
            query: query,
            placeholder: placeholder,
            debounce: debounce,
            radius: radius,
            onQueryChange: onQueryChange
        ) {
            EmptyView()
        }
    }
}
