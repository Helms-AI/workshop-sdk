import AppKit
import SwiftUI
import Testing
import UIBase
import WorkshopContracts
@testable import WorkshopPanels
import WorkshopTheme
import WorkshopUI

/// `ade/panel@0.2` stays additive: 0.1 documents keep their contract and bytes, new nodes render in every theme.
struct PanelContractTests {
    typealias Node = PluginPanel.Node
    let options = [PluginPanel.Option(id: "guest", label: "Guest", detail: "Operator")]

    /// JSON with plain slashes, so a test can rewrite the contract string in place.
    static func wire(_ panel: PluginPanel) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .withoutEscapingSlashes
        return try encoder.encode(panel)
    }

    static func relabel(_ panel: PluginPanel, as contract: String) throws -> PluginPanel {
        let data = try wire(panel).replacing(Data(panel.contract.utf8), with: Data(contract.utf8))
        return try JSONDecoder().decode(PluginPanel.self, from: data)
    }

    @Test func oldDocumentsKeepTheirContractAndBytes() throws {
        let old = PluginPanel(revision: 1, root: Node("root", .section("Room"), children: [
            Node("name", .label("Alex", .primary)), Node("go", .button("Join"))]))
        #expect(old.contract == PluginPanel.contractID && old.valid)
        let wire = try Self.wire(old)
        #expect(try JSONDecoder().decode(PluginPanel.self, from: wire) == old)
        #expect(String(decoding: wire, as: UTF8.self).contains("ade/panel@0.1"))
        #expect(try Self.relabel(old, as: PluginPanel.currentID).valid, "A 0.2 renderer reads 0.1 nodes")
    }

    @Test func newNodesRequireTheNewContract() throws {
        let nodes: [PluginPanel.Content] = [.light(.ok, "Joined"), .label("Careful", .warning), .badge("Error", .danger),
                                            .choice(prompt: "Invite", options: options, action: "Invite"),
                                            .confirm("Sign out…", question: "Sign out?", verb: "Sign out")]
        for content in nodes {
            let panel = PluginPanel(revision: 2, root: Node("root", .column, children: [Node("leaf", content)]))
            #expect(panel.contract == PluginPanel.currentID && panel.valid)
            let forged = try Self.relabel(panel, as: PluginPanel.contractID)
            #expect(forged.contract == PluginPanel.contractID && !forged.valid, "A 0.1 document must not carry a 0.2 node")
        }
        let unknown = try Self.relabel(PluginPanel(revision: 2, root: Node("x", .light(.ok, "ok"))), as: "ade/panel@9.0")
        #expect(unknown.contract == "ade/panel@9.0" && !unknown.valid)
    }

    @Test func choicesAndConfirmationsAcceptOnlyTheirOwnInput() {
        let root = Node("root", .column, children: [
            Node("invite", .choice(prompt: "Invite", options: options, action: "Invite")),
            Node("out", .confirm("Sign out…", question: "Sign out?", verb: "Sign out"))])
        let panel = PluginPanel(revision: 4, root: root)
        #expect(panel.accepts(.init(control: "invite", revision: 4, input: .choose("guest"))))
        #expect(!panel.accepts(.init(control: "invite", revision: 4, input: .choose("nobody"))))
        #expect(!panel.accepts(.init(control: "invite", revision: 4, input: .press)))
        #expect(panel.accepts(.init(control: "out", revision: 4, input: .press)))
        #expect(!panel.accepts(.init(control: "out", revision: 3, input: .press)))
        let duplicate = PluginPanel(revision: 1, root: Node("c", .choice(prompt: "Pick", options: options + options,
                                                                          action: "Go")))
        let empty = PluginPanel(revision: 1, root: Node("c", .choice(prompt: "Pick", options: [], action: "Go")))
        let blank = PluginPanel(revision: 1, root: Node("c", .confirm(" ", question: "Q?", verb: "Go")))
        #expect(!duplicate.valid && !empty.valid && !blank.valid)
    }
}

