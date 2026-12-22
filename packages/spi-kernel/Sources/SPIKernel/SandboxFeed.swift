import Foundation

/// One ordered change from a provider's live stream. A snapshot restarts the sequence.
public struct SandboxEvent: Codable, Equatable, Sendable {
    public enum Change: Equatable, Sendable {
        case snapshot([SandboxMachine])
        case machine(SandboxMachine)
        case usage(id: String, generation: Int, SandboxUsage)
        case removed(id: String, generation: Int)
    }

    public let sequence: Int
    public let change: Change

    public init(sequence: Int, change: Change) {
        self.sequence = sequence
        self.change = change
    }

    private enum Kind: String, Codable { case snapshot, machine, usage, removed }
    private enum CodingKeys: String, CodingKey { case sequence, type, machines, machine, usage, id, generation }

    public init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        sequence = try values.decode(Int.self, forKey: .sequence)
        switch try values.decode(Kind.self, forKey: .type) {
        case .snapshot:
            change = .snapshot(try values.decode([SandboxMachine].self, forKey: .machines))
        case .machine:
            change = .machine(try values.decode(SandboxMachine.self, forKey: .machine))
        case .usage:
            change = .usage(
                id: try values.decode(String.self, forKey: .id), generation: try values.decode(Int.self, forKey: .generation),
                try values.decode(SandboxUsage.self, forKey: .usage)
            )
        case .removed:
            change = .removed(
                id: try values.decode(String.self, forKey: .id), generation: try values.decode(Int.self, forKey: .generation)
            )
        }
    }

    public func encode(to encoder: any Encoder) throws {
        var values = encoder.container(keyedBy: CodingKeys.self)
        try values.encode(sequence, forKey: .sequence)
        switch change {
        case .snapshot(let machines):
            try values.encode(Kind.snapshot, forKey: .type)
            try values.encode(machines, forKey: .machines)
        case .machine(let machine):
            try values.encode(Kind.machine, forKey: .type)
            try values.encode(machine, forKey: .machine)
        case .usage(let id, let generation, let usage):
            try values.encode(Kind.usage, forKey: .type)
            try values.encode(id, forKey: .id)
            try values.encode(generation, forKey: .generation)
            try values.encode(usage, forKey: .usage)
        case .removed(let id, let generation):
            try values.encode(Kind.removed, forKey: .type)
            try values.encode(id, forKey: .id)
            try values.encode(generation, forKey: .generation)
        }
    }
}

/// A provider's live changes. The first event is a snapshot. Ending the task that reads the stream closes it.
public protocol SandboxEventSource: Sendable {
    var providerID: String { get }
    /// Pass nil to receive no usage events, so nothing is measured while nobody looks.
    func events(usageInterval: Duration?) -> AsyncThrowingStream<SandboxEvent, any Error>
}

/// Folds one provider's ordered events into the current machines and says when a view needs to update.
public struct SandboxFeed: Equatable, Sendable {
    public enum Outcome: Equatable, Sendable {
        /// The machines, or whether they are current, changed.
        case machines
        /// Only measurements changed. The scene did not.
        case usage
        case unchanged
        /// An event was missed. Keep showing the last machines as out of date and reconnect.
        case needsSnapshot
    }

    public let providerID: String
    public private(set) var machines: [SandboxMachine] = []
    public private(set) var usage: [String: SandboxUsage] = [:]
    private var sequence: Int?

    public init(providerID: String) {
        self.providerID = providerID
    }

    /// False before the first snapshot and after a missed event.
    public var isCurrent: Bool { sequence != nil }

    public mutating func apply(_ event: SandboxEvent) -> Outcome {
        if case .snapshot(let next) = event.change {
            var seen: Set<String> = []
            let own = next.filter { $0.providerID == providerID && seen.insert($0.id).inserted }
            let changed = sequence == nil || own != machines
            sequence = event.sequence
            guard changed else { return .unchanged }
            let known = Dictionary(machines.map { ($0.id, $0.generation) }, uniquingKeysWith: { first, _ in first })
            machines = own
            let kept = Set(machines.filter { known[$0.id] == $0.generation }.map(\.id))
            usage = usage.filter { kept.contains($0.key) }
            return .machines
        }
        guard let last = sequence else { return .needsSnapshot }
        guard event.sequence > last else { return .unchanged }
        guard event.sequence == last + 1 else {
            sequence = nil
            return .needsSnapshot
        }
        sequence = event.sequence
        return fold(event.change)
    }

    private mutating func fold(_ change: SandboxEvent.Change) -> Outcome {
        switch change {
        case .snapshot:
            return .unchanged
        case .machine(let machine):
            guard machine.providerID == providerID else { return .unchanged }
            guard let index = machines.firstIndex(where: { $0.id == machine.id }) else {
                machines.append(machine)
                return .machines
            }
            let current = machines[index]
            guard machine.generation >= current.generation, machine != current else { return .unchanged }
            if machine.generation > current.generation { usage[machine.id] = nil }
            machines[index] = machine
            return .machines
        case .usage(let id, let generation, let value):
            guard machines.contains(where: { $0.id == id && $0.generation == generation }), usage[id] != value else { return .unchanged }
            usage[id] = value
            return .usage
        case .removed(let id, let generation):
            guard let index = machines.firstIndex(where: { $0.id == id && $0.generation <= generation }) else { return .unchanged }
            machines.remove(at: index)
            usage[id] = nil
            return .machines
        }
    }
}
