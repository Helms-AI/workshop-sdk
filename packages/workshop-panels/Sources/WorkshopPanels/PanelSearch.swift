import SwiftUI
import UIBase
import WorkshopContracts
import WorkshopTheme
import WorkshopUI

/// The contact a person is writing from a card. View state only: nothing is sent until Send.
struct PanelContactDraft: Equatable, Sendable {
    let option: String
    let kind: PluginPanel.Contact
    var subject = ""
    var body = ""

    /// Whether the panel contract would accept this draft.
    var ready: Bool { PluginPanel.acceptsContact(subject: subject, body: body) }

    var guidance: String? {
        guard !ready else { return nil }
        if subject.count > PluginPanel.subjectLimit {
            return "Limit the subject to \(PluginPanel.subjectLimit) characters."
        }
        if body.count > PluginPanel.bodyLimit {
            return "Limit the message to \(PluginPanel.bodyLimit) characters."
        }
        if subject.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
            body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return "Enter a subject and a message."
        }
        return "Use printable text and a single-line subject."
    }

    /// The event input for a ready draft, or nil while it is incomplete.
    var input: PluginPanel.Input? {
        ready ? .contact(option: option, kind: kind, subject: subject, body: body) : nil
    }
}

extension Binding where Value == PanelContactDraft? {
    /// SwiftUI may read a field as its form disappears. Keep that read local to
    /// the outgoing draft and discard late edits after cancellation or replacement.
    @MainActor
    func contactDraft(for option: String) -> Binding<PanelContactDraft>? {
        guard let original = wrappedValue, original.option == option else { return nil }
        return Binding<PanelContactDraft>(
            get: {
                guard let live = wrappedValue, live.option == option, live.kind == original.kind else {
                    return original
                }
                return live
            },
            set: { edited in
                guard let live = wrappedValue, live.option == option, live.kind == original.kind else { return }
                wrappedValue = edited
            }
        )
    }
}

/// Words and small rules shared by the search field, the person row and the card.
@available(macOS 14, *)
enum PanelContactText {
    /// The button that opens a contact form.
    static func verb(_ kind: PluginPanel.Contact) -> String {
        switch kind {
        case .message: "Message"
        case .mention: "Mention in room"
        }
    }

    /// The form's heading.
    static func title(_ kind: PluginPanel.Contact, name: String) -> String {
        switch kind {
        case .message: "Message \(name)"
        case .mention: "Mention \(name) in the room"
        }
    }

    /// The form's send button.
    static func send(_ kind: PluginPanel.Contact) -> String {
        switch kind {
        case .message: "Send"
        case .mention: "Post"
        }
    }

    /// Two letters for an avatar tile: the first letters of two words, or the first two letters of one.
    static func initials(_ name: String) -> String {
        let words = name.split(whereSeparator: { $0.isWhitespace || $0 == "-" || $0 == "_" || $0 == "." })
        let letters = words.count > 1 ? words.prefix(2).compactMap(\.first).map(String.init).joined()
            : String(words.first?.prefix(2) ?? "")
        return letters.isEmpty ? "?" : letters.uppercased()
    }

    /// The highlight after an arrow key: down from nothing picks the first, and it stops at either end.
    static func move(_ current: String?, by step: Int, in options: [PluginPanel.Option]) -> String? {
        guard !options.isEmpty else { return nil }
        guard let current, let index = options.firstIndex(where: { $0.id == current }) else {
            return step < 0 ? options.last?.id : options.first?.id
        }
        return options[min(max(index + step, 0), options.count - 1)].id
    }

    /// The query to send for what is typed: trimmed, or nil when it matches what is shown or the contract refuses it.
    static func query(_ text: String, shown: String) -> String? {
        let query = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return query == shown || !PluginPanel.acceptsQuery(query) ? nil : query
    }

    /// The text kept in the field: never longer than the contract allows.
    static func clamp(_ text: String) -> String { String(text.prefix(PluginPanel.queryLimit)) }

    /// How long typing must pause before the field sends its query.
    static let debounce: Duration = .milliseconds(250)
}

/// A single-line text input drawn with the atom layer's border and hint.
@available(macOS 14, *)
struct PanelTextInput: InspectableComponent {
    let placeholder: String
    @Binding var text: String
    var axis: Axis = .horizontal
    @Environment(\.workshopTheme) private var theme

    var componentDescriptor: ComponentDescriptor {
        ComponentDescriptor(
            id: "panel-text-input",
            name: "Panel Text Input",
            atomicLevel: .atom,
            kind: .control,
            properties: [
                ComponentProperty(name: "placeholder", value: placeholder),
                ComponentProperty(name: "axis", value: axis == .vertical ? "vertical" : "horizontal"),
            ]
        )
    }

