import Foundation

/// Data only. Identity, event dispatch, theme, layout bounds and consent belong to the host.
///
/// Compatibility: `ade/panel@0.2` adds the warning and danger tones, a status light with its word, a choice with
/// one action, and a confirmed action. It is additive. A document that uses none of them keeps the
/// `ade/panel@0.1` contract and its exact bytes, so 0.1 listings, digests and renderers are unchanged.
/// A 0.1 document that names a 0.2 node is invalid. Marketplace listings still declare `contractID`.
///
/// `ade/panel@0.3` adds a search field with bounded suggestions, a person row, and optional status and card data on
/// an option. The host shows a card when a suggestion or person is hovered or keyboard-focused, collects a contact's
/// subject and body in place, and debounces typing. Each document carries the lowest contract its tree needs, so
/// 0.1 and 0.2 documents keep their exact bytes. A document labelled below what its tree needs is invalid.
///
/// `ade/panel@0.4` adds plain text of up to `textLimit` characters that may hold line breaks. The host shows it
/// verbatim, never as markup.
public struct PluginPanel: Codable, Equatable, Sendable {
    public static let contractID = "ade/panel@0.1"
    /// The 0.2 contract. Documents only carry it when they use a 0.2 node or tone and nothing newer.
    public static let currentID = "ade/panel@0.2"
    /// The 0.3 contract; `textID` is newer. Documents only carry it when they use a 0.3 node or option field.
    public static let latestID = "ade/panel@0.3"
    /// The 0.4 contract. Documents only carry it when they use a text node.
    public static let textID = "ade/panel@0.4"
    public static let supported: Set<String> = [contractID, currentID, latestID, textID]
    /// The most characters a text node may hold. It may use at most four UTF-8 bytes for each of them.
    public static let textLimit = 4000
    /// The most characters a search query may hold.
    public static let queryLimit = 64
    /// The most characters a contact subject may hold.
    public static let subjectLimit = 120
    /// The most characters a contact body may hold.
    public static let bodyLimit = 4000
    public enum Tone: String, Codable, Sendable { case primary, secondary, accent, success, warning, danger }
    /// The state a light shows. A light always carries its word.
    public enum Light: String, Codable, Sendable, CaseIterable { case ok, warn, fail, busy, live, neutral }
    /// 0.3: a light and the word that says it, where a whole node would be too much.
    public struct Indicator: Codable, Equatable, Sendable {
        public let light: Light
        public let word: String
        public init(_ light: Light, _ word: String) {
            self.light = light
            self.word = word
        }
    }
    /// 0.3: a way to reach the person an option names. The host collects the subject and body in place.
    public enum Contact: String, Codable, Sendable, CaseIterable { case message, mention }
    /// 0.3: what the host shows above an option while it is hovered or keyboard-focused.
    public struct Card: Codable, Equatable, Sendable {
        /// One small line on the card, such as an agent and its activity.
        public struct Row: Codable, Equatable, Sendable, Identifiable {
            public let id: String
            public let label: String
            public let status: Indicator?
            public init(id: String, label: String, status: Indicator? = nil) {
                self.id = id
                self.label = label
                self.status = status
            }
        }
        /// The most rows one card may carry.
        public static let rowLimit = 8
        public let handle: String?
        public let rows: [Row]
        /// The contacts the person may start from this card. Each sends `.contact` with the option's id.
        public let contacts: [Contact]
        public init(handle: String? = nil, rows: [Row] = [], contacts: [Contact] = []) {
            self.handle = handle
            self.rows = rows
            self.contacts = contacts
        }
    }
    /// One choice the person may pick. The id is what the event carries, never the label.
    public struct Option: Codable, Equatable, Sendable, Identifiable {
        public let id: String
        public let label: String
        public let detail: String?
        /// 0.3: a light beside the option, with its word.
        public let status: Indicator?
        /// 0.3: the card the host shows while the option is hovered or focused.
        public let card: Card?
        public init(id: String, label: String, detail: String? = nil, status: Indicator? = nil, card: Card? = nil) {
            self.id = id
            self.label = label
            self.detail = detail
            self.status = status
            self.card = card
        }
    }
    public enum Content: Codable, Equatable, Sendable {
        case column, row, section(String)
        case label(String,Tone), badge(String,Tone)
        case button(String), toggle(String,Bool)
        case slot
        /// 0.2: a light and its word.
        case light(Light,String)
        /// 0.2: a picker and one action button. Pressing the action sends `.choose(optionID)`.
        case choice(prompt: String, options: [Option], action: String)
        /// 0.2: a destructive action. The host asks `question` in place and sends `.press` only after confirmation.
        case confirm(String, question: String, verb: String)
        /// 0.3: a search field and up to 24 suggestions. The host debounces typing and sends `.query(text)`.
        /// Enter or the action on a suggestion sends `.choose(optionID)`; a card contact sends `.contact`.
        case search(prompt: String, query: String, options: [Option], action: String)
        /// 0.3: one person on one row. Its status and card contacts work as they do on a suggestion.
        case person(Option)
        /// 0.4: plain text with line breaks, at most `textLimit` characters. It takes no input.
        case text(String)
    }
    public struct Node: Codable, Equatable, Identifiable, Sendable {
        public let id: String
        public let content: Content
        public let children: [Node]
        public init(_ id: String, _ content: Content, children: [Node] = []) {
            self.id = id
            self.content = content
            self.children = children
        }
    }
    public enum Input: Codable, Equatable, Sendable {
        case press, change(Bool), choose(String)
        /// 0.3: the text in a search field, at most `queryLimit` characters. Empty clears the search.
        case query(String)
        /// 0.3: a contact the person wrote for the option with this id.
        case contact(option: String, kind: Contact, subject: String, body: String)
    }
    public struct Event: Codable, Equatable, Sendable {
        public let control: String
        public let revision: Int
        public let input: Input
        public init(control: String, revision: Int, input: Input) {
            self.control = control
            self.revision = revision
            self.input = input
        }
    }
    public let contract: String
    public let revision: Int
    public let root: Node
    public init(revision: Int, root: Node) {
        contract = Self.contracts[Self.level(root) - 1]
        self.revision = revision
        self.root = root
    }

