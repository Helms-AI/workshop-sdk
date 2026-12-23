import Foundation
import Testing
import WorkshopContracts
@testable import WorkshopBindings

struct StageBindingTests {
    private typealias Node = PluginPanel.Node
    private typealias Failure = StageBinding.Failure

    private let button = Node("save", .button("Save"))
    private let save = ControlBinding(controlID: "save", actionID: "save-document")
    private let person = PluginPanel.Option(id: "editor", label: "Editor", card: .init(contacts: [.message]))
    private let notes = PanelSlotBinding(nodeID: "notes", slotID: "example.notes.list")

    private func stage(
        _ root: Node, controls: [ControlBinding] = [], slots: [PanelSlotBinding] = []
    ) -> StageBinding {
        StageBinding(stageID: "document", panel: PluginPanel(revision: 3, root: root), controls: controls, slots: slots)
    }

    @Test func nestedPanelRoundTripsAndRoutesOnlyTheDeclaredEvents() throws {
        let root = Node("layout", .column, children: [
            Node("toolbar", .row, children: [button, Node("close", .button("Close"))]),
            Node("body", .section("Document"), children: [Node("notes", .slot)])
        ])
        let original = stage(root, controls: [save], slots: [notes])
        let encoded = try JSONEncoder().encode(original)
        let restored = try JSONDecoder().decode(StageBinding.self, from: encoded)
        #expect(restored == original)
        try restored.validate(stageIDs: ["document"], slotOwners: [notes.slotID: "document"], actionIDs: ["save-document"])
        #expect(restored.actionID(for: .init(control: "save", revision: 3, input: .press)) == "save-document")
        #expect(restored.actionID(for: .init(control: "close", revision: 3, input: .press)) == nil)
        #expect(restored.actionID(for: .init(control: "save", revision: 2, input: .press)) == nil)
        #expect(restored.actionID(for: .init(control: "save", revision: 3, input: .change(true))) == nil)
    }

    @Test func emptyControlsLeaveAValidPanelInert() throws {
        let binding = StageBinding(stageID: "document", panel: PluginPanel(revision: 3, root: button))
        try binding.validate(stageIDs: ["document"], slotOwners: [:], actionIDs: [])
        #expect(binding.controls.isEmpty)
        #expect(binding.slots.isEmpty)
        #expect(binding.actionID(for: .init(control: "save", revision: 3, input: .press)) == nil)
    }