    var componentBody: some View {
        // AppKit ignores a styled prompt, so the hint is drawn in text-300 behind an empty prompt.
        TextField(text: $text, prompt: Text(verbatim: ""), axis: axis) { Text(verbatim: placeholder) }
            .textFieldStyle(.plain)
            .font(theme.font(\.small))
            .foregroundStyle(theme.color(\.text100))
            .lineLimit(axis == .vertical ? 3 : 1, reservesSpace: axis == .vertical)
            .padding(.horizontal, theme.space.s2)
            .padding(.vertical, theme.space.s1)
            .frame(minHeight: theme.size.controlSm)
            .overlay(alignment: axis == .vertical ? .topLeading : .leading) {
                if text.isEmpty {
                    Text(verbatim: placeholder)
                        .font(theme.font(\.small))
                        .foregroundStyle(theme.color(\.text300))
                        .padding(.horizontal, theme.space.s2)
                        .padding(.vertical, theme.space.s1)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            }
            .background(theme.color(\.bg100))
            .surfaceBorder(theme.colors.line300)
            .accessibilityLabel(placeholder)
    }
}

/// The subject and body of one contact, with Cancel and one accent action.
@available(macOS 14, *)
struct PanelContactForm: InspectableComponent {
    let name: String
    @Binding var draft: PanelContactDraft
    let send: (PluginPanel.Input) -> Void
    let cancel: () -> Void
    @Environment(\.workshopTheme) private var theme

    var componentDescriptor: ComponentDescriptor {
        ComponentDescriptor(
            id: "panel-contact-form",
            name: "Panel Contact Form",
            atomicLevel: .molecule,
            kind: .panel,
            properties: [
                ComponentProperty(name: "name", value: name),
                ComponentProperty(name: "ready", value: draft.ready ? "true" : "false"),
            ] + (draft.guidance.map { [ComponentProperty(name: "guidance", value: $0)] } ?? [])
        )
    }

    var componentBody: some View {
        VStack(alignment: .leading, spacing: theme.space.s1_5) {
            Text(verbatim: PanelContactText.title(draft.kind, name: name))
                .font(theme.font(\.small, weight: .semibold))
                .foregroundStyle(theme.color(\.text100))
                .accessibilityAddTraits(.isHeader)
            FormField(label: "Subject", isRequired: true) {
                PanelTextInput(placeholder: "Topic", text: $draft.subject)
            }
            FormField(label: "Message", isRequired: true, hint: draft.guidance) {
                PanelTextInput(placeholder: "Write a message…", text: $draft.body, axis: .vertical)
            }
            HStack(spacing: theme.space.s1_5) {
                Spacer(minLength: 0)
                Button("Cancel", action: cancel)
                    .buttonStyle(.workshop(.quiet, size: .small))
                    .keyboardShortcut(.cancelAction)
                Button { if let input = draft.input { send(input) } } label: {
                    Text(verbatim: PanelContactText.send(draft.kind))
                }
                .buttonStyle(.workshop(.primary, size: .small))
                .disabled(!draft.ready)
            }
        }
    }
}

/// Inline details and contact actions for the active suggestion.
@available(macOS 14, *)
struct PanelCard: InspectableComponent {
    let option: PluginPanel.Option
    /// The search's action, such as Invite. Nil on a person row.
    let action: String?
    @Binding var draft: PanelContactDraft?
    let send: (PluginPanel.Input) -> Void
    @Environment(\.workshopTheme) private var theme

    var componentDescriptor: ComponentDescriptor {
        ComponentDescriptor(
            id: "panel-card",
            name: "Panel Card",
            atomicLevel: .molecule,
            kind: .panel,
            properties: [
                ComponentProperty(name: "option", value: option.id),
                ComponentProperty(name: "hasAction", value: action == nil ? "false" : "true"),
            ]
        )
    }

