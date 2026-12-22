import WorkshopContracts

/// SDK factories shared by every author. No arbitrary view or executable callback crosses the SPI.
public enum Panel {
    public static let descriptor = ProviderDescriptor(id:"helms.ade-kit",contract:PluginPanel.contractID,version:WorkshopSDKRelease.version,features:["compose"])
    public typealias Node = PluginPanel.Node
    public typealias Tone = PluginPanel.Tone
    public static func column(_ id: String, _ children: [Node]) -> Node { Node(id,.column,children:children) }
    public static func row(_ id: String, _ children: [Node]) -> Node { Node(id,.row,children:children) }
    public static func section(_ id: String, _ title: String, _ children: [Node]) -> Node {
        Node(id,.section(title),children:children)
    }
    public static func label(_ id: String, _ text: String, tone: Tone = .primary) -> Node { Node(id,.label(text,tone)) }
    public static func badge(_ id: String, _ text: String, tone: Tone = .accent) -> Node { Node(id,.badge(text,tone)) }
    public static func button(_ id: String, _ title: String) -> Node { Node(id,.button(title)) }
    public static func toggle(_ id: String, _ title: String, isOn: Bool) -> Node { Node(id,.toggle(title,isOn)) }
    public static func slot(_ id: String) -> Node { Node(id,.slot) }
    public typealias Light = PluginPanel.Light
    public typealias Option = PluginPanel.Option
    /// `ade/panel@0.2`: a light and the word that says it.
    public static func light(_ id: String, _ state: Light, _ word: String) -> Node { Node(id,.light(state,word)) }
    /// `ade/panel@0.2`: one picker and one action. The event carries the chosen option's id.
    public static func choice(_ id: String, prompt: String, options: [Option], action: String) -> Node {
        Node(id,.choice(prompt:prompt,options:options,action:action))
    }
    /// `ade/panel@0.2`: a destructive action the host confirms in place before it sends the press.
    public static func confirm(_ id: String, _ title: String, question: String, verb: String) -> Node {
        Node(id,.confirm(title,question:question,verb:verb))
    }
    public typealias Indicator = PluginPanel.Indicator
    public typealias Card = PluginPanel.Card
    /// `ade/panel@0.3`: a search field with bounded suggestions. The host debounces typing into `.query` events.
    public static func search(_ id: String, prompt: String, query: String, options: [Option], action: String) -> Node {
        Node(id,.search(prompt:prompt,query:query,options:options,action:action))
    }
    /// `ade/panel@0.3`: one person on one row, with an optional light, word and contact card.
    public static func person(_ id: String, _ option: Option) -> Node { Node(id,.person(option)) }
    /// `ade/panel@0.4`: plain text with line breaks, up to `PluginPanel.textLimit` characters.
    public static func text(_ id: String, _ text: String) -> Node { Node(id,.text(text)) }
    public static func build(revision: Int, root: Node) throws -> PluginPanel {
        let panel = PluginPanel(revision:revision,root:root)
        guard panel.valid else { throw BindingIssue.incompatible }
        return panel
    }
}
