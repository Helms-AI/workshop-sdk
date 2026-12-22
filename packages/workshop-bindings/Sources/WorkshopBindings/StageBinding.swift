import WorkshopContracts

/// Routes events from a panel control to a declared action.
public struct ControlBinding: Codable, Equatable, Sendable {
    public let controlID: String
    public let actionID: String

    public init(controlID: String, actionID: String) {
        self.controlID = controlID
        self.actionID = actionID
    }
}

/// Associates a local slot node with a fully qualified manifest slot.
public struct PanelSlotBinding: Codable, Equatable, Sendable {
    public let nodeID: String
    public let slotID: String

    public init(nodeID: String, slotID: String) {
        self.nodeID = nodeID
        self.slotID = slotID
    }
}

/// A stage's panel and its explicit event and slot bindings.
public struct StageBinding: Codable, Equatable, Sendable {
    public let stageID: String
    public let panel: PluginPanel
    public let controls: [ControlBinding]
    public let slots: [PanelSlotBinding]

    public init(
        stageID: String, panel: PluginPanel, controls: [ControlBinding] = [], slots: [PanelSlotBinding] = []
    ) {
        self.stageID = stageID
        self.panel = panel
        self.controls = controls
        self.slots = slots
    }

    public enum Failure: Error, Equatable, Sendable {
        case unknownStage(String)
        case invalidPanel
        case unknownSlotNode(String)
        case nonSlotNode(String)
        case duplicateSlotNode(String)
        case duplicateSlot(String)
        case unownedSlot(String)
        case unmappedSlot(String)
        case duplicateControl(String)
        case unknownControl(String)
        case inertControl(String)
        case unknownAction(String)
    }

    func validate(
        stageIDs: Set<String>, slotOwners: [String: String], actionIDs: Set<String>
    ) throws(Failure) {
        guard stageIDs.contains(stageID) else { throw .unknownStage(stageID) }
        guard panel.valid else { throw .invalidPanel }

        var nodes: [String: PluginPanel.Content] = [:]
        var unmatchedSlots = Set<String>()
        var pending = [panel.root]
        while let node = pending.popLast() {
            nodes[node.id] = node.content
            if node.content == .slot { unmatchedSlots.insert(node.id) }
            pending.append(contentsOf: node.children)
        }

        var boundSlots = Set<String>()
        for slot in slots {
            guard let content = nodes[slot.nodeID] else { throw .unknownSlotNode(slot.nodeID) }
            guard content == .slot else { throw .nonSlotNode(slot.nodeID) }
            guard unmatchedSlots.remove(slot.nodeID) != nil else { throw .duplicateSlotNode(slot.nodeID) }
            guard boundSlots.insert(slot.slotID).inserted else { throw .duplicateSlot(slot.slotID) }
            guard slotOwners[slot.slotID] == stageID else { throw .unownedSlot(slot.slotID) }
        }
        if let missing = unmatchedSlots.min() { throw .unmappedSlot(missing) }

        var boundControls = Set<String>()
        for control in controls {
            guard boundControls.insert(control.controlID).inserted else { throw .duplicateControl(control.controlID) }
            guard let content = nodes[control.controlID] else { throw .unknownControl(control.controlID) }
            guard Self.canSendEvent(content) else { throw .inertControl(control.controlID) }
            guard actionIDs.contains(control.actionID) else { throw .unknownAction(control.actionID) }
        }
    }

    private static func canSendEvent(_ content: PluginPanel.Content) -> Bool {
        switch content {
        case .button, .toggle, .choice, .confirm, .search: true
        case .person(let person): person.card?.contacts.isEmpty == false
        case .column, .row, .section, .slot, .label, .light, .badge, .text: false
        }
    }

    func actionID(for event: PluginPanel.Event) -> String? {
        guard panel.accepts(event) else { return nil }
        var result: String?
        for control in controls where control.controlID == event.control {
            guard result == nil else { return nil }
            result = control.actionID
        }
        return result
    }
}
