import SwiftUI
import UIBase
import WorkshopTheme

/// One chip: a tag path and how many nested tags it includes.
@available(macOS 14, *)
public struct TagChip: Identifiable, Sendable, Equatable {
    /// The full normalized path. Identity is the path, never the leaf.
    public let id: String
    /// What the chip shows, such as "work > mobile".
    public let label: String
    /// How many descendants the tag includes.
    public let nestedCount: Int

    public init(id: String, label: String, nestedCount: Int = 0) {
        self.id = id
        self.label = label
        self.nestedCount = nestedCount
    }

    /// "+N nested", or nil when there are none.
    public var nestedLabel: String? { nestedCount > 0 ? "+\(nestedCount) nested" : nil }
}

/// What submitting the draft field means.
@available(macOS 14, *)
public enum TagDraftCommit: Sendable, Equatable {
    /// Ask the caller to add this trimmed text. The caller validates it and reports any error.
    case add(String)
    /// The field was blank; nothing happens.
    case empty
    /// A chip with this exact text already exists; nothing is added.
    case duplicate(String)

    /// Decides what a Return or Tab in the draft field does.
    public static func evaluate(draft: String, existing: [TagChip]) -> TagDraftCommit {
        let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.isEmpty { return .empty }
        if existing.contains(where: { $0.id == text || $0.label == text }) { return .duplicate(text) }
        return .add(text)
    }

    /// Whether the field keeps its text after the commit. Only a request to add clears it.
    public var clearsDraft: Bool {
        if case .add = self { return true }
        return false
    }
}

/// Chips with remove buttons and a field that adds on Return or Tab.
@available(macOS 14, *)
public struct TagChips: InspectableComponent {
    private let chips: [TagChip]
    @Binding private var draft: String
    private let error: String?
    private let placeholder: String
    private let onAdd: (String) -> Void
    private let onRemove: (TagChip) -> Void
    @Environment(\.workshopTheme) private var theme

    /// - Parameters:
    ///   - chips: The current tags. The caller owns them.
    ///   - draft: The add field's text.
    ///   - error: A validation message from the caller, shown under the field.
    ///   - placeholder: The field's hint, such as "parent > child".
    ///   - onAdd: Receives trimmed, non-duplicate text to validate and add.
    ///   - onRemove: Removes one chip.
    public init(
        chips: [TagChip], draft: Binding<String>, error: String? = nil, placeholder: String = "parent > child",
        onAdd: @escaping (String) -> Void, onRemove: @escaping (TagChip) -> Void
    ) {
        self.chips = chips
        _draft = draft
        self.error = error
        self.placeholder = placeholder
        self.onAdd = onAdd
        self.onRemove = onRemove
    }

    public var componentDescriptor: ComponentDescriptor {
        ComponentDescriptor(
            id: "molecule.tag-chips",
            name: "TagChips",
            atomicLevel: .molecule,
            kind: .control,
            properties: [
                ComponentProperty(name: "chips", value: "\(chips.count)", group: "content"),
                ComponentProperty(name: "hasError", value: error != nil ? "true" : "false", group: "state"),
            ]
        )
    }

    public var componentBody: some View {
        VStack(alignment: .leading, spacing: theme.space.s1_5) {
            FlowLayout(spacing: theme.space.s1) {
                ForEach(chips) { chip in
                    TagChipView(chip: chip) { onRemove(chip) }
                }
            }
            // AppKit ignores a styled prompt, so the hint is drawn in text-300 behind an empty prompt.
            TextField(text: $draft, prompt: Text(verbatim: "")) { Text(placeholder) }
                .textFieldStyle(.plain)
                .font(theme.font(\.small))
                .foregroundStyle(theme.color(\.text100))
                .padding(.horizontal, theme.space.s2)
                .frame(height: theme.size.controlSm)
                .overlay(alignment: .leading) {
                    if draft.isEmpty {
                        Text(placeholder)
                            .font(theme.font(\.small))
                            .foregroundStyle(theme.color(\.text300))
                            .padding(.horizontal, theme.space.s2)
                            .allowsHitTesting(false)
                            .accessibilityHidden(true)
                    }
                }
                .background(theme.color(\.bg100))
                .surfaceBorder(error == nil ? theme.colors.line300 : theme.colors.rose)
                .accessibilityLabel("Add a tag")
                .onSubmit { commit() }
                .onKeyPress(.tab) { commit().clearsDraft ? .handled : .ignored }
            if let error {
                Text(error)
                    .font(theme.font(\.caption))
                    .foregroundStyle(theme.color(\.rose))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    @discardableResult
    private func commit() -> TagDraftCommit {
        let result = TagDraftCommit.evaluate(draft: draft, existing: chips)
        if case .add(let text) = result {
            onAdd(text)
            draft = ""
        }
        return result
    }
}

@available(macOS 14, *)
struct TagChipView: View {
    let chip: TagChip
    let onRemove: () -> Void
    @Environment(\.workshopTheme) private var theme

    var body: some View {
        HStack(spacing: theme.space.s1_5) {
            Text(chip.label).font(theme.font(\.small))
            if let nested = chip.nestedLabel {
                Text(nested)
                    .font(theme.font(\.caption))
                    .foregroundStyle(theme.color(\.text300))
            }
            Button(action: onRemove) {
                Image(systemName: "xmark")
                    .font(theme.font(\.axis, weight: .bold))
                    .frame(width: theme.size.tag, height: theme.size.tag)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .workshopCursor(.pointingHand)
            .accessibilityLabel("Remove \(chip.label)")
        }
        .foregroundStyle(theme.color(\.accentText))
        .padding(.leading, theme.space.s2)
        .padding(.trailing, theme.space.s0_5)
        .frame(height: theme.size.controlXs)
        .background(theme.color(\.accentSoft))
    }
}
