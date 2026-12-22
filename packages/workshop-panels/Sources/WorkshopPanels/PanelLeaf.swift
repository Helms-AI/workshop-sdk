import SwiftUI
import UIBase
import WorkshopContracts
import WorkshopTheme
import WorkshopUI

@available(macOS 14, *)
extension PluginPanel.Light {
    /// The WorkshopUI light for a panel light.
    public var state: StatusLightState {
        switch self {
        case .ok: .ok
        case .warn: .warn
        case .fail: .fail
        case .busy: .busy
        case .live: .live
        case .neutral: .neutral
        }
    }
}

@available(macOS 14, *)
extension PluginPanel.Tone {
    /// The text colour of a panel tone.
    public func color(in theme: ThemeTokens) -> ThemeColor {
        let c = theme.colors
        switch self {
        case .primary: return c.text100
        case .secondary: return c.text200
        case .accent: return c.accentText
        case .success: return c.success
        case .warning: return c.warning
        case .danger: return c.rose
        }
    }
}

/// Renders one leaf of a host-validated Workshop panel with the shared components.
///
/// The host passes `send` and checks every event against the document before it delivers it.
/// Containers (column, row, section, slot) are laid out by the host and render nothing here.
@available(macOS 14, *)
public struct PanelLeaf: InspectableComponent {
    private let content: PluginPanel.Content
    private let send: (PluginPanel.Input) -> Void
    @Environment(\.workshopTheme) private var theme

    public init(_ content: PluginPanel.Content, send: @escaping (PluginPanel.Input) -> Void) {
        self.content = content
        self.send = send
    }

    public var componentDescriptor: ComponentDescriptor {
        ComponentDescriptor(
            id: "panel-leaf",
            name: "Panel Leaf",
            atomicLevel: .molecule,
            kind: .panel,
            properties: [
                ComponentProperty(name: "content", value: Self.contentKind(content)),
            ]
        )
    }

    public var componentBody: some View {
        switch content {
        case .label(let text, let tone):
            Text(verbatim: text)
                .font(theme.font(\.small))
                .foregroundStyle(tone.color(in: theme).color)
                .fixedSize(horizontal: false, vertical: true)
        case .badge(let text, let tone):
            Tag(text, tone: PanelLeaf.tagTone(tone))
        case .button(let title):
            Button { send(.press) } label: { Text(verbatim: title) }
                .buttonStyle(.workshop(.default, size: .small))
        case .toggle(let title, let on):
            Toggle(isOn: Binding(get: { on }, set: { send(.change($0)) })) { Text(verbatim: title) }
                .toggleStyle(.checkboxControl)
                .font(theme.font(\.small))
                .foregroundStyle(theme.color(\.text100))
        case .light(let state, let word):
            StatusLight(state: state.state, word: word)
        case .choice(let prompt, let options, let action):
            PanelChoice(prompt: prompt, options: options, action: action) { send(.choose($0)) }
        case .confirm(let title, let question, let verb):
            DestructiveAction(DestructiveActionText(trigger: title, question: question, confirm: verb)) { send(.press) }
        case .search(let prompt, let query, let options, let action):
            PanelSearch(prompt: prompt, query: query, options: options, action: action, send: send)
        case .person(let option):
            PanelPerson(option: option, send: send)
        case .text(let text):
            Text(verbatim: text)
                .font(theme.font(\.small))
                .foregroundStyle(theme.color(\.text100))
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
        case .column, .row, .section, .slot:
            EmptyView()
        }
    }

    static func tagTone(_ tone: PluginPanel.Tone) -> TagTone {
        switch tone {
        case .primary, .secondary: .neutral
        case .accent, .success: .accent
        case .warning: .warning
        case .danger: .danger
        }
    }

    private static func contentKind(_ content: PluginPanel.Content) -> String {
        switch content {
        case .label: "label"
        case .badge: "badge"
        case .button: "button"
        case .toggle: "toggle"
        case .light: "light"
        case .choice: "choice"
        case .confirm: "confirm"
        case .search: "search"
        case .person: "person"
        case .text: "text"
        case .column: "column"
        case .row: "row"
        case .section: "section"
        case .slot: "slot"
        }
    }
}

/// One picker and its single action. The picker's selection is view state; only the action sends.
@available(macOS 14, *)
struct PanelChoice: InspectableComponent {
    let prompt: String
    let options: [PluginPanel.Option]
    let action: String
    let choose: (String) -> Void
    @Environment(\.workshopTheme) private var theme
    @State private var selection: String?

    var componentDescriptor: ComponentDescriptor {
        ComponentDescriptor(
            id: "panel-choice",
            name: "Panel Choice",
            atomicLevel: .molecule,
            kind: .control,
            properties: [
                ComponentProperty(name: "prompt", value: prompt),
                ComponentProperty(name: "options", value: "\(options.count)"),
                ComponentProperty(name: "action", value: action),
            ]
        )
    }

    /// The option the action sends: the person's pick while it is still offered, otherwise the first option.
    static func current(_ selection: String?, in options: [PluginPanel.Option]) -> PluginPanel.Option? {
        selection.flatMap { id in options.first { $0.id == id } } ?? options.first
    }

    /// The picker row text. The detail is shown beside the label, never in place of it.
    static func title(_ option: PluginPanel.Option) -> String {
        option.detail.map { option.label + " · " + $0 } ?? option.label
    }

    var componentBody: some View {
        let current = Self.current(selection, in: options)
        HStack(spacing: theme.space.s2) {
            Select(
                prompt,
                selection: Binding(get: { current?.id ?? "" }, set: { selection = $0 }),
                options: options.map { SelectOption($0.id, title: Self.title($0)) }
            )
            Button { if let current { choose(current.id) } } label: { Text(verbatim: action) }
                .buttonStyle(.workshop(.primary, size: .small))
                .disabled(current == nil)
        }
    }
}
