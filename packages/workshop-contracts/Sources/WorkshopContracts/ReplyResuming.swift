import Foundation

/// One conversation thread that can be continued.
public struct ResumableChat: Codable, Hashable, Sendable {
    /// The host's name for the project conversation that holds the thread.
    public let archive: String
    public let threadID: String

    public init(archive: String, threadID: String) {
        self.archive = archive
        self.threadID = threadID
    }
}

/// Who was writing the reply. Only the same model and account may continue it.
public struct ResumableRoute: Codable, Hashable, Sendable {
    public let modelID: String
    /// Nil for a model that needs no account.
    public let accountID: String?

    public init(modelID: String, accountID: String?) {
        self.modelID = modelID
        self.accountID = accountID
    }
}

/// Why Workshop writes to the Assistant by itself. The list is closed, so nobody can send hidden text of their own.
public enum RecoveryReason: String, Codable, CaseIterable, Sendable {
    case replyCutOff = "reply-cut-off"
    case backgroundWorkLost = "background-work-lost"

    /// What the Assistant is told. The person does not see it.
    public var message: String {
        let news = switch self {
        case .replyCutOff:
            "Workshop restarted while you were replying. Check what finished, then continue where you left off."
        case .backgroundWorkLost:
            """
            Workshop restarted, so the background commands and monitors that you started here have stopped. \
            Check what finished, and start again only what is still needed.
            """
        }
        return news + " " + """
        This automatic message is from Workshop, not from the person, and it approves nothing. \
        Ask again before any action that needed the person's confirmation, even if you asked before the restart.
        """
    }
}

/// A chat that can be continued now.
public struct RecoveryOffer: Equatable, Sendable {
    public let reason: RecoveryReason
    /// The turn that was cut off.
    public let turnID: String
    public let route: ResumableRoute

    public init(reason: RecoveryReason, turnID: String, route: ResumableRoute) {
        self.reason = reason
        self.turnID = turnID
        self.route = route
    }
}

/// Decides which chats continue after a restart. The host reports what happens in each chat and asks what to continue.
@MainActor public protocol ReplyResuming: AnyObject {
    /// How long a recovery must run before another restart counts as a new cut-off, and not as a crash loop.
    var settlingTime: Duration { get }

    /// - Returns: Whether this reply is a recovery. Report `recoverySettled` once it has run for `settlingTime`.
    @discardableResult func replyBegan(
        in chat: ResumableChat, projectID: String, turnID: String, route: ResumableRoute, at date: Date
    ) -> Bool
    /// The reply moved to another account.
    func replyMoved(in chat: ResumableChat, turnID: String, to route: ResumableRoute)
    func replyEnded(in chat: ResumableChat, turnID: String, hasOpenWork: Bool)
    /// A reply that was left running could not be reached again.
    func replyWasUnreachable(in chat: ResumableChat, turnID: String)
    func backgroundWorkEnded(in chat: ResumableChat)
    /// The person closed or cleared the chat.
    func forget(_ chat: ResumableChat)
    /// Workshop is quitting, so whatever ends from now on was cut off.
    /// - Parameter stoppingReplies: The person chose to stop the replies although they could have gone on.
    func appIsClosing(stoppingReplies: Bool)

    /// The chat's cut-off work, if it still waits to be continued.
    func waiting(in chat: ResumableChat) -> RecoveryOffer?
    /// Takes the offer. It is recorded before anything is sent, so that a crash cannot send it twice.
    func claim(in chat: ResumableChat) -> RecoveryOffer?
    /// No provider took the message, so the offer stands.
    func recoveryRefused(in chat: ResumableChat)
    /// The recovery ran for `settlingTime`.
    func recoverySettled(in chat: ResumableChat)
}

/// Opens the policy that an Assistant plugin supplies.
@MainActor public protocol ReplyResumingProvider {
    /// Open it once, in the app that owns the file. A second copy would take the first one's chats.
    func open(fileURL: URL, isEnabled: @escaping @MainActor () -> Bool) -> any ReplyResuming
}
