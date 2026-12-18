/// Writes plain text using a capability supplied by the embedding application.
public protocol ClipboardWriting: Sendable {
    @MainActor var isAvailable: Bool { get }
    @MainActor func write(_ text: String)
}

public extension ClipboardWriting {
    /// Existing injected writers are available unless they explicitly report otherwise.
    @MainActor var isAvailable: Bool { true }
}

/// Adapts a caller-owned clipboard writer. The default instance has no access to a clipboard.
/// Pass a writer explicitly to enable copy controls.
public struct SystemClipboard: ClipboardWriting {
    private let writer: (@MainActor @Sendable (String) -> Void)?

    public init() { writer = nil }

    public init(write: @escaping @MainActor @Sendable (String) -> Void) {
        writer = write
    }

    @MainActor public var isAvailable: Bool { writer != nil }

    @MainActor public func write(_ text: String) {
        writer?(text)
    }
}

/// No-op clipboard implementation for previews, fixtures, and isolated tests.
public struct DiscardingClipboard: ClipboardWriting {
    public init() {}

    @MainActor
    public func write(_ text: String) {
        _ = text
    }
}
