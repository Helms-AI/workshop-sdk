import SwiftUI
import UIBase
import WorkshopTheme

/// One action the embedding application adds to the code blocks of a reply, such as running a command.
/// The block draws it as a quiet icon button after its own buttons. Nothing happens without a press.
///
/// Two actions are equal when they look and speak the same. The closures are not compared, so they must not
/// capture values that change while `id`, the labels and the reason stay the same.
@available(macOS 14, *)
public struct StreamCodeAction: Identifiable, Equatable {
    public let id: String
    public let systemName: String
    public let label: String
    /// Why a press can do nothing now, or nil when the action is available.
    public let unavailableReason: String?
    private let appliesTo: @MainActor (_ language: String, _ code: String) -> Bool
    private let perform: @MainActor (_ code: String) -> Void

    /// - Parameters:
    ///   - id: A stable name for the action.
    ///   - systemName: The symbol the button shows.
    ///   - label: What a press does, for the tooltip and assistive tools.
    ///   - unavailableReason: Turns the button off and replaces its tooltip.
    ///   - appliesTo: Whether a block gets the button, from its fence's info string and its code.
    ///   - perform: Receives the block's exact code.
    public init(
        id: String, systemName: String, label: String, unavailableReason: String? = nil,
        appliesTo: @escaping @MainActor (_ language: String, _ code: String) -> Bool,
        perform: @escaping @MainActor (_ code: String) -> Void
    ) {
        self.id = id
        self.systemName = systemName
        self.label = label
        self.unavailableReason = unavailableReason
        self.appliesTo = appliesTo
        self.perform = perform
    }

    nonisolated public static func == (lhs: StreamCodeAction, rhs: StreamCodeAction) -> Bool {
        lhs.id == rhs.id && lhs.systemName == rhs.systemName && lhs.label == rhs.label
            && lhs.unavailableReason == rhs.unavailableReason
    }

    var help: String { unavailableReason ?? label }

    var spokenLabel: String { unavailableReason.map { "\(label). \($0)" } ?? label }

    @MainActor func applies(language: String, code: String) -> Bool { appliesTo(language, code) }

    @MainActor func run(_ code: String) {
        guard unavailableReason == nil else { return }
        perform(code)
    }
}

private struct StreamCodeActionKey: EnvironmentKey {
    static var defaultValue: StreamCodeAction? { nil }
}

extension EnvironmentValues {
    var streamCodeAction: StreamCodeAction? {
        get { self[StreamCodeActionKey.self] }
        set { self[StreamCodeActionKey.self] = newValue }
    }
}

@available(macOS 14, *)
extension View {
    /// Adds an action to the finished code blocks of every ``StreamingReply`` inside. Nil removes it.
    public func streamCodeAction(_ action: StreamCodeAction?) -> some View {
        environment(\.streamCodeAction, action)
    }
}

/// The button a code block shows for its action.
@available(macOS 14, *)
struct StreamCodeActionButton: InspectableComponent {
    let action: StreamCodeAction
    let code: String

    var componentDescriptor: ComponentDescriptor {
        ComponentDescriptor(
            id: "stream-code-action.\(action.id)",
            name: action.label,
            atomicLevel: .atom,
            kind: .control,
            properties: [
                ComponentProperty(name: "available", value: action.unavailableReason == nil ? "true" : "false", group: "state"),
            ]
        )
    }

    var componentBody: some View {
        Button { action.run(code) } label: { Image(systemName: action.systemName) }
            .buttonStyle(.iconButton(size: .small))
            .disabled(action.unavailableReason != nil)
            .help(action.help)
            .accessibilityLabel(action.spokenLabel)
    }
}

#if DEBUG
#Preview("Code block action") {
    ThemeGallery {
        StreamingReply(text: "```sh\nmake check\n```", phase: .finished, motion: .still)
            .streamCodeAction(StreamCodeAction(
                id: "run", systemName: "play.fill", label: "Run", appliesTo: { _, _ in true }, perform: { _ in }))
    }
}
#endif