/// `ade/panel@0.4`: longer plain text with line breaks. Older documents keep their contract and bytes.
struct PanelTextContractTests {
    typealias Node = PluginPanel.Node

    private func panel(_ text: String) -> PluginPanel {
        PluginPanel(revision: 1, root: Node("root", .column, children: [Node("body", .text(text))]))
    }

    @Test func textRequiresItsOwnContract() throws {
        let panel = panel("First line\nSecond line")
        #expect(panel.contract == "ade/panel@0.4" && panel.valid)
        for old in ["ade/panel@0.1", "ade/panel@0.2", "ade/panel@0.3"] {
            #expect(try !PanelContractTests.relabel(panel, as: old).valid, "\(old) must not carry a text node")
        }
    }

    @Test func textUsesTheSameWireShapeAsALabel() throws {
        let wire = Data(#"{"contract":"ade/panel@0.4","revision":1,"root":{"id":"body","content":{"text":{"_0":"One\nTwo"}},"children":[]}}"#.utf8)
        let panel = try JSONDecoder().decode(PluginPanel.self, from: wire)
        #expect(panel == PluginPanel(revision: 1, root: Node("body", .text("One\nTwo"))) && panel.valid)
    }

    @Test func textIsBoundedByCharacters() {
        #expect(panel(String(repeating: "é", count: 4000)).valid)
        #expect(!panel(String(repeating: "é", count: 4001)).valid)
        #expect(!panel("e" + String(repeating: "\u{301}", count: 20_000)).valid, "Combining marks must not hide size")
    }

    @Test(arguments: ["", " \n ", "a\tb", "a\rb", "a\u{202E}b", "a\u{200B}b", "a\u{0}b"])
    func refusesBlankControlAndInvisibleText(_ text: String) {
        #expect(!panel(text).valid)
    }

    @Test func textTakesNoInputOrChildren() {
        #expect(!panel("Read me").accepts(.init(control: "body", revision: 1, input: .press)))
        let nested = PluginPanel(revision: 1, root: Node("body", .text("Read me"), children: [Node("x", .label("x", .primary))]))
        #expect(!nested.valid)
    }
}

@MainActor
struct PanelLeafTests {
    @Test func tonesAndLightsMapToTheSharedRoles() {
        let theme = ThemeTokens.helms
        #expect(PluginPanel.Tone.danger.color(in: theme) == theme.colors.rose)
        #expect(PluginPanel.Tone.warning.color(in: theme) == theme.colors.warning)
        #expect(PluginPanel.Tone.primary.color(in: theme) == theme.colors.text100)
        #expect(PluginPanel.Tone.secondary.color(in: theme) == theme.colors.text200)
        #expect(PluginPanel.Tone.accent.color(in: theme) == theme.colors.accentText)
        #expect(PluginPanel.Tone.success.color(in: theme) == theme.colors.success)
        #expect(PluginPanel.Light.allCases.map(\.state) == [.ok, .warn, .fail, .busy, .live, .neutral])
        #expect(PanelLeaf.tagTone(.danger) == .danger && PanelLeaf.tagTone(.warning) == .warning)
        #expect(PanelLeaf.tagTone(.success) == .accent && PanelLeaf.tagTone(.secondary) == .neutral)
    }

    @Test func choiceSendsTheOfferedPick() {
        let options = [PluginPanel.Option(id: "a", label: "Ada", detail: "Operator"), .init(id: "b", label: "Bo")]
        #expect(PanelChoice.current(nil, in: options)?.id == "a")
        #expect(PanelChoice.current("b", in: options)?.id == "b")
        #expect(PanelChoice.current("gone", in: options)?.id == "a", "A withdrawn pick falls back, never sends a stale id")
        #expect(PanelChoice.current("a", in: []) == nil)
        #expect(PanelChoice.title(options[0]) == "Ada · Operator" && PanelChoice.title(options[1]) == "Bo")
    }

