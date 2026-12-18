import Foundation

/// Category of persistent cross-conversation memory stored by `ade/assistant-memory@1`.
public enum AssistantMemoryKind: String, Codable, Sendable, Equatable, Hashable, CaseIterable {
    case preference
    case decision
    case fact
    case summary

    public var label: String {
        switch self {
        case .preference: "Preference"
        case .decision: "Decision"
        case .fact: "Fact"
        case .summary: "Thread Summary"
        }
    }
}

/// Strictly typed, persistent memory record shared across all threads in a project.
public struct AssistantMemoryItem: Codable, Sendable, Equatable, Hashable, Identifiable {
    public let id: String
    public let projectID: String
    public let sourceThreadID: String?
    public let kind: AssistantMemoryKind
    public var title: String
    public var content: String
    public var tags: [String]
    public var pinned: Bool
    public let createdAt: Date
    public var updatedAt: Date

    public init(
        id: String = UUID().uuidString,
        projectID: String,
        sourceThreadID: String? = nil,
        kind: AssistantMemoryKind,
        title: String,
        content: String,
        tags: [String] = [],
        pinned: Bool = false,
        createdAt: Date = Date(),
        updatedAt: Date = Date()
    ) {
        self.id = id
        self.projectID = projectID
        self.sourceThreadID = sourceThreadID
        self.kind = kind
        self.title = title
        self.content = content
        self.tags = tags
        self.pinned = pinned
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }
}

/// Query contract for recalling relevant memories for a new prompt.
public struct AssistantMemoryQuery: Codable, Sendable, Equatable, Hashable {
    public let projectID: String
    public let promptText: String
    public let excludeThreadID: String?
    public let limit: Int

    public init(
        projectID: String,
        promptText: String,
        excludeThreadID: String? = nil,
        limit: Int = 8
    ) {
        self.projectID = projectID
        self.promptText = promptText
        self.excludeThreadID = excludeThreadID
        self.limit = limit
    }
}

/// Pluggable Harness SPI provider contract for `ade/assistant-memory@1`.
/// Enables swapping SQLite keyword/recency memory with semantic/vector memory providers without touching UI.
public protocol AssistantMemoryProvider: Sendable {
    var providerID: String { get }
    var priority: Int { get }
    func remember(_ item: AssistantMemoryItem) async
    func recall(_ query: AssistantMemoryQuery) async -> [AssistantMemoryItem]
    func listAll(projectID: String) async -> [AssistantMemoryItem]
    func forget(id: String, projectID: String) async
    func setPinned(id: String, projectID: String, pinned: Bool) async
}

/// Pure, deterministic relevance scorer & prompt context formatter shared across `ade/assistant-memory@1` providers.
public enum AssistantMemoryScoring {
    public static func rank(_ items: [AssistantMemoryItem], for query: AssistantMemoryQuery) -> [AssistantMemoryItem] {
        let terms = Set(
            query.promptText
                .lowercased()
                .split { !$0.isLetter && !$0.isNumber }
                .map(String.init)
                .filter { $0.count >= 3 }
        )

        let scored: [(item: AssistantMemoryItem, score: Double)] = items.map { item in
            var score = item.pinned ? 100.0 : 10.0
            switch item.kind {
            case .preference: score += 20.0
            case .decision: score += 15.0
            case .fact: score += 10.0
            case .summary: score += 5.0
            }
            if !terms.isEmpty {
                let haystack = "\(item.title) \(item.content) \(item.tags.joined(separator: " "))".lowercased()
                let hits = terms.reduce(0) { $0 + (haystack.contains($1) ? 1 : 0) }
                score += Double(hits) * 18.0
            }
            // Small recency boost (decays over 30 days)
            let ageHours = max(0, Date().timeIntervalSince(item.updatedAt) / 3600.0)
            score += max(0, 12.0 - (ageHours / 60.0))
            return (item, score)
        }

        return scored
            .sorted { lhs, rhs in
                if lhs.score != rhs.score { return lhs.score > rhs.score }
                return lhs.item.updatedAt > rhs.item.updatedAt
            }
            .prefix(max(1, query.limit))
            .map(\.item)
    }

    /// Formats recalled memories into an inert `<assistant_memory>` block injected for the model
    /// and stripped cleanly from the user's rendered chat bubble.
    public static func formatContextBlock(_ items: [AssistantMemoryItem]) -> String {
        guard !items.isEmpty else { return "" }
        var lines = ["<assistant_memory>"]
        for item in items {
            let pinMark = item.pinned ? "[pinned] " : ""
            lines.append("- [\(item.kind.label)] \(pinMark)\(item.title): \(item.content)")
        }
        lines.append("</assistant_memory>")
        return lines.joined(separator: "\n")
    }
}

/// Priority-ordered, hot-swappable Harness SPI consumer port for `ade/assistant-memory@1`.
public actor AssistantMemoryPort {
    public static let contract = "ade/assistant-memory@1"

    private var providers: [any AssistantMemoryProvider] = []

    public init(providers: [any AssistantMemoryProvider] = []) {
        self.providers = providers.sorted { $0.priority > $1.priority }
    }

    public func register(_ provider: any AssistantMemoryProvider) {
        providers.removeAll { $0.providerID == provider.providerID }
        providers.append(provider)
        providers.sort { $0.priority > $1.priority }
    }

    public var activeProviderID: String? {
        providers.first?.providerID
    }

    public func remember(_ item: AssistantMemoryItem) async {
        await providers.first?.remember(item)
    }

    public func recall(_ query: AssistantMemoryQuery) async -> [AssistantMemoryItem] {
        await providers.first?.recall(query) ?? []
    }

    public func listAll(projectID: String) async -> [AssistantMemoryItem] {
        await providers.first?.listAll(projectID: projectID) ?? []
    }

    public func forget(id: String, projectID: String) async {
        await providers.first?.forget(id: id, projectID: projectID)
    }

    public func setPinned(id: String, projectID: String, pinned: Bool) async {
        await providers.first?.setPinned(id: id, projectID: projectID, pinned: pinned)
    }
}