    /// Contract identifiers by level, oldest first.
    static let contracts = [contractID, currentID, latestID, textID]

    /// The lowest contract level a tree needs: 1 for 0.1, 2 for 0.2, 3 for 0.3 and 4 for 0.4.
    static func level(_ node: Node) -> Int {
        let own: Int
        switch node.content {
        case .text: own = 4
        case .search, .person: own = 3
        case .choice(_, let options, _): own = options.contains { $0.status != nil || $0.card != nil } ? 3 : 2
        case .light, .confirm: own = 2
        case .label(_, let tone), .badge(_, let tone): own = tone == .warning || tone == .danger ? 2 : 1
        default: own = 1
        }
        return node.children.reduce(own) { max($0, level($1)) }
    }

    /// Whether `text` is printable: no control or bidirectional override characters, except newlines when allowed.
    static func printable(_ text: String, newlines: Bool = false) -> Bool {
        !text.unicodeScalars.contains {
            $0.properties.isBidiControl || (CharacterSet.controlCharacters.contains($0) && !(newlines && $0 == "\n"))
        }
    }

    /// Whether a search query may be sent: empty, or printable and at most `queryLimit` characters.
    public static func acceptsQuery(_ query: String) -> Bool {
        query.count <= queryLimit && printable(query)
    }