    @Test(arguments: ThemeTokens.all.map(\.id))
    func everyLeafRendersInEveryTheme(themeID: String) throws {
        let theme = try #require(ThemeTokens.all.first { $0.id == themeID })
        let contents: [PluginPanel.Content] = [
            .label("Alex", .danger), .badge("Agent", .warning), .button("Join"), .toggle("Only mine", true),
            .light(.live, "Joined"), .confirm("Sign out…", question: "Sign out?", verb: "Sign out"),
            .choice(prompt: "Invite", options: [.init(id: "a", label: "Ada", detail: "Operator")], action: "Invite"),
            .search(prompt: "Invite an operator", query: "ad", options: [PanelSearchContractTests.ada], action: "Invite"),
            .search(prompt: "Invite an operator", query: "zz", options: [], action: "Invite"),
            .person(PanelSearchContractTests.ada), .person(.init(id: "b", label: "Bo")),
            .text("First line\n**Not bold**")
        ]
        // Containers render nothing here: the host lays them out.
        #expect(ImageRenderer(content: PanelLeaf(.slot) { _ in }).cgImage == nil)
        for content in contents {
            let renderer = ImageRenderer(content: PanelLeaf(content) { _ in }.environment(\.workshopTheme, theme)
                .frame(width: 320))
            renderer.scale = 1
            #expect(renderer.cgImage != nil, "\(content) did not render in \(themeID)")
        }
    }
}

/// `ade/panel@0.3`: search, person and option cards are additive and validated before they reach a host.
struct PanelSearchContractTests {
    typealias Node = PluginPanel.Node
    static let card = PluginPanel.Card(handle: "ada", rows: [.init(id: "ada-bot", label: "Ada's bot",
                                                                  status: .init(.busy, "running tests"))],
                                       contacts: [.message, .mention])
    static let ada = PluginPanel.Option(id: "ada", label: "Ada", detail: "1 agent", status: .init(.ok, "active"),
                                        card: card)

    @Test func olderDocumentsKeepTheirExactBytes() throws {
        let old = PluginPanel(revision: 1, root: Node("root", .section("Room"), children: [
            Node("name", .label("Alex", .primary)),
            Node("pick", .choice(prompt: "Who", options: [.init(id: "g", label: "Guest")], action: "Invite"))]))
        let bytes = String(decoding: try PanelContractTests.wire(old), as: UTF8.self)
        #expect(old.contract == PluginPanel.currentID)
        #expect(!bytes.contains("status") && !bytes.contains("card"), "Unused 0.3 option fields stay off the wire")
        let plain = PluginPanel(revision: 1, root: Node("go", .button("Join")))
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        #expect(String(decoding: try encoder.encode(plain), as: UTF8.self) ==
                #"{"contract":"ade/panel@0.1","revision":1,"root":{"children":[],"content":{"button":{"_0":"Join"}},"id":"go"}}"#)
        let choice = PluginPanel(revision: 2, root: Node("c", .choice(prompt: "Who", options: [.init(id: "g", label: "G")],
                                                                     action: "Invite")))
        #expect(String(decoding: try encoder.encode(choice), as: UTF8.self) ==
                #"{"contract":"ade/panel@0.2","revision":2,"root":{"children":[],"content":{"choice":{"action":"Invite","options":[{"id":"g","label":"G"}],"prompt":"Who"}},"id":"c"}}"#)
    }

    @Test func newNodesAndOptionFieldsRequireTheLatestContract() throws {
        let contents: [PluginPanel.Content] = [
            .search(prompt: "Find", query: "", options: [], action: "Invite"), .person(.init(id: "p", label: "P")),
            .choice(prompt: "Who", options: [Self.ada], action: "Invite"),
            .choice(prompt: "Who", options: [.init(id: "s", label: "S", status: .init(.ok, "active"))], action: "Go")]
        for content in contents {
            let panel = PluginPanel(revision: 3, root: Node("root", .column, children: [Node("leaf", content)]))
            #expect(panel.contract == PluginPanel.latestID && panel.valid)
            #expect(try JSONDecoder().decode(PluginPanel.self, from: PanelContractTests.wire(panel)) == panel)
            for older in [PluginPanel.contractID, PluginPanel.currentID] {
                #expect(!(try PanelContractTests.relabel(panel, as: older)).valid, "\(older) must not carry 0.3 data")
            }
        }
        let newer = PluginPanel(revision: 1, root: Node("go", .button("Join")))
        #expect(try PanelContractTests.relabel(newer, as: PluginPanel.latestID).valid, "A 0.3 host reads 0.1 nodes")
    }

