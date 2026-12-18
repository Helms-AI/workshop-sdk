/// Consumer-registered actions. The host resolves each command against its own allowlist.
public struct MenuContribution: Identifiable, Codable, Equatable, Sendable {
    public enum Slot: String, Codable, Sendable { case project, account, team }
    public let id: String
    public let slot: Slot
    public let title, command: String
    public init(id: String, slot: Slot, title: String, command: String) {
        self.id = id; self.slot = slot; self.title = title; self.command = command
    }
}

public struct MenuRegistry<Command> {
    public struct Action: Identifiable {
        public let id, title: String
        public let command: Command
    }
    private struct Binding {
        let plugin: String
        let slot: MenuContribution.Slot
        let action: Action
    }
    public static var contract: String { "ade/context-menu@0.1" }
    private var contributions: [Binding] = []
    public init() {}
    public mutating func register(_ provider: ProviderDescriptor, items: [MenuContribution], allowed: [String:Command]) throws {
        guard provider.spiVersion == "0.2", provider.transport == "injected", !provider.id.isEmpty,
              provider.contract == Self.contract, provider.features.contains("contribute"), !provider.version.isEmpty else {
            throw BindingIssue.incompatible
        }
        var ids = Set(contributions.map(\.action.id))
        let additions = try items.map { item -> Binding in
            guard item.id.hasPrefix(provider.id+"."), (1...60).contains(item.title.count),
                  let command = allowed[item.command] else { throw BindingIssue.incompatible }
            guard ids.insert(item.id).inserted else { throw BindingIssue.duplicate }
            return Binding(plugin:provider.id,slot:item.slot,action:Action(id:item.id,title:item.title,command:command))
        }
        contributions.append(contentsOf:additions)
    }
    public func actions(for slot: MenuContribution.Slot, disabled: Set<String> = []) -> [Action] {
        contributions.filter { $0.slot == slot && !disabled.contains($0.plugin) }.map(\.action)
    }
}