    /// Whether a text node may show `text`: not blank, printable apart from line breaks, and inside its limits.
    public static func acceptsText(_ text: String) -> Bool {
        text.utf8.count <= textLimit * 4 && text.count <= textLimit && printable(text, newlines: true) &&
            !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    /// Whether a contact's subject and body may be sent: both present, printable and inside their limits.
    public static func acceptsContact(subject: String, body: String) -> Bool {
        let blank = { (text: String) in text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        return !blank(subject) && !blank(body) && subject.count <= subjectLimit && body.count <= bodyLimit &&
            printable(subject) && printable(body, newlines: true)
    }
    public var valid: Bool {
        var ids = Set<String>()
        func inspect(_ node: Node, depth: Int) -> Bool {
            guard depth <= 8, ids.count < 96, node.id.utf8.count <= 64,
                  AssistantCommands.identifier(node.id), ids.insert(node.id).inserted else { return false }
            func label(_ value: String) -> Bool {
                !value.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty && value.utf8.count <= 240 &&
                !value.unicodeScalars.contains { $0.properties.isBidiControl || CharacterSet.controlCharacters.contains($0) }
            }
            func key(_ value: String) -> Bool { !value.isEmpty && value.utf8.count <= 240 }
            func status(_ value: Indicator?) -> Bool { value.map { label($0.word) } ?? true }
            func card(_ value: Card) -> Bool {
                (value.handle.map(label) ?? true) && value.rows.count <= Card.rowLimit &&
                    Set(value.rows.map(\.id)).count == value.rows.count &&
                    value.rows.allSatisfy { key($0.id) && label($0.label) && status($0.status) } &&
                    Set(value.contacts).count == value.contacts.count
            }
            func option(_ value: Option) -> Bool {
                key(value.id) && label(value.label) && (value.detail.map(label) ?? true) && status(value.status) &&
                    (value.card.map(card) ?? true)
            }
            switch node.content {
            case .row, .column: break
            case .section(let text): guard label(text) else { return false }
            case .slot: return node.children.isEmpty
            case .label(let text,_), .badge(let text,_), .button(let text), .toggle(let text,_), .light(_, let text):
                return node.children.isEmpty && label(text)
            case .choice(let prompt, let options, let action):
                return node.children.isEmpty && label(prompt) && label(action) && !options.isEmpty &&
                    options.count <= 24 && Set(options.map(\.id)).count == options.count && options.allSatisfy(option)
            case .search(let prompt, let query, let options, let action):
                return node.children.isEmpty && label(prompt) && label(action) && Self.acceptsQuery(query) &&
                    options.count <= 24 && Set(options.map(\.id)).count == options.count && options.allSatisfy(option)
            case .person(let person):
                return node.children.isEmpty && option(person)
            case .text(let text):
                return node.children.isEmpty && Self.acceptsText(text)
            case .confirm(let title, let question, let verb):
                return node.children.isEmpty && label(title) && label(question) && label(verb)
            }
            return !node.children.isEmpty && node.children.count <= 24 &&
                node.children.allSatisfy { inspect($0,depth:depth+1) }
        }
        guard let declared = Self.contracts.firstIndex(of: contract), declared + 1 >= Self.level(root) else {
            return false
        }
        return revision >= 0 && inspect(root,depth:0)
    }
    public func accepts(_ event: Event) -> Bool {
        guard valid, event.revision == revision else { return false }
        func matches(_ node: Node) -> Bool {
            if node.id != event.control { return node.children.contains(where:matches) }
            switch (node.content,event.input) {
            case (.button,.press), (.confirm,.press): return true
            case (.toggle(_,let old),.change(let new)): return old != new
            case (.choice(_, let options, _),.choose(let id)), (.search(_, _, let options, _),.choose(let id)):
                return options.contains { $0.id == id }
            case (.search,.query(let query)): return Self.acceptsQuery(query)
            case (.search(_, _, let options, _),.contact(let id, let kind, let subject, let body)):
                return options.contains { $0.id == id && $0.card?.contacts.contains(kind) == true } &&
                    Self.acceptsContact(subject: subject, body: body)
            case (.person(let person),.contact(let id, let kind, let subject, let body)):
                return person.id == id && person.card?.contacts.contains(kind) == true &&
                    Self.acceptsContact(subject: subject, body: body)
            default: return false
            }
        }
        return matches(root)
    }
    public func offers(slot: String) -> Bool {
        func contains(_ node: Node) -> Bool {
            (node.id == slot && node.content == .slot) || node.children.contains(where:contains)
        }
        return valid && contains(root)
    }
}