    @Test func rejectsMalformedSearchesPeopleAndCards() {
        func valid(_ content: PluginPanel.Content) -> Bool { PluginPanel(revision: 1, root: Node("x", content)).valid }
        let rows = (0...PluginPanel.Card.rowLimit).map { PluginPanel.Card.Row(id: "r\($0)", label: "Row") }
        let bad: [PluginPanel.Option] = [
            .init(id: "", label: "A"), .init(id: "a", label: " "), .init(id: "a", label: "A", detail: "\u{202E}x"),
            .init(id: "a", label: "A", status: .init(.ok, " ")),
            .init(id: "a", label: "A", card: .init(handle: "\n")),
            .init(id: "a", label: "A", card: .init(rows: rows)),
            .init(id: "a", label: "A", card: .init(rows: [.init(id: "r", label: "R"), .init(id: "r", label: "S")])),
            .init(id: "a", label: "A", card: .init(rows: [.init(id: "r", label: "R", status: .init(.ok, ""))])),
            .init(id: "a", label: "A", card: .init(contacts: [.message, .message]))]
        for option in bad {
            #expect(!valid(.person(option)) && !valid(.search(prompt: "P", query: "", options: [option], action: "Go")))
        }
        let many = (0...24).map { PluginPanel.Option(id: "o\($0)", label: "O") }
        #expect(!valid(.search(prompt: "P", query: "", options: many, action: "Go")))
        #expect(!valid(.search(prompt: "P", query: "", options: [Self.ada, Self.ada], action: "Go")))
        #expect(!valid(.search(prompt: " ", query: "", options: [], action: "Go")))
        #expect(!valid(.search(prompt: "P", query: String(repeating: "q", count: 65), options: [], action: "Go")))
        #expect(!PluginPanel(revision: 1, root: Node("x", .person(Self.ada), children: [Node("y", .button("B"))])).valid)
        #expect(valid(.search(prompt: "P", query: String(repeating: "q", count: 64), options: [Self.ada], action: "Go")))
    }

    @Test func searchAndPeopleAcceptOnlyOfferedInput() {
        let quiet = PluginPanel.Option(id: "bo", label: "Bo")
        let panel = PluginPanel(revision: 5, root: Node("root", .column, children: [
            Node("find", .search(prompt: "Find", query: "", options: [Self.ada, quiet], action: "Invite")),
            Node("me", .person(Self.ada)), Node("you", .person(quiet))]))
        func accepts(_ control: String, _ input: PluginPanel.Input, revision: Int = 5) -> Bool {
            panel.accepts(.init(control: control, revision: revision, input: input))
        }
        let note = PluginPanel.Input.contact(option: "ada", kind: .message, subject: "Hello", body: "Line one\nLine two")
        #expect(accepts("find", .query("ad")) && accepts("find", .query("")) && accepts("find", .choose("bo")))
        #expect(!accepts("find", .query("a\u{0007}")) && !accepts("find", .query(String(repeating: "q", count: 65))))
        #expect(!accepts("find", .choose("nobody")) && !accepts("find", .press) && !accepts("find", .query("a"), revision: 4))
        #expect(accepts("find", note) && accepts("me", note))
        #expect(!accepts("find", .contact(option: "bo", kind: .message, subject: "Hi", body: "Body")), "Bo offers no contact")
        #expect(!accepts("you", .contact(option: "bo", kind: .mention, subject: "Hi", body: "Body")))
        #expect(!accepts("me", .contact(option: "bo", kind: .message, subject: "Hi", body: "Body")), "Wrong person")
        #expect(!accepts("me", .contact(option: "ada", kind: .message, subject: " ", body: "Body")))
        #expect(!accepts("me", .contact(option: "ada", kind: .message, subject: "Hi", body: "\n")))
        #expect(!accepts("me", .contact(option: "ada", kind: .message, subject: "Hi\nthere", body: "Body")))
        #expect(!accepts("me", .contact(option: "ada", kind: .mention, subject: String(repeating: "s", count: 121),
                                        body: "Body")))
        #expect(!accepts("me", .contact(option: "ada", kind: .mention, subject: "Hi",
                                        body: String(repeating: "b", count: 4001))))
        #expect(!accepts("me", .press) && !accepts("me", .query("a")))
    }
}

