import SwiftUI
import UIBase
import WorkshopTheme

/// A danger button that turns into an inline question with a confirming button and Cancel.
@available(macOS 14, *)
public struct DestructiveAction: InspectableComponent {
    private let text: DestructiveActionText
    private let onConfirm: () -> Void
    @Environment(\.workshopTheme) private var theme
    @State private var state: DestructiveActionState
    @FocusState private var isConfirmFocused: Bool

    public init(_ text: DestructiveActionText, onConfirm: @escaping () -> Void) {
        self.init(text, state: DestructiveActionState(), onConfirm: onConfirm)
    }

    init(_ text: DestructiveActionText, state: DestructiveActionState, onConfirm: @escaping () -> Void) {
        self.text = text
        self.onConfirm = onConfirm
        _state = State(initialValue: state)
    }

    public var componentDescriptor: ComponentDescriptor {
        ComponentDescriptor(
            id: "molecule.destructive-action.\(TextInput.slug(text.trigger))",
            name: "DestructiveAction (\(text.trigger))",
            atomicLevel: .molecule,
            kind: .control,
            properties: [
                ComponentProperty(
                    name: "phase",
                    value: state.phase == .idle ? "idle" : "confirming",
                    group: "state"
                )
            ]
        )
    }

    @ViewBuilder
    public var componentBody: some View {
        switch state.phase {
        case .idle:
            Button(text.trigger) { request() }
                .buttonStyle(.workshop(.destructive, size: .small))
        case .confirming:
            // On one line when the row has room; otherwise the question takes its own line above the buttons.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: theme.space.s2) {
                    question.fixedSize()
                    confirmButtons
                }
                VStack(alignment: .trailing, spacing: theme.space.s2) {
                    question
                        .multilineTextAlignment(.trailing)
                        .fixedSize(horizontal: false, vertical: true)
                    confirmButtons
                }
            }
            .onExitCommand { cancel() }
            .onAppear { isConfirmFocused = true }
            .accessibilityElement(children: .contain)
            .accessibilityLabel(text.question)
        }
    }

    private var question: some View {
        Text(text.question)
            .font(theme.font(\.small))
            .foregroundStyle(theme.color(\.text100))
    }

    private var confirmButtons: some View {
        HStack(spacing: theme.space.s2) {
            Button(text.confirm) { confirm() }
                .buttonStyle(.workshop(.destructive, size: .small))
                .focused($isConfirmFocused)
            Button(text.cancel) { cancel() }
                .buttonStyle(.workshop(.default, size: .small))
        }
    }

    private func request() {
        state.request()
    }

    private func cancel() {
        state.cancel()
    }

    private func confirm() {
        if state.confirm() == .perform {
            onConfirm()
        }
    }
}