    var componentBody: some View {
        let card = option.card ?? PluginPanel.Card()
        VStack(alignment: .leading, spacing: theme.space.s2) {
            HStack(spacing: theme.space.s2) {
                AvatarTile(kind: .operator) { Text(verbatim: PanelContactText.initials(option.label)) }
                VStack(alignment: .leading, spacing: 0) {
                    Text(verbatim: option.label)
                        .font(theme.font(\.small, weight: .semibold))
                        .foregroundStyle(theme.color(\.text100))
                        .lineLimit(1)
                    if let handle = card.handle {
                        Text(verbatim: handle)
                            .font(theme.monospaced(\.label))
                            .foregroundStyle(theme.color(\.text300))
                            .lineLimit(1)
                    }
                }
                Spacer(minLength: theme.space.s1)
                if let status = option.status { StatusLight(state: status.light.state, word: status.word) }
            }
            ForEach(card.rows) { row in
                HStack(spacing: theme.space.s2) {
                    Text(verbatim: row.label)
                        .font(theme.font(\.small))
                        .foregroundStyle(theme.color(\.text200))
                        .lineLimit(1)
                    Spacer(minLength: theme.space.s1)
                    if let status = row.status { StatusLight(state: status.light.state, word: status.word) }
                }
                .padding(.leading, theme.space.s4)
            }
            if let current = $draft.contactDraft(for: option.id) {
                PanelContactForm(name: option.label, draft: current, send: { input in
                    send(input)
                    draft = nil
                }, cancel: { draft = nil })
            } else if !card.contacts.isEmpty || action != nil {
                FlowLayout(spacing: theme.space.s1_5) {
                    ForEach(card.contacts, id: \.self) { kind in
                        Button { draft = PanelContactDraft(option: option.id, kind: kind) } label: {
                            Text(verbatim: PanelContactText.verb(kind))
                        }
                        .buttonStyle(.workshop(.default, size: .small))
                    }
                    if let action {
                        Button { send(.choose(option.id)) } label: { Text(verbatim: action) }
                            .buttonStyle(.workshop(.primary, size: .small))
                    }
                }
            }
        }
        .padding(theme.space.s3)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(theme.color(\.bg200))
        .surfaceBorder(theme.colors.line300)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(option.label)
    }
}

/// Which suggestion is highlighted, hovered or being written to. View state only: none of it sends an event.
struct PanelSearchFocus: Equatable, Sendable {
    var highlight: String?
    var hovered: String?
    var cardOwner: String?
    var draft: PanelContactDraft?

    /// The suggestion whose card shows: an open form first, then the pointer, then the keyboard highlight.
    func active(in options: [PluginPanel.Option]) -> String? {
        [draft?.option, hovered, cardOwner, highlight].compactMap { $0 }.first { id in options.contains { $0.id == id } }
    }

    /// Moves the keyboard highlight one step.
    mutating func arrow(_ step: Int, in options: [PluginPanel.Option]) {
        highlight = PanelContactText.move(highlight, by: step, in: options)
    }

    /// Clears the highlight and any open form. Returns false when there was nothing to clear.
    mutating func escape() -> Bool {
        guard highlight != nil || draft != nil else { return false }
        highlight = nil
        draft = nil
        return true
    }

    /// What Enter sends: the highlighted suggestion while it is still offered.
    func submit(in options: [PluginPanel.Option]) -> PluginPanel.Input? {
        highlight.flatMap { id in options.contains { $0.id == id } ? .choose(id) : nil }
    }

    /// The pointer entered or left a suggestion row.
    mutating func row(_ id: String, inside: Bool) {
        if inside { hovered = id } else if hovered == id, cardOwner != id { hovered = nil }
    }

    /// The pointer entered or left the card of a suggestion.
    mutating func card(_ id: String, inside: Bool) {
        cardOwner = inside ? id : nil
        if inside { hovered = id }
    }

    /// Opens the contact form for a suggestion.
    mutating func open(_ id: String, _ kind: PluginPanel.Contact) {
        draft = PanelContactDraft(option: id, kind: kind)
    }
}

/// `ade/panel@0.3` search with bounded suggestions and an inline card for the active suggestion.
///
/// Typing is debounced before `.query` is sent. Arrow keys move the highlight, Enter sends `.choose`, Escape
/// clears it. Highlight, hover, the card and an open contact form are view state and never send events.
@available(macOS 14, *)
struct PanelSearch: InspectableComponent {
    let prompt: String
    let query: String
    let options: [PluginPanel.Option]
    let action: String
    let send: (PluginPanel.Input) -> Void
    @Environment(\.workshopTheme) private var theme
    @State private var text: String
    @State private var focus = PanelSearchFocus()

    init(prompt: String, query: String, options: [PluginPanel.Option], action: String,
         send: @escaping (PluginPanel.Input) -> Void) {
        self.prompt = prompt
        self.query = query
        self.options = options
        self.action = action
        self.send = send
        _text = State(initialValue: query)
    }

    var componentDescriptor: ComponentDescriptor {
        ComponentDescriptor(
            id: "panel-search",
            name: "Panel Search",
            atomicLevel: .molecule,
            kind: .panel,
            properties: [
                ComponentProperty(name: "prompt", value: prompt),
                ComponentProperty(name: "options", value: "\(options.count)"),
                ComponentProperty(name: "action", value: action),
            ]
        )
    }