@MainActor
struct PanelSearchViewTests {
    let options = [PanelSearchContractTests.ada, PluginPanel.Option(id: "bo", label: "Bo"),
                   PluginPanel.Option(id: "cy", label: "Cy")]

    @Test func arrowKeysStopAtEitherEnd() {
        #expect(PanelContactText.move(nil, by: 1, in: options) == "ada")
        #expect(PanelContactText.move(nil, by: -1, in: options) == "cy")
        #expect(PanelContactText.move("ada", by: 1, in: options) == "bo")
        #expect(PanelContactText.move("cy", by: 1, in: options) == "cy")
        #expect(PanelContactText.move("ada", by: -1, in: options) == "ada")
        #expect(PanelContactText.move("gone", by: 1, in: options) == "ada")
        #expect(PanelContactText.move("ada", by: 1, in: []) == nil)
    }

    @Test func sendsOnlyChangedAcceptedQueries() {
        #expect(PanelContactText.query("  ad ", shown: "") == "ad")
        #expect(PanelContactText.query("ad", shown: "ad") == nil)
        #expect(PanelContactText.query("   ", shown: "") == nil)
        #expect(PanelContactText.query("", shown: "ad") == "")
        #expect(PanelContactText.query("a\u{202E}", shown: "") == nil)
        #expect(PanelContactText.clamp(String(repeating: "q", count: 80)).count == PluginPanel.queryLimit)
    }

    @Test func theCardFollowsTheFormThenPointerThenKeyboard() {
        let draft = PanelContactDraft(option: "cy", kind: .mention)
        #expect(PanelSearchFocus(highlight: "ada", hovered: "bo", draft: draft).active(in: options) == "cy")
        #expect(PanelSearchFocus(highlight: "ada", hovered: "bo", cardOwner: "cy").active(in: options) == "bo")
        #expect(PanelSearchFocus(highlight: "ada", cardOwner: "cy").active(in: options) == "cy")
        #expect(PanelSearchFocus(highlight: "ada", hovered: "gone").active(in: options) == "ada")
        #expect(PanelSearchFocus().active(in: options) == nil)
    }

    @Test func keyboardAndPointerMoveTheFocusWithoutSending() {
        var focus = PanelSearchFocus()
        #expect(!focus.escape() && focus.submit(in: options) == nil)
        focus.arrow(1, in: options)
        focus.arrow(1, in: options)
        #expect(focus.highlight == "bo" && focus.submit(in: options) == .choose("bo"))
        #expect(focus.submit(in: [options[0]]) == nil, "A withdrawn suggestion is never chosen")
        focus.row("cy", inside: true)
        #expect(focus.active(in: options) == "cy")
        focus.card("cy", inside: true)
        focus.row("cy", inside: false)
        #expect(focus.hovered == "cy", "Moving onto the card keeps it open")
        focus.card("cy", inside: false)
        focus.row("cy", inside: false)
        #expect(focus.hovered == nil && focus.active(in: options) == "bo")
        focus.row("ada", inside: true)
        focus.row("cy", inside: false)
        #expect(focus.hovered == "ada", "Leaving another row keeps the current hover")
        focus.open("ada", .message)
        #expect(focus.draft == PanelContactDraft(option: "ada", kind: .message))
        #expect(focus.escape() && focus.highlight == nil && focus.draft == nil)
    }