    @Test func stageAndNestedSlotMustResolveToTheSameOwner() throws {
        let root = Node("layout", .column, children: [Node("tools", .row, children: [Node("notes", .slot)])])
        let binding = stage(root, slots: [notes])
        #expect(throws: Failure.unknownStage("document")) {
            try binding.validate(stageIDs: ["other"], slotOwners: [notes.slotID: "document"], actionIDs: [])
        }
        for owners in [[:], [notes.slotID: "other"]] {
            #expect(throws: Failure.unownedSlot(notes.slotID)) {
                try binding.validate(stageIDs: ["document", "other"], slotOwners: owners, actionIDs: [])
            }
        }
        #expect(throws: Failure.unmappedSlot("notes")) {
            try stage(root).validate(stageIDs: ["document"], slotOwners: ["notes": "document"], actionIDs: [])
        }
    }

    @Test func slotBindingsRequireDistinctSlotNodesAndDestinations() throws {
        let root = Node("layout", .column, children: [Node("notes", .slot), Node("editor", .slot), button])
        let editor = PanelSlotBinding(nodeID: "editor", slotID: "example.notes.editor")
        let owners = [notes.slotID: "document", editor.slotID: "document"]
        func check(_ slots: [PanelSlotBinding]) throws {
            try stage(root, slots: slots).validate(stageIDs: ["document"], slotOwners: owners, actionIDs: [])
        }
        try check([editor, notes])
        #expect(throws: Failure.unknownSlotNode("missing")) {
            try check([PanelSlotBinding(nodeID: "missing", slotID: notes.slotID)])
        }
        #expect(throws: Failure.nonSlotNode("save")) {
            try check([PanelSlotBinding(nodeID: "save", slotID: notes.slotID)])
        }
        #expect(throws: Failure.duplicateSlotNode("notes")) {
            try check([notes, PanelSlotBinding(nodeID: "notes", slotID: editor.slotID)])
        }
        #expect(throws: Failure.duplicateSlot(notes.slotID)) {
            try check([notes, PanelSlotBinding(nodeID: "editor", slotID: notes.slotID)])
        }
        #expect(throws: Failure.unmappedSlot("editor")) {
            try check([notes])
        }
    }

    @Test func malformedPanelsAndForgedContractsAreRejected() throws {
        let duplicateNodes = stage(Node("layout", .column, children: [button, button]))
        let panel = PluginPanel(revision: 3, root: Node("contact", .person(person)))
        let encoder = JSONEncoder()
        encoder.outputFormatting = .withoutEscapingSlashes
        let wire = try encoder.encode(panel)
        for contract in [PluginPanel.contractID, "unsupported/panel@99"] {
            let forged = wire.replacing(Data(PluginPanel.latestID.utf8), with: Data(contract.utf8))
            let decoded = try JSONDecoder().decode(PluginPanel.self, from: forged)
            let unsupported = StageBinding(stageID: "document", panel: decoded)
            #expect(throws: Failure.invalidPanel) {
                try unsupported.validate(stageIDs: ["document"], slotOwners: [:], actionIDs: [])
            }
        }
        #expect(throws: Failure.invalidPanel) {
            try duplicateNodes.validate(stageIDs: ["document"], slotOwners: [:], actionIDs: [])
        }
    }

    @Test func duplicateUnknownAndUnboundControlsFailClosed() throws {
        let duplicate = stage(button, controls: [save, ControlBinding(controlID: "save", actionID: "publish")])
        #expect(throws: Failure.duplicateControl("save")) {
            try duplicate.validate(stageIDs: ["document"], slotOwners: [:], actionIDs: ["save-document", "publish"])
        }
        #expect(duplicate.actionID(for: .init(control: "save", revision: 3, input: .press)) == nil)
        let unknown = stage(Node("cancel", .button("Cancel")), controls: [save])
        #expect(throws: Failure.unknownControl("save")) {
            try unknown.validate(stageIDs: ["document"], slotOwners: [:], actionIDs: ["save-document"])
        }
        let missingAction = stage(button, controls: [save])
        #expect(throws: Failure.unknownAction("save-document")) {
            try missingAction.validate(stageIDs: ["document"], slotOwners: [:], actionIDs: ["save"])
        }
    }

    @Test func passiveNodesCannotBeBoundToActions() throws {
        let display = PluginPanel.Option(id: "reader", label: "Reader")
        let inert: [Node] = [
            Node("layout", .column, children: [button]),
            Node("row", .row, children: [button]),
            Node("group", .section("Group"), children: [button]),
            Node("status", .light(.ok, "Ready")),
            Node("description", .label("Document", .primary)),
            Node("tag", .badge("Published", .secondary)),
            Node("body", .text("First line\nSecond line")),
            Node("preview", .slot),
            Node("reader", .person(display)),
            Node("reviewer", .person(.init(id: "reviewer", label: "Reviewer", card: .init())))
        ]
        for node in inert {
            let binding = stage(
                node, controls: [ControlBinding(controlID: node.id, actionID: "open")],
                slots: node.content == .slot ? [PanelSlotBinding(nodeID: node.id, slotID: notes.slotID)] : []
            )
            #expect(throws: Failure.inertControl(node.id)) {
                try binding.validate(stageIDs: ["document"], slotOwners: [notes.slotID: "document"], actionIDs: ["open"])
            }
        }
    }

    @Test func eachControlRequiresAnInputThePanelAccepts() throws {
        let controls = [
            Node("visibility", .toggle("Public", false)),
            Node("delete", .confirm("Delete…", question: "Delete document?", verb: "Delete")),
            Node("picker", .choice(prompt: "Recipient", options: [person], action: "Choose")),
            Node("search", .search(prompt: "Search", query: "", options: [], action: "Add")),
            Node("message", .person(person))
        ]
        let routes = controls.map { ControlBinding(controlID: $0.id, actionID: "edit") }
        let binding = stage(Node("toolbar", .column, children: controls), controls: routes)
        try binding.validate(stageIDs: ["document"], slotOwners: [:], actionIDs: ["edit"])
        func resolve(_ control: String, _ input: PluginPanel.Input) -> String? {
            binding.actionID(for: .init(control: control, revision: 3, input: input))
        }
        #expect(resolve("visibility", .change(true)) == "edit")
        #expect(resolve("visibility", .change(false)) == nil)
        #expect(resolve("delete", .press) == "edit")
        #expect(resolve("picker", .choose("editor")) == "edit")
        #expect(resolve("picker", .choose("stranger")) == nil)
        #expect(resolve("search", .query("sam")) == "edit")
        #expect(resolve("search", .choose("editor")) == nil)
        #expect(resolve("message", .contact(option: "editor", kind: .message, subject: "Review", body: "Ready?")) == "edit")
        #expect(resolve("message", .contact(option: "editor", kind: .mention, subject: "Review", body: "Ready?")) == nil)
    }
}
