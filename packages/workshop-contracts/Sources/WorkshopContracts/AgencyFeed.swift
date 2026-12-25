import Foundation

// What the service that runs the person's agency tells built-in views. That service owns the facts and the words.
// Workshop holds the only connection. A view reads copies, and nothing here approves anything.

/// How well Workshop can reach the agency.
public enum AgencyConnection: String, Codable, CaseIterable, Sendable {
    /// The person has not connected Workshop, or the sign-in has ended.
    case signedOut = "signed-out"
    case connecting
    case live
    /// The last known facts. The agency does not answer.
    case stale
    /// The person is signed in but may not enter.
    case refused
    /// This copy of Workshop cannot connect.
    case unavailable
}

/// What one client's work looks like now.
public enum AgencySignal: String, Codable, CaseIterable, Sendable {
    /// A person at the agency has to act.
    case needsPerson = "needs-person"
    /// A recent report proves that somebody works.
    case working
    case quiet
    /// The agency cannot reach the client's side.
    case unreachable
}

/// A client of the agency.
public struct AgencyClient: Codable, Hashable, Identifiable, Sendable {
    public let id: String
    public let name: String
    public let signal: AgencySignal
    /// Why the client cannot be reached, or another notice. Empty when there is none.
    public let notice: String

    public init(id: String, name: String, signal: AgencySignal, notice: String = "") {
        self.id = id
        self.name = name
        self.signal = signal
        self.notice = notice
    }
}

/// Whose turn it is.
public enum AgencyTurn: String, Codable, CaseIterable, Sendable {
    /// A person at the agency has to act.
    case agency
    /// Somebody at the agency works on it, so nobody has to act.
    case working
    case client
    case done
}

/// Names one ticket. Two clients can use the same number.
public struct AgencyTicketID: Codable, Hashable, Sendable {
    public let clientID: String
    public let number: Int

    public init(clientID: String, number: Int) {
        self.clientID = clientID
        self.number = number
    }
}

/// One change that a client asked for.
public struct AgencyTicket: Codable, Hashable, Identifiable, Sendable {
    public let id: AgencyTicketID
    public let title: String
    /// The state in the agency's own words, such as "Needs a price".
    public let status: String
    public let turn: AgencyTurn
    /// What the person has to do, such as "Set a price". Empty when nobody has to act.
    public let task: String
    /// One line about who is on it or what holds it up. Empty when there is nothing to say.
    public let detail: String
    /// Whether it comes before the others.
    public let isUrgent: Bool
    /// Since when it waits. `nil` when the agency does not know.
    public let since: Date?
    /// The page where the person can act. `nil` when there is none.
    public let page: URL?

    public init(
        id: AgencyTicketID,
        title: String,
        status: String,
        turn: AgencyTurn,
        task: String = "",
        detail: String = "",
        isUrgent: Bool = false,
        since: Date? = nil,
        page: URL? = nil
    ) {
        self.id = id
        self.title = title
        self.status = status
        self.turn = turn
        self.task = task
        self.detail = detail
        self.isUrgent = isUrgent
        self.since = since
        self.page = page
    }
}

/// A read-only copy of what the agency knows.
public struct AgencyFeed: Codable, Equatable, Sendable {
    /// Rises with each change, so a view can skip a copy it already drew.
    public let revision: Int
    public let connection: AgencyConnection
    /// The agency's name, such as the name of its service. Empty before the first answer.
    public let name: String
    /// When the agency last answered. `nil` before the first answer.
    public let checkedAt: Date?
    public let clients: [AgencyClient]
    public let tickets: [AgencyTicket]

    public init(
        revision: Int,
        connection: AgencyConnection,
        name: String = "",
        checkedAt: Date? = nil,
        clients: [AgencyClient] = [],
        tickets: [AgencyTicket] = []
    ) {
        self.revision = revision
        self.connection = connection
        self.name = name
        self.checkedAt = checkedAt
        self.clients = clients
        self.tickets = tickets
    }

    public static let unavailable = AgencyFeed(revision: 0, connection: .unavailable)

    /// The tickets that wait for a person: the urgent ones first, then the longest wait. An unknown wait comes last.
    public var needsPerson: [AgencyTicket] {
        tickets.filter { $0.turn == .agency }.sorted { left, right in
            if left.isUrgent != right.isUrgent { return left.isUrgent }
            let waits = (left.since ?? .distantFuture, right.since ?? .distantFuture)
            if waits.0 != waits.1 { return waits.0 < waits.1 }
            return (left.id.clientID, left.id.number) < (right.id.clientID, right.id.number)
        }
    }
}