    @Test func draftsSendOnlyWhenReady() {
        var draft = PanelContactDraft(option: "ada", kind: .message)
        #expect(!draft.ready && draft.input == nil)
        draft.subject = "Review"
        draft.body = "Can you look?"
        #expect(draft.input == .contact(option: "ada", kind: .message, subject: "Review", body: "Can you look?"))
    }

    @Test func wordsAndInitials() {
        #expect(PanelContactText.verb(.message) == "Message" && PanelContactText.verb(.mention) == "Mention in room")
        #expect(PanelContactText.title(.message, name: "Ada") == "Message Ada")
        #expect(PanelContactText.title(.mention, name: "Ada") == "Mention Ada in the room")
        #expect(PanelContactText.send(.message) == "Send" && PanelContactText.send(.mention) == "Post")
        #expect(PanelContactText.initials("Ada Lovelace") == "AL" && PanelContactText.initials("ops-robin") == "OR")
        #expect(PanelContactText.initials("bo") == "BO" && PanelContactText.initials(" ") == "?")
    }

    @Test(arguments: ThemeTokens.all.map(\.id))
    func cardsAndFormsRenderInEveryTheme(themeID: String) throws {
        let theme = try #require(ThemeTokens.all.first { $0.id == themeID })
        let option = PanelSearchContractTests.ada
        let views: [AnyView] = [
            AnyView(PanelCard(option: option, action: "Invite", draft: .constant(nil), send: { _ in })),
            AnyView(PanelCard(option: option, action: nil,
                              draft: .constant(PanelContactDraft(option: "ada", kind: .mention)), send: { _ in })),
            AnyView(PanelContactForm(name: "Ada", draft: .constant(PanelContactDraft(option: "ada", kind: .message,
                                                                                      subject: "Hi", body: "Body")),
                                     send: { _ in }, cancel: {})),
            AnyView(PanelTextInput(placeholder: "Subject", text: .constant("")))]
        for view in views {
            let renderer = ImageRenderer(content: view.environment(\.workshopTheme, theme).frame(width: 320))
            renderer.scale = 1
            #expect(renderer.cgImage != nil, "A card or form did not render in \(themeID)")
        }
    }
}

extension PanelSearchViewTests {
    @Test func contactCardFitsANarrowPanel() {
        let card = PanelCard(option: PanelSearchContractTests.ada, action: "Invite",
                            draft: .constant(nil), send: { _ in })
        let controller = NSHostingController(rootView: card)
        let size = controller.sizeThatFits(in: CGSize(width: 240, height: 1_000))
        #expect(size.width <= 240)
    }

    @Test func incompleteContactGivesAGuidanceCue() {
        var draft = PanelContactDraft(option: "ada", kind: .message)
        func properties() -> [ComponentProperty] {
            PanelContactForm(name: "Ada", draft: .constant(draft), send: { _ in }, cancel: {})
                .componentDescriptor.properties
        }
        #expect(properties().contains(ComponentProperty(name: "guidance", value: "Enter a subject and a message.")))
        draft.subject = "Review"
        draft.body = "Please take a look."
        #expect(!properties().contains { $0.name == "guidance" })
        draft.subject = String(repeating: "s", count: PluginPanel.subjectLimit + 1)
        #expect(draft.guidance == "Limit the subject to \(PluginPanel.subjectLimit) characters.")
        draft.subject = "Review"
        draft.body = String(repeating: "b", count: PluginPanel.bodyLimit + 1)
        #expect(draft.guidance == "Limit the message to \(PluginPanel.bodyLimit) characters.")
        draft.body = "Invalid\u{202E}"
        #expect(draft.guidance == "Use printable text and a single-line subject.")
    }
}