    var componentBody: some View {
        let active = focus.active(in: options)
        VStack(alignment: .leading, spacing: theme.space.s1) {
            Text(verbatim: prompt)
                .font(theme.font(\.caption, weight: .medium))
                .foregroundStyle(theme.color(\.text200))
            PanelTextInput(placeholder: "Search…", text: Binding(get: { text }, set: { text = PanelContactText.clamp($0) }))
                .onKeyPress(.downArrow) { focus.arrow(1, in: options); return .handled }
                .onKeyPress(.upArrow) { focus.arrow(-1, in: options); return .handled }
                .onKeyPress(.escape) { focus.escape() ? .handled : .ignored }
                .onSubmit { if let input = focus.submit(in: options) { send(input) } }
                .task(id: text) {
                    guard let next = PanelContactText.query(text, shown: query) else { return }
                    try? await Task.sleep(for: PanelContactText.debounce)
                    guard !Task.isCancelled else { return }
                    send(.query(next))
                }
            if options.isEmpty {
                Text(verbatim: query.isEmpty ? "No suggestions." : "No matches.")
                    .font(theme.font(\.small))
                    .foregroundStyle(theme.color(\.text200))
            }
            ForEach(options) { option in
                row(option, active: active == option.id)
            }
        }
    }

    @ViewBuilder private func row(_ option: PluginPanel.Option, active: Bool) -> some View {
        SelectableRow(isSelected: focus.highlight == option.id, accessibilityName: option.label,
                             action: { focus.highlight = option.id }) {
            Text(verbatim: option.label).lineLimit(1)
            if let detail = option.detail {
                Text(verbatim: detail)
                    .font(theme.font(\.small))
                    .foregroundStyle(theme.color(\.text300))
                    .lineLimit(1)
            }
            Spacer(minLength: theme.space.s1)
            if let status = option.status { StatusLight(state: status.light.state, word: status.word) }
        }
        .onHover { inside in
            guard !inside else { return focus.row(option.id, inside: true) }
            Task { @MainActor in
                // Leave a moment to reach the card before it closes.
                try? await Task.sleep(for: PanelContactText.debounce)
                focus.row(option.id, inside: false)
            }
        }
        .accessibilityActions {
            Button(action) { send(.choose(option.id)) }
            ForEach(option.card?.contacts ?? [], id: \.self) { kind in
                Button(PanelContactText.verb(kind)) { focus.open(option.id, kind) }
            }
        }
        if active {
            PanelCard(option: option, action: action, draft: $focus.draft, send: send)
                .onHover { focus.card(option.id, inside: $0) }
        }
    }
}

/// `ade/panel@0.3` person: a name, its detail and light, with contact buttons on hover or keyboard focus.
@available(macOS 14, *)
struct PanelPerson: InspectableComponent {
    let option: PluginPanel.Option
    let send: (PluginPanel.Input) -> Void
    @Environment(\.workshopTheme) private var theme
    @State private var over = false
    @State private var draft: PanelContactDraft?
    @FocusState private var focused: PluginPanel.Contact?

    var componentDescriptor: ComponentDescriptor {
        ComponentDescriptor(
            id: "panel-person",
            name: "Panel Person",
            atomicLevel: .molecule,
            kind: .panel,
            properties: [
                ComponentProperty(name: "option", value: option.id),
                ComponentProperty(name: "label", value: option.label),
            ]
        )
    }

    var componentBody: some View {
        let contacts = option.card?.contacts ?? []
        VStack(alignment: .leading, spacing: theme.space.s1) {
            HStack(spacing: theme.space.s2) {
                Text(verbatim: option.label)
                    .font(theme.font(\.small))
                    .foregroundStyle(theme.color(\.text100))
                    .lineLimit(1)
                if let detail = option.detail {
                    Text(verbatim: detail)
                        .font(theme.font(\.small))
                        .foregroundStyle(theme.color(\.text300))
                        .lineLimit(1)
                }
                Spacer(minLength: theme.space.s1)
                ForEach(contacts, id: \.self) { kind in
                    Button { draft = PanelContactDraft(option: option.id, kind: kind) } label: {
                        Text(verbatim: kind == .message ? "Message" : "Mention")
                    }
                    .buttonStyle(.workshop(.quiet, size: .small))
                    .focused($focused, equals: kind)
                    .opacity(over || focused != nil ? 1 : 0)
                    .accessibilityLabel(PanelContactText.title(kind, name: option.label))
                }
                if let status = option.status { StatusLight(state: status.light.state, word: status.word) }
            }
            .frame(minHeight: theme.size.row)
            .contentShape(Rectangle())
            .onHover { over = $0 }
            if let current = $draft.contactDraft(for: option.id) {
                PanelContactForm(name: option.label, draft: current, send: { input in
                    send(input)
                    draft = nil
                }, cancel: { draft = nil })
                .padding(theme.space.s2)
                .background(theme.color(\.bg200))
                .surfaceBorder(theme.colors.line200)
            }
        }
    }
}
