/// Declares whether a provider descriptor is backed by a live implementation, a static fixture, or an unimplemented stub.
public enum ProviderBacking: String, Codable, Equatable, Hashable, Sendable {
    case live, fixture, unimplemented
}

/// The injected subset of Harness SPI 0.2. No loader or authority is distributed with a view.
public struct ProviderDescriptor: Codable, Equatable, Sendable {
    public let spiVersion, id, contract, version, transport: String
    public let features: [String]
    public let backing: ProviderBacking
    public init(id: String, contract: String, version: String, features: [String], backing: ProviderBacking = .live) {
        spiVersion = "0.2"; transport = "injected"
        self.id = id; self.contract = contract; self.version = version; self.features = features
        self.backing = backing
    }
    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        spiVersion = try c.decode(String.self, forKey: .spiVersion)
        id = try c.decode(String.self, forKey: .id)
        contract = try c.decode(String.self, forKey: .contract)
        version = try c.decode(String.self, forKey: .version)
        transport = try c.decode(String.self, forKey: .transport)
        features = try c.decode([String].self, forKey: .features)
        backing = try c.decodeIfPresent(ProviderBacking.self, forKey: .backing) ?? .live
    }
}

public struct Request<Params: Codable & Sendable>: Codable, Sendable {
    public let spi, id, contract, op: String
    public let params: Params
    public init(id: String, contract: String, op: String, params: Params) {
        spi = "0.2"; self.id = id; self.contract = contract; self.op = op; self.params = params
    }
}

public enum BindingIssue: Error, Equatable { case incompatible, duplicate, unavailable, unknownParent }

/// Each child resolves independently within its published contract. Consumers own the selection.
public struct BindingTree<Value> {
    public struct Entry {
        public let descriptor: ProviderDescriptor
        public let parent: String?
        public let value: Value
    }
    private var entries: [String:Entry] = [:]
    public init() {}
    public mutating func mount(_ descriptor: ProviderDescriptor, under parent: String?, value: Value) throws {
        guard descriptor.spiVersion == "0.2", descriptor.transport == "injected",
              !descriptor.id.isEmpty, !descriptor.version.isEmpty, descriptor.contract.contains("@"),
              !descriptor.features.isEmpty else { throw BindingIssue.incompatible }
        if let parent, entries[parent] == nil { throw BindingIssue.unknownParent }
        guard entries[descriptor.contract] == nil else { throw BindingIssue.duplicate }
        entries[descriptor.contract] = Entry(descriptor:descriptor,parent:parent,value:value)
    }
    /// Inspect metadata in a tree the caller already owns. Never expose the bound value.
    public func descriptor(for contract: String) -> ProviderDescriptor? {
        entries[contract]?.descriptor
    }
    public func resolve(_ contract: String, feature: String, disabled: Set<String> = []) -> Value? {
        guard let entry = entries[contract], entry.descriptor.features.contains(feature) else { return nil }
        var cursor: Entry? = entry
        while let current = cursor {
            if disabled.contains(current.descriptor.id) { return nil }
            cursor = current.parent.flatMap { entries[$0] }
        }
        return entry.value
    }
    public mutating func replace(_ descriptor: ProviderDescriptor, value: Value) throws {
        guard let old = entries[descriptor.contract],
              Set(old.descriptor.features).isSubset(of:descriptor.features) else { throw BindingIssue.incompatible }
        var next = self
        next.entries.removeValue(forKey:descriptor.contract)
        try next.mount(descriptor,under:old.parent,value:value)
        self = next
    }
}
