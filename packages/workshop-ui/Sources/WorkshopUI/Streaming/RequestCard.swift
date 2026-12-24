import SwiftUI
import UIBase
import WorkshopTheme

/// How much weight an answer to a request has.
@available(macOS 14, *)
public enum RequestActionRole: String, Sendable, Equatable, CaseIterable {
    /// The expected answer. A card draws only its first primary action in the accent colour.
    case primary
    case standard
    case quiet
}

/// One answer to a request.
@available(macOS 14, *)
public struct RequestAction: Identifiable, Sendable, Equatable {
    public let id: String
    public let title: String
    public let role: RequestActionRole
    /// Why the action cannot be used yet. The card disables the action and shows this sentence.
    public let unavailableReason: String?

    public init(id: String, title: String, role: RequestActionRole = .standard, unavailableReason: String? = nil) {
        self.id = id
        self.title = title
        self.role = role
        self.unavailableReason = unavailableReason
    }
}

/// A question that waits for the person, already worded by the caller.
@available(macOS 14, *)
public struct RequestPrompt: Identifiable, Sendable, Equatable {
    public let id: String
    public let statusText: String
    public let title: String
    /// Who asks.
    public let asker: String?
    public let message: String?
    /// The exact text the answer is about, such as a command. Every part of it can be paged to.
    public let preview: ToolStepOutput?
    public let actions: [RequestAction]

    public init(
        id: String, statusText: String = "Needs your answer", title: String, asker: String? = nil,
        message: String? = nil, preview: ToolStepOutput? = nil, actions: [RequestAction]
    ) {
        self.id = id
        self.statusText = statusText
        self.title = title
        self.asker = asker
        self.message = message
        self.preview = preview
        self.actions = actions
    }

    func variant(of action: RequestAction) -> ButtonVariant {
        switch action.role {
        case .primary: actions.first { $0.role == .primary }?.id == action.id ? .primary : .default
        case .standard: .default
        case .quiet: .quiet
        }
    }

    /// Each reason once, in the order of the actions.
    var unavailableReasons: [String] {
        actions.compactMap(\.unavailableReason).reduce(into: []) { reasons, reason in
            if !reasons.contains(reason) { reasons.append(reason) }
        }
    }
}

/// A request that waits for the person, for the space between a transcript and its composer.
///
/// The card only draws the request and reports the chosen action. It proves nothing about who asks and grants
/// nothing: the owner must check the answer before acting on it. A host that needs consent no plugin can imitate
/// must draw its own card. No action answers to Return, so a person who is typing cannot approve by accident.
@available(macOS 14, *)
public struct RequestCard<Content: View>: InspectableComponent {
    private let prompt: RequestPrompt
    private let onAction: (RequestAction.ID) -> Void
    private let content: Content
    @Environment(\.workshopTheme) private var theme

    /// - Parameters:
    ///   - prompt: What to ask and the answers to offer.
    ///   - onAction: Receives the id of the chosen action.
    ///   - content: Inputs between the question and its actions. The caller owns their state.
    public init(
        prompt: RequestPrompt, onAction: @escaping (RequestAction.ID) -> Void, @ViewBuilder content: () -> Content
    ) {
        self.prompt = prompt
        self.onAction = onAction
        self.content = content()
    }

    public var componentDescriptor: ComponentDescriptor {
        ComponentDescriptor(
            id: "organism.request-card.\(prompt.id)",
            name: "RequestCard",
            atomicLevel: .organism,
            kind: .panel,
            properties: [ComponentProperty(name: "actions", value: "\(prompt.actions.count)", group: "content")]
        )
    }

    public var componentBody: some View {
        VStack(alignment: .leading, spacing: theme.space.s2) {
            StatusLight(state: .warn, word: prompt.statusText)
            Text(verbatim: prompt.title)
                .font(theme.font(\.ui, weight: .semibold))
                .foregroundStyle(theme.color(\.text100))
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            if let asker = prompt.asker { caption("Asked by \(asker)") }
            if let message = prompt.message {
                Text(verbatim: message)
                    .font(theme.font(\.small))
                    .foregroundStyle(theme.color(\.text200))
                    .fixedSize(horizontal: false, vertical: true)
            }
            // Short pages keep the actions on screen, even in a narrow panel.
            if let preview = prompt.preview { ToolOutputView(output: preview, rows: 6, columns: 36) }
            content
            // The actions stack when they do not fit in a row, and wrap their words when a title is too long.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: theme.space.s2) { buttons(wraps: false) }
                VStack(alignment: .leading, spacing: theme.space.s2) { buttons(wraps: false) }
                VStack(alignment: .leading, spacing: theme.space.s2) { buttons(wraps: true) }
            }
            ForEach(prompt.unavailableReasons, id: \.self) { caption($0) }
        }
        .padding(theme.space.s3)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(theme.color(\.bg200))
        .surfaceBorder(theme.colors.line200)
        .overlay(alignment: .leading) { Rectangle().fill(theme.color(\.warning)).frame(width: theme.space.s0_5) }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("\(prompt.statusText): \(prompt.title)")
        // Another request starts fresh, so no page or draft carries over to it.
        .id(prompt.id)
    }

    private func buttons(wraps: Bool) -> some View {
        ForEach(prompt.actions) { action in
            Button { onAction(action.id) } label: { Text(verbatim: action.title) }
                .buttonStyle(RequestActionStyle(variant: prompt.variant(of: action), wrapsLabel: wraps))
                .disabled(action.unavailableReason != nil)
                .accessibilityHint(action.unavailableReason ?? "")
        }
    }

    private func caption(_ text: String) -> some View {
        Text(verbatim: text)
            .font(theme.font(\.caption))
            .foregroundStyle(theme.color(\.text300))
            .fixedSize(horizontal: false, vertical: true)
    }
}

@available(macOS 14, *)
extension RequestCard where Content == EmptyView {
    public init(prompt: RequestPrompt, onAction: @escaping (RequestAction.ID) -> Void) {
        self.init(prompt: prompt, onAction: onAction) { EmptyView() }
    }
}

/// The small Workshop button, which can also wrap a title that is wider than its card.
@available(macOS 14, *)
private struct RequestActionStyle: ButtonStyle {
    let variant: ButtonVariant
    let wrapsLabel: Bool

    func makeBody(configuration: Configuration) -> some View {
        WorkshopButtonBody(
            label: configuration.label, isPressed: configuration.isPressed, variant: variant, size: .small,
            wrapsLabel: wrapsLabel)
    }
}
