import Foundation

/// The state machine of a destructive action: it asks in place before it acts.
public struct DestructiveActionState: Sendable, Equatable {
    public enum Phase: Sendable, Equatable {
        /// Shows the trigger button.
        case idle
        /// Shows the question, the confirming button, and Cancel.
        case confirming
    }

    /// What a confirm event means for the caller.
    public enum Outcome: Sendable, Equatable {
        /// Run the action now.
        case perform
        /// Ignore: nothing was asked, so nothing is confirmed.
        case ignored
    }

    public private(set) var phase: Phase

    public init(phase: Phase = .idle) {
        self.phase = phase
    }

    /// The person pressed the trigger.
    public mutating func request() {
        phase = .confirming
    }

    /// The person pressed Cancel or Escape.
    public mutating func cancel() {
        phase = .idle
    }

    /// The person pressed the confirming button. Runs only after a question, and only once.
    public mutating func confirm() -> Outcome {
        guard phase == .confirming else { return .ignored }
        phase = .idle
        return .perform
    }
}

/// Words for a destructive action. The question names the thing; the confirm button repeats the verb.
public struct DestructiveActionText: Sendable, Equatable {
    public let trigger: String
    public let question: String
    public let confirm: String
    public let cancel: String

    /// - Parameters:
    ///   - trigger: The button, such as "Uninstall…".
    ///   - question: The sentence that names what is lost, such as "Uninstall Tags?".
    ///   - confirm: The verb again, such as "Uninstall". Never "OK" or "Yes".
    ///   - cancel: The way back.
    public init(trigger: String, question: String, confirm: String, cancel: String = "Cancel") {
        self.trigger = trigger
        self.question = question
        self.confirm = confirm
        self.cancel = cancel
    }
}
