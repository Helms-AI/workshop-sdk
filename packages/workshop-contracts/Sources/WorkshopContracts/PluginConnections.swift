import Foundation

// What built-in views share. Workshop owns the data and every connection between views.
// A view reads copies. It never holds another plugin, and nothing here grants a permission.

/// What a piece of work asks of the person.
public enum WorkFeedState: String, Codable, CaseIterable, Sendable {
    /// Waits for the person's answer, approval or review.
    case needsPerson = "needs-person"
    case working
    case queued
    case failed
    case done
}

/// What a piece of work is.
public enum WorkFeedKind: String, Codable, CaseIterable, Sendable {
    case thread
    case approval
    case question
    case review
    case process
}

/// Names one piece of work. The source keeps equal IDs from two services apart.
public struct WorkItemID: Codable, Hashable, Sendable {
    /// The service that owns the work, for example `assistant-thread`.
    public let source: String
    /// The ID that service gave it.
    public let value: String

    public init(source: String, value: String) {
        self.source = source
        self.value = value
    }
}

/// One piece of work in the current project.
public struct WorkFeedItem: Codable, Hashable, Identifiable, Sendable {
    public let id: WorkItemID
    public let kind: WorkFeedKind
    public let state: WorkFeedState
    public let title: String
    /// What happens now, in one line. Empty when the owner gave none.
    public let detail: String
    public let projectID: String
    /// The harness that does the work, for its official mark. `nil` when no harness does.
    public let harnessID: String?
    public let updatedAt: Date

    public init(
        id: WorkItemID,
        kind: WorkFeedKind,
        state: WorkFeedState,
        title: String,
        detail: String = "",
        projectID: String,
        harnessID: String? = nil,
        updatedAt: Date
    ) {
        self.id = id
        self.kind = kind
        self.state = state
        self.title = title
        self.detail = detail
        self.projectID = projectID
        self.harnessID = harnessID
        self.updatedAt = updatedAt
    }
}

/// Whether the feed can be trusted now.
public enum WorkFeedHealth: String, Codable, CaseIterable, Sendable {
    case live
    /// The last known work. The owner does not answer.
    case stale
    /// Nothing is known.
    case unavailable
}

/// A read-only copy of the project's work.
public struct WorkFeed: Codable, Equatable, Sendable {
    /// Rises with each change, so a view can skip a copy it already drew.
    public let revision: Int
    public let health: WorkFeedHealth
    public let items: [WorkFeedItem]

    public init(revision: Int, health: WorkFeedHealth, items: [WorkFeedItem]) {
        self.revision = revision
        self.health = health
        self.items = items
    }

    public static let unavailable = WorkFeed(revision: 0, health: .unavailable, items: [])

    /// The work that waits for the person, the longest wait first.
    public var needsPerson: [WorkFeedItem] {
        items.filter { $0.state == .needsPerson }.sorted { $0.updatedAt < $1.updatedAt }
    }

    /// The work that runs or waits for a place, the newest change first.
    public var underWay: [WorkFeedItem] {
        items.filter { $0.state == .working || $0.state == .queued }.sorted { $0.updatedAt > $1.updatedAt }
    }
}

/// A view that one plugin can lend and another can show.
public struct SharedViewRole: RawRepresentable, Codable, Hashable, Sendable {
    public let rawValue: String

    public init(rawValue: String) {
        self.rawValue = rawValue
    }

    /// One piece of work with its evidence.
    public static let review = SharedViewRole(rawValue: "review")
    /// The files that a piece of work changed.
    public static let changes = SharedViewRole(rawValue: "changes")
    /// A live picture of who works on what.
    public static let office = SharedViewRole(rawValue: "office")
}
