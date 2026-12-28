import Foundation
import SwiftUI
import UIBase
import WorkshopTheme
import WorkshopUI

// MARK: - 1. Checklist (Organism)

/// Single triage/review checklist item.
public struct PanelChecklistItem: Identifiable, Sendable, Equatable, Codable {
    public let id: String
    public let label: String
    public let detail: String?
    public let checked: Bool
    public let categoryTag: String?
    public let tone: PolyglotTone?

    public init(
        id: String,
        label: String,
        detail: String? = nil,
        checked: Bool = false,
        categoryTag: String? = nil,
        tone: PolyglotTone? = nil
    ) {
        self.id = id
        self.label = label
        self.detail = detail
        self.checked = checked
        self.categoryTag = categoryTag
        self.tone = tone
    }
}

/// Strictly typed model for `PanelChecklistView`.
public struct PanelChecklistModel: Sendable, Equatable, Codable {
    public let title: String?
    public let items: [PanelChecklistItem]
    public let allowBulkActions: Bool
    public let actionLabel: String?

    public init(
        title: String? = nil,
        items: [PanelChecklistItem],
        allowBulkActions: Bool = true,
        actionLabel: String? = nil
    ) {
        self.title = title
        self.items = items
        self.allowBulkActions = allowBulkActions
        self.actionLabel = actionLabel
    }

    public static func from(node: PolyglotPanelNode) -> PanelChecklistModel {
        let props = node.props ?? [:]
        let rawItems = props["items"]?.arrayValue ?? []
        let items: [PanelChecklistItem] = rawItems.enumerated().compactMap { index, entry in
            if let obj = entry.objectValue {
                let id = obj["id"]?.stringValue ?? "item-\(index)"
                let label = obj["label"]?.stringValue ?? obj["title"]?.stringValue ?? id
                let detail = obj["detail"]?.stringValue ?? obj["subtitle"]?.stringValue
                let checked = obj["checked"]?.boolValue ?? obj["done"]?.boolValue ?? false
                let tag = obj["categoryTag"]?.stringValue ?? obj["tag"]?.stringValue
                let tone = obj["tone"]?.stringValue.flatMap(PolyglotTone.parse)
                return PanelChecklistItem(
                    id: id,
                    label: label,
                    detail: detail,
                    checked: checked,
                    categoryTag: tag,
                    tone: tone
                )
            }
            if let text = entry.stringValue, !text.isEmpty {
                return PanelChecklistItem(id: "item-\(index)", label: text)
            }
            return nil
        }
        return PanelChecklistModel(
            title: node.title ?? props["title"]?.stringValue,
            items: items,
            allowBulkActions: props["allowBulkActions"]?.boolValue ?? true,
            actionLabel: props["actionLabel"]?.stringValue
        )
    }
}

/// Pure, testable state reducer for `PanelChecklistView`.
public struct PanelChecklistState: Sendable, Equatable {
    public var checkedIDs: Set<String>
    public let itemIDs: [String]

    public init(items: [PanelChecklistItem]) {
        self.itemIDs = items.map(\.id)
        self.checkedIDs = Set(items.filter(\.checked).map(\.id))
    }

    public var completedCount: Int {
        itemIDs.filter { checkedIDs.contains($0) }.count
    }

    public var totalCount: Int { itemIDs.count }

    public var progress: Double {
        guard totalCount > 0 else { return 0 }
        return Double(completedCount) / Double(totalCount)
    }

    public var isAllSelected: Bool {
        totalCount > 0 && completedCount == totalCount
    }

    public var isEmptySelection: Bool {
        completedCount == 0
    }

    public mutating func toggle(_ id: String) {
        if checkedIDs.contains(id) {
            checkedIDs.remove(id)
        } else if itemIDs.contains(id) {
            checkedIDs.insert(id)
        }
    }

    public mutating func selectAll() {
        checkedIDs = Set(itemIDs)
    }

    public mutating func clearAll() {
        checkedIDs.removeAll()
    }

    public func interactionPayload() -> [String: PolyglotJSONValue] {
        [
            "checkedIDs": .array(itemIDs.filter { checkedIDs.contains($0) }.map(PolyglotJSONValue.string)),
            "completedCount": .int(completedCount),
            "totalCount": .int(totalCount),
        ]
    }
}

/// Interactive triage/review checklist with clean checkmarks (zero strikethrough per Anti-AI-Slop rules),
/// progress summary, select-all/clear actions, and command dispatch support.
public struct PanelChecklistView: InspectableComponent {
    @Environment(\.workshopTheme) private var theme

    public let node: PolyglotPanelNode
    public let model: PanelChecklistModel
    public let store: PanelProjectionStore
    public let onDispatchAsync: (@MainActor (PanelCommandTrigger, [String: PolyglotJSONValue], String?) async -> PanelCommandExecutionResult?)?
    public let onCancelConfirmation: (@MainActor (String) -> Void)?
    public let onInteract: ((String, String, [String: PolyglotJSONValue]) -> Void)?

    @State private var state: PanelChecklistState
    @State private var lastCommandResult: PanelCommandExecutionResult?
    @State private var pendingConfirmation: PanelPendingConfirmationState?

    public init(
        node: PolyglotPanelNode,
        store: PanelProjectionStore = PanelProjectionStore(),
        onDispatchAsync: (@MainActor (PanelCommandTrigger, [String: PolyglotJSONValue], String?) async -> PanelCommandExecutionResult?)? = nil,
        onCancelConfirmation: (@MainActor (String) -> Void)? = nil,
        onInteract: ((String, String, [String: PolyglotJSONValue]) -> Void)? = nil
    ) {
        self.node = node
        let parsed = PanelChecklistModel.from(node: node)
        self.model = parsed
        self.store = store
        self.onDispatchAsync = onDispatchAsync
        self.onCancelConfirmation = onCancelConfirmation
        self.onInteract = onInteract
        self._state = State(initialValue: PanelChecklistState(items: parsed.items))
    }

    public var componentDescriptor: ComponentDescriptor {
        ComponentDescriptor(
            id: "organism.panel-checklist.\(node.id)",
            name: model.title ?? "Checklist",
            atomicLevel: .organism,
            kind: .control
        )
    }

    public var componentBody: some View {
        VStack(alignment: .leading, spacing: theme.space.s2) {
            HStack(alignment: .firstTextBaseline, spacing: theme.space.s2) {
                if let title = model.title, !title.isEmpty {
                    Text(verbatim: title)
                        .font(theme.font(\.small, weight: .semibold))
                        .foregroundStyle(theme.colors.text100.color)
                        .lineLimit(1)
                }
                Spacer(minLength: theme.space.s1)
                Text(verbatim: "\(state.completedCount) / \(state.totalCount) completed")
                    .font(theme.monospaced(\.caption))
                    .foregroundStyle(theme.colors.text300.color)
            }

            if state.totalCount > 0 {
                ProgressBar(
                    value: state.progress,
                    tone: state.isAllSelected ? .success : .accent,
                    accessibilityLabel: "\(model.title ?? "Checklist") progress"
                )
            }

            if model.allowBulkActions && model.items.count > 1 {
                HStack(spacing: theme.space.s2) {
                    Button("Select all") {
                        state.selectAll()
                        emitChange(event: "bulkChecklist")
                    }
                    .buttonStyle(.workshop(.quiet, size: .small))
                    .disabled(state.isAllSelected)

                    Button("Clear") {
                        state.clearAll()
                        emitChange(event: "bulkChecklist")
                    }
                    .buttonStyle(.workshop(.quiet, size: .small))
                    .disabled(state.isEmptySelection)

                    Spacer(minLength: 0)
                }
            }

            if model.items.isEmpty {
                Text(verbatim: "No checklist items.")
                    .font(theme.font(\.caption))
                    .foregroundStyle(theme.colors.text300.color)
            } else {
                VStack(alignment: .leading, spacing: theme.space.s1_5) {
                    ForEach(model.items) { item in
                        let isChecked = state.checkedIDs.contains(item.id)
                        checklistRow(item: item, isChecked: isChecked)
                    }
                }
            }

            if let actionLabel = model.actionLabel, !actionLabel.isEmpty {
                HStack(spacing: theme.space.s2) {
                    Button(actionLabel) {
                        submitChecklist()
                    }
                    .buttonStyle(.workshop(.primary, size: .small))
                    Spacer(minLength: 0)
                }
            }

            if lastCommandResult != nil || pendingConfirmation != nil {
                PanelCommandFeedbackBar(
                    nodeID: node.id,
                    result: lastCommandResult,
                    pendingConfirmation: pendingConfirmation,
                    onConfirm: { confirmPending() },
                    onCancel: {
                        if let token = pendingConfirmation?.token {
                            onCancelConfirmation?(token)
                        }
                        pendingConfirmation = nil
                        lastCommandResult = nil
                    }
                )
            }
        }
        .padding(theme.space.s3)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: theme.radius.md)
                .fill(theme.colors.bg100.color)
        )
        .overlay(
            RoundedRectangle(cornerRadius: theme.radius.md)
                .stroke(theme.colors.line200.color, lineWidth: 1)
        )
    }

    private func checklistRow(item: PanelChecklistItem, isChecked: Bool) -> some View {
        Button {
            state.toggle(item.id)
            emitChange(event: "toggleChecklistItem", toggledID: item.id, toggledValue: state.checkedIDs.contains(item.id))
        } label: {
            HStack(alignment: .top, spacing: theme.space.s2) {
                Image(systemName: isChecked ? "checkmark.square.fill" : "square")
                    .font(theme.font(\.body))
                    .foregroundStyle(isChecked ? theme.colors.success.color : theme.colors.text300.color)
                    .padding(.top, 1)
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 2) {
                    // Clean legible completion state: muted color + check icon, NEVER strikethrough.
                    Text(verbatim: item.label)
                        .font(theme.font(\.small, weight: isChecked ? .regular : .medium))
                        .foregroundStyle(isChecked ? theme.colors.text200.color : theme.colors.text100.color)
                        .fixedSize(horizontal: false, vertical: true)
                    if let detail = item.detail, !detail.isEmpty {
                        Text(verbatim: detail)
                            .font(theme.font(\.caption))
                            .foregroundStyle(theme.colors.text300.color)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }

                Spacer(minLength: theme.space.s1)

                if let categoryTag = item.categoryTag, !categoryTag.isEmpty {
                    Tag(categoryTag, tone: (item.tone ?? .neutral).tagTone, preserveCase: true)
                }
            }
            .contentShape(Rectangle())
            .padding(.vertical, 2)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(item.label), \(isChecked ? "completed" : "not completed")")
    }

    private func emitChange(event: String, toggledID: String? = nil, toggledValue: Bool? = nil) {
        var payload = state.interactionPayload()
        if let toggledID {
            payload["itemID"] = .string(toggledID)
        }
        if let toggledValue {
            payload["checked"] = .bool(toggledValue)
        }
        if let binding = node.binding {
            let slot = store.slot(for: binding.projectionKey)
            var merged = slot.value.objectValue ?? [:]
            merged["checkedIDs"] = payload["checkedIDs"]
            merged["completedCount"] = payload["completedCount"]
            merged["totalCount"] = payload["totalCount"]
            store.apply(PanelProjectionPatch(
                projectionKey: binding.projectionKey,
                revision: slot.revision + 1,
                value: merged
            ))
        }
        onInteract?(node.id, event, payload)
    }

    private func submitChecklist() {
        let payload = state.interactionPayload()
        onInteract?(node.id, "submitChecklist", payload)
        guard let command = node.command, let onDispatchAsync else { return }
        Task { @MainActor in
            if let result = await onDispatchAsync(command, payload, nil) {
                applyResult(result, trigger: command, arguments: payload)
            }
        }
    }

    private func applyResult(
        _ result: PanelCommandExecutionResult,
        trigger: PanelCommandTrigger,
        arguments: [String: PolyglotJSONValue]
    ) {
        lastCommandResult = result
        if result.status == .confirmationRequired {
            pendingConfirmation = PanelPendingConfirmationState(
                trigger: trigger,
                arguments: arguments,
                token: result.confirmationToken,
                prompt: result.message
            )
        } else {
            pendingConfirmation = nil
        }
    }

    private func confirmPending() {
        guard let pending = pendingConfirmation, let onDispatchAsync else { return }
        pendingConfirmation = nil
        Task { @MainActor in
            if let result = await onDispatchAsync(pending.trigger, pending.arguments, pending.token) {
                applyResult(result, trigger: pending.trigger, arguments: pending.arguments)
            }
        }
    }
}

// MARK: - 2. Stepper / Wizard (Organism)

/// Single step specification in a guided `PanelStepperView`.
public struct PanelStepperStep: Identifiable, Sendable, Equatable, Codable {
    public let id: String
    public let title: String
    public let subtitle: String?
    public let summary: String?
    public let fields: [PanelFormFieldSpec]
    public let optional: Bool

    public init(
        id: String,
        title: String,
        subtitle: String? = nil,
        summary: String? = nil,
        fields: [PanelFormFieldSpec] = [],
        optional: Bool = false
    ) {
        self.id = id
        self.title = title
        self.subtitle = subtitle
        self.summary = summary
        self.fields = fields
        self.optional = optional
    }
}

/// Strictly typed model for `PanelStepperView`.
public struct PanelStepperModel: Sendable, Equatable, Codable {
    public let title: String?
    public let steps: [PanelStepperStep]
    public let initialStepIndex: Int
    public let previousLabel: String
    public let nextLabel: String
    public let finishLabel: String

    public init(
        title: String? = nil,
        steps: [PanelStepperStep],
        initialStepIndex: Int = 0,
        previousLabel: String = "Previous Step",
        nextLabel: String = "Next",
        finishLabel: String = "Complete"
    ) {
        self.title = title
        self.steps = steps
        self.initialStepIndex = steps.isEmpty ? 0 : max(0, min(initialStepIndex, steps.count - 1))
        self.previousLabel = previousLabel
        self.nextLabel = nextLabel
        self.finishLabel = finishLabel
    }

    public static func from(node: PolyglotPanelNode) -> PanelStepperModel {
        let props = node.props ?? [:]
        var steps: [PanelStepperStep] = []
        if let rawSteps = props["steps"]?.arrayValue {
            for (index, entry) in rawSteps.enumerated() {
                if let obj = entry.objectValue {
                    let id = obj["id"]?.stringValue ?? "step-\(index + 1)"
                    let title = obj["title"]?.stringValue ?? "Step \(index + 1)"
                    let subtitle = obj["subtitle"]?.stringValue
                    let summary = obj["summary"]?.stringValue ?? obj["text"]?.stringValue
                    let optional = obj["optional"]?.boolValue ?? false
                    let fields: [PanelFormFieldSpec]
                    if let rawFields = obj["fields"]?.arrayValue,
                       let data = try? JSONEncoder().encode(rawFields),
                       let decoded = try? JSONDecoder().decode([PanelFormFieldSpec].self, from: data) {
                        fields = decoded
                    } else {
                        fields = []
                    }
                    steps.append(PanelStepperStep(
                        id: id,
                        title: title,
                        subtitle: subtitle,
                        summary: summary,
                        fields: fields,
                        optional: optional
                    ))
                } else if let text = entry.stringValue, !text.isEmpty {
                    steps.append(PanelStepperStep(id: "step-\(index + 1)", title: text))
                }
            }
        }
        if steps.isEmpty, let children = node.children, !children.isEmpty {
            steps = children.enumerated().map { index, child in
                PanelStepperStep(
                    id: child.id,
                    title: child.title ?? "Step \(index + 1)",
                    summary: child.text
                )
            }
        }
        return PanelStepperModel(
            title: node.title ?? props["title"]?.stringValue,
            steps: steps,
            initialStepIndex: props["currentStep"]?.intValue ?? props["initialStep"]?.intValue ?? 0,
            previousLabel: props["previousLabel"]?.stringValue ?? "Previous Step",
            nextLabel: props["nextLabel"]?.stringValue ?? "Next",
            finishLabel: props["finishLabel"]?.stringValue ?? "Complete"
        )
    }
}

/// Pure, testable wizard navigation reducer enforcing Step 1 of N bounds.
public struct PanelStepperState: Sendable, Equatable {
    public private(set) var currentIndex: Int
    public let stepCount: Int
    public private(set) var isCompleted: Bool = false

    public init(stepCount: Int, initialIndex: Int = 0) {
        self.stepCount = max(0, stepCount)
        self.currentIndex = stepCount > 0 ? max(0, min(initialIndex, stepCount - 1)) : 0
    }

    public var stepPositionLabel: String {
        guard stepCount > 0 else { return "Step 0 of 0" }
        return "Step \(currentIndex + 1) of \(stepCount)"
    }

    /// Anti-AI-Slop wizard bound: Step 1 of N must NEVER expose an active Previous Step control.
    public var canGoPrevious: Bool {
        currentIndex > 0 && !isCompleted
    }

    public var isLastStep: Bool {
        stepCount <= 1 || currentIndex >= stepCount - 1
    }

    @discardableResult
    public mutating func goPrevious() -> Bool {
        guard canGoPrevious else { return false }
        currentIndex -= 1
        return true
    }

    @discardableResult
    public mutating func goNext(isCurrentStepValid: Bool) -> Bool {
        guard isCurrentStepValid, stepCount > 0 else { return false }
        if isLastStep {
            isCompleted = true
            return true
        }
        currentIndex += 1
        return true
    }
}

/// Multi-step guided Stepper / Wizard enforcing `Step 1 of N`, hiding `Previous Step` on Step 1,
/// surfacing inline validation cues whenever advancing is blocked, and firing completion commands.
public struct PanelStepperView: InspectableComponent {
    @Environment(\.workshopTheme) private var theme

    public let node: PolyglotPanelNode
    public let model: PanelStepperModel
    public let store: PanelProjectionStore
    public let dispatcher: (any PanelCommandDispatching)?
    public let registry: PanelNodeRendererRegistry
    public let onDispatchAsync: (@MainActor (PanelCommandTrigger, [String: PolyglotJSONValue], String?) async -> PanelCommandExecutionResult?)?
    public let onCancelConfirmation: (@MainActor (String) -> Void)?
    public let onInteract: ((String, String, [String: PolyglotJSONValue]) -> Void)?
    public let ownerPluginID: String?
    public let enforceConfirmForThirdParty: Bool

    @State private var stepperState: PanelStepperState
    @State private var textValues: [String: String]
    @State private var boolValues: [String: Bool]
    @State private var lastCommandResult: PanelCommandExecutionResult?
    @State private var pendingConfirmation: PanelPendingConfirmationState?

    public init(
        node: PolyglotPanelNode,
        store: PanelProjectionStore = PanelProjectionStore(),
        dispatcher: (any PanelCommandDispatching)? = nil,
        registry: PanelNodeRendererRegistry = .shared,
        onDispatchAsync: (@MainActor (PanelCommandTrigger, [String: PolyglotJSONValue], String?) async -> PanelCommandExecutionResult?)? = nil,
        onCancelConfirmation: (@MainActor (String) -> Void)? = nil,
        onInteract: ((String, String, [String: PolyglotJSONValue]) -> Void)? = nil,
        ownerPluginID: String? = nil,
        enforceConfirmForThirdParty: Bool = false
    ) {
        self.node = node
        let parsed = PanelStepperModel.from(node: node)
        self.model = parsed
        self.store = store
        self.dispatcher = dispatcher
        self.registry = registry
        self.onDispatchAsync = onDispatchAsync
        self.onCancelConfirmation = onCancelConfirmation
        self.onInteract = onInteract
        self.ownerPluginID = ownerPluginID
        self.enforceConfirmForThirdParty = enforceConfirmForThirdParty
        self._stepperState = State(initialValue: PanelStepperState(
            stepCount: parsed.steps.count,
            initialIndex: parsed.initialStepIndex
        ))
        var initialText: [String: String] = [:]
        var initialBool: [String: Bool] = [:]
        for step in parsed.steps {
            for field in step.fields {
                if let value = field.value {
                    initialText[field.id] = value
                } else if field.kind == .select, let first = field.options?.first {
                    initialText[field.id] = first.id
                }
                if let b = field.boolValue {
                    initialBool[field.id] = b
                }
            }
        }
        self._textValues = State(initialValue: initialText)
        self._boolValues = State(initialValue: initialBool)
    }

    public var componentDescriptor: ComponentDescriptor {
        ComponentDescriptor(
            id: "organism.panel-stepper.\(node.id)",
            name: model.title ?? "Stepper",
            atomicLevel: .organism,
            kind: .control
        )
    }

    private var currentStep: PanelStepperStep? {
        guard stepperState.currentIndex >= 0, stepperState.currentIndex < model.steps.count else {
            return nil
        }
        return model.steps[stepperState.currentIndex]
    }

    private var currentStepErrors: [String: String] {
        guard let step = currentStep else { return [:] }
        return PanelFormValidator.validate(fields: step.fields, textValues: textValues, boolValues: boolValues)
    }

    private var canProceed: Bool {
        currentStepErrors.isEmpty
    }

    public var componentBody: some View {
        VStack(alignment: .leading, spacing: theme.space.s2_5) {
            HStack(alignment: .firstTextBaseline, spacing: theme.space.s2) {
                if let title = model.title, !title.isEmpty {
                    Text(verbatim: title)
                        .font(theme.font(\.small, weight: .semibold))
                        .foregroundStyle(theme.colors.text100.color)
                }
                Spacer(minLength: theme.space.s1)
                if !model.steps.isEmpty {
                    Text(verbatim: stepperState.stepPositionLabel)
                        .font(theme.monospaced(\.caption))
                        .foregroundStyle(theme.colors.text300.color)
                }
            }

            if !model.steps.isEmpty {
                stepIndicatorStrip
            }

            if let step = currentStep {
                VStack(alignment: .leading, spacing: theme.space.s2) {
                    Text(verbatim: step.title)
                        .font(theme.font(\.body, weight: .semibold))
                        .foregroundStyle(theme.colors.text100.color)

                    if let subtitle = step.subtitle, !subtitle.isEmpty {
                        Text(verbatim: subtitle)
                            .font(theme.font(\.caption))
                            .foregroundStyle(theme.colors.text200.color)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    if let summary = step.summary, !summary.isEmpty, (node.children?.isEmpty ?? true) {
                        Text(verbatim: summary)
                            .font(theme.font(\.small))
                            .foregroundStyle(theme.colors.text200.color)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    if let children = node.children, stepperState.currentIndex < children.count {
                        PolyglotPanelNodeView(
                            node: children[stepperState.currentIndex],
                            store: store,
                            dispatcher: dispatcher,
                            registry: registry,
                            onInteract: onInteract,
                            ownerPluginID: ownerPluginID,
                            enforceConfirmForThirdParty: enforceConfirmForThirdParty
                        )
                    }

                    ForEach(step.fields) { field in
                        stepFieldView(field)
                    }
                }

                HStack(alignment: .center, spacing: theme.space.s2) {
                    if stepperState.canGoPrevious {
                        Button(model.previousLabel) {
                            stepperState.goPrevious()
                            onInteract?(node.id, "stepperChange", ["stepIndex": .int(stepperState.currentIndex)])
                        }
                        .buttonStyle(.workshop(.default, size: .small))
                    }

                    Button(stepperState.isLastStep ? model.finishLabel : model.nextLabel) {
                        advanceOrComplete()
                    }
                    .buttonStyle(.workshop(.primary, size: .small))
                    .disabled(!canProceed)

                    if let firstError = currentStepErrors.values.sorted().first {
                        Text(verbatim: firstError)
                            .font(theme.font(\.caption))
                            .foregroundStyle(theme.colors.rose.color)
                            .lineLimit(2)
                    } else if stepperState.isCompleted {
                        HStack(spacing: theme.space.s1) {
                            Image(systemName: "checkmark.circle.fill")
                                .font(theme.font(\.caption))
                                .foregroundStyle(theme.colors.success.color)
                            Text(verbatim: "Completed")
                                .font(theme.font(\.caption))
                                .foregroundStyle(theme.colors.text200.color)
                        }
                    }

                    Spacer(minLength: 0)
                }
            } else {
                Text(verbatim: "No steps defined.")
                    .font(theme.font(\.caption))
                    .foregroundStyle(theme.colors.text300.color)
            }

            if lastCommandResult != nil || pendingConfirmation != nil {
                PanelCommandFeedbackBar(
                    nodeID: node.id,
                    result: lastCommandResult,
                    pendingConfirmation: pendingConfirmation,
                    onConfirm: { confirmPending() },
                    onCancel: {
                        if let token = pendingConfirmation?.token {
                            onCancelConfirmation?(token)
                        }
                        pendingConfirmation = nil
                        lastCommandResult = nil
                    }
                )
            }
        }
        .padding(theme.space.s3)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: theme.radius.md)
                .fill(theme.colors.bg100.color)
        )
        .overlay(
            RoundedRectangle(cornerRadius: theme.radius.md)
                .stroke(theme.colors.line200.color, lineWidth: 1)
        )
    }

    private var stepIndicatorStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: theme.space.s2) {
                ForEach(Array(model.steps.enumerated()), id: \.element.id) { idx, step in
                    let isDone = idx < stepperState.currentIndex || stepperState.isCompleted
                    let isCurrent = idx == stepperState.currentIndex && !stepperState.isCompleted
                    HStack(spacing: theme.space.s1) {
                        if isDone {
                            Image(systemName: "checkmark.circle.fill")
                                .font(theme.font(\.caption))
                                .foregroundStyle(theme.colors.success.color)
                        } else {
                            Text(verbatim: "\(idx + 1)")
                                .font(theme.monospaced(\.axis, weight: .semibold))
                                .foregroundStyle(isCurrent ? theme.colors.accentText.color : theme.colors.text300.color)
                                .frame(width: 16, height: 16)
                                .background(
                                    Circle()
                                        .fill(isCurrent ? theme.colors.accentSoft.color : theme.colors.bg200.color)
                                )
                        }
                        Text(verbatim: step.title)
                            .font(theme.font(\.caption, weight: isCurrent ? .semibold : .regular))
                            .foregroundStyle(isCurrent ? theme.colors.text100.color : theme.colors.text200.color)
                            .lineLimit(1)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func stepFieldView(_ field: PanelFormFieldSpec) -> some View {
        let error = currentStepErrors[field.id]
        switch field.kind {
        case .text:
            FormField(
                label: field.label,
                isRequired: field.required,
                hint: field.hint,
                validation: error.map { .invalid($0) } ?? .idle
            ) {
                TextInput(
                    field.placeholder ?? field.label,
                    text: Binding(
                        get: { textValues[field.id] ?? "" },
                        set: { textValues[field.id] = $0 }
                    )
                )
            }
        case .select:
            FormField(
                label: field.label,
                isRequired: field.required,
                hint: field.hint,
                validation: error.map { .invalid($0) } ?? .idle
            ) {
                Picker(
                    field.label,
                    selection: Binding(
                        get: { textValues[field.id] ?? field.options?.first?.id ?? "" },
                        set: { textValues[field.id] = $0 }
                    )
                ) {
                    ForEach(field.options ?? []) { option in
                        Text(verbatim: option.label).tag(option.id)
                    }
                }
                .labelsHidden()
            }
        case .toggle:
            FormField(
                label: field.label,
                isRequired: field.required,
                hint: field.hint,
                validation: error.map { .invalid($0) } ?? .idle
            ) {
                ToggleRow(
                    field.label,
                    isOn: Binding(
                        get: { boolValues[field.id] ?? false },
                        set: { boolValues[field.id] = $0 }
                    )
                )
            }
        }
    }

    private func collectedValues() -> [String: PolyglotJSONValue] {
        var payload: [String: PolyglotJSONValue] = [
            "stepIndex": .int(stepperState.currentIndex),
            "stepCount": .int(stepperState.stepCount),
        ]
        for step in model.steps {
            for field in step.fields {
                switch field.kind {
                case .text, .select:
                    payload[field.id] = .string(textValues[field.id] ?? "")
                case .toggle:
                    payload[field.id] = .bool(boolValues[field.id] ?? false)
                }
            }
        }
        return payload
    }

    private func advanceOrComplete() {
        let wasLast = stepperState.isLastStep
        guard stepperState.goNext(isCurrentStepValid: canProceed) else { return }
        let payload = collectedValues()
        if wasLast {
            onInteract?(node.id, "completeStepper", payload)
            if let command = node.command, let onDispatchAsync {
                Task { @MainActor in
                    if let result = await onDispatchAsync(command, payload, nil) {
                        applyResult(result, trigger: command, arguments: payload)
                    }
                }
            }
        } else {
            onInteract?(node.id, "stepperChange", payload)
        }
    }

    private func applyResult(
        _ result: PanelCommandExecutionResult,
        trigger: PanelCommandTrigger,
        arguments: [String: PolyglotJSONValue]
    ) {
        lastCommandResult = result
        if result.status == .confirmationRequired {
            pendingConfirmation = PanelPendingConfirmationState(
                trigger: trigger,
                arguments: arguments,
                token: result.confirmationToken,
                prompt: result.message
            )
        } else {
            pendingConfirmation = nil
        }
    }

    private func confirmPending() {
        guard let pending = pendingConfirmation, let onDispatchAsync else { return }
        pendingConfirmation = nil
        Task { @MainActor in
            if let result = await onDispatchAsync(pending.trigger, pending.arguments, pending.token) {
                applyResult(result, trigger: pending.trigger, arguments: pending.arguments)
            }
        }
    }
}

// MARK: - 3. KeyValue Grid (Molecule)

/// Single technical-casing-preserving key/value entry.
public struct PanelKeyValueItem: Identifiable, Sendable, Equatable, Codable {
    public let id: String
    public let key: String
    public let value: String
    public let monospaced: Bool
    public let tone: PolyglotTone?
    public let copyable: Bool

    public init(
        id: String,
        key: String,
        value: String,
        monospaced: Bool = false,
        tone: PolyglotTone? = nil,
        copyable: Bool = false
    ) {
        self.id = id
        self.key = key
        self.value = value
        self.monospaced = monospaced
        self.tone = tone
        self.copyable = copyable
    }
}

/// Strictly typed model for `PanelKeyValueView`.
public struct PanelKeyValueModel: Sendable, Equatable, Codable {
    public let title: String?
    public let items: [PanelKeyValueItem]
    public let columns: Int

    public init(title: String? = nil, items: [PanelKeyValueItem], columns: Int = 2) {
        self.title = title
        self.items = items
        self.columns = max(1, min(columns, 3))
    }

    public static func from(node: PolyglotPanelNode) -> PanelKeyValueModel {
        let props = node.props ?? [:]
        var items: [PanelKeyValueItem] = []
        if let rawItems = props["items"]?.arrayValue {
            for (index, entry) in rawItems.enumerated() {
                if let obj = entry.objectValue {
                    let key = obj["key"]?.displayString ?? obj["label"]?.displayString ?? "Field \(index + 1)"
                    let value = obj["value"]?.displayString ?? ""
                    let mono = obj["monospaced"]?.boolValue ?? Self.looksTechnical(value)
                    let tone = obj["tone"]?.stringValue.flatMap(PolyglotTone.parse)
                    let copyable = obj["copyable"]?.boolValue ?? false
                    items.append(PanelKeyValueItem(
                        id: obj["id"]?.stringValue ?? "kv-\(index)-\(key)",
                        key: key,
                        value: value,
                        monospaced: mono,
                        tone: tone,
                        copyable: copyable
                    ))
                }
            }
        } else if let pairs = props["pairs"]?.objectValue {
            for (index, key) in pairs.keys.sorted().enumerated() {
                let value = pairs[key]?.displayString ?? ""
                items.append(PanelKeyValueItem(
                    id: "kv-\(index)-\(key)",
                    key: key,
                    value: value,
                    monospaced: Self.looksTechnical(value)
                ))
            }
        }
        return PanelKeyValueModel(
            title: node.title ?? props["title"]?.stringValue,
            items: items,
            columns: props["columns"]?.intValue ?? 2
        )
    }

    private static func looksTechnical(_ value: String) -> Bool {
        value.contains("/") || value.contains("@") || value.hasPrefix("--") || value.contains("::")
    }
}

/// Scannable key-value property grid preserving technical casing verbatim and collapsing
/// cleanly to 1 column on narrow widths.
public struct PanelKeyValueView: InspectableComponent {
    @Environment(\.workshopTheme) private var theme

    public let node: PolyglotPanelNode
    public let model: PanelKeyValueModel

    @State private var containerWidth: CGFloat = 0

    public init(node: PolyglotPanelNode) {
        self.node = node
        self.model = PanelKeyValueModel.from(node: node)
    }

    public init(nodeID: String, model: PanelKeyValueModel) {
        self.node = PolyglotPanelNode(id: nodeID, kind: .keyValue, title: model.title)
        self.model = model
    }

    public var componentDescriptor: ComponentDescriptor {
        ComponentDescriptor(
            id: "molecule.panel-key-value.\(node.id)",
            name: model.title ?? "Properties",
            atomicLevel: .molecule,
            kind: .surface
        )
    }

    nonisolated public static func effectiveColumnCount(
        requested: Int,
        availableWidth: CGFloat
    ) -> Int {
        guard availableWidth > 0 else { return max(1, min(requested, 2)) }
        let fitting = max(1, Int((availableWidth / 210).rounded(.down)))
        return max(1, min(requested, fitting))
    }

    public var componentBody: some View {
        let colCount = Self.effectiveColumnCount(requested: model.columns, availableWidth: containerWidth)
        let columns = Array(
            repeating: GridItem(.flexible(minimum: 120), spacing: theme.space.s3, alignment: .topLeading),
            count: colCount
        )

        VStack(alignment: .leading, spacing: theme.space.s2) {
            if let title = model.title, !title.isEmpty {
                Text(verbatim: title)
                    .font(theme.font(\.small, weight: .semibold))
                    .foregroundStyle(theme.colors.text100.color)
            }

            if model.items.isEmpty {
                Text(verbatim: "No properties.")
                    .font(theme.font(\.caption))
                    .foregroundStyle(theme.colors.text300.color)
            } else {
                LazyVGrid(columns: columns, alignment: .leading, spacing: theme.space.s2) {
                    ForEach(model.items) { item in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(verbatim: item.key)
                                .font(theme.font(\.caption, weight: .medium))
                                .foregroundStyle(theme.colors.text300.color)
                                .lineLimit(1)
                                .truncationMode(.middle)
                            HStack(spacing: theme.space.s1) {
                                Text(verbatim: item.value)
                                    .font(item.monospaced ? theme.monospaced(\.caption) : theme.font(\.small))
                                    .foregroundStyle((item.tone ?? .primary).color(in: theme))
                                    .lineLimit(2)
                                    .truncationMode(.middle)
                                    .textSelection(.enabled)
                                Spacer(minLength: 0)
                                if item.copyable && !item.value.isEmpty {
                                    CopyButton(
                                        value: item.value,
                                        accessibilityName: item.key,
                                        clipboard: SystemClipboard.pasteboard()
                                    )
                                }
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
        }
        .padding(theme.space.s3)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: theme.radius.md)
                .fill(theme.colors.bg100.color)
        )
        .overlay(
            RoundedRectangle(cornerRadius: theme.radius.md)
                .stroke(theme.colors.line200.color, lineWidth: 1)
        )
        .onGeometryChange(for: CGFloat.self) { proxy in
            proxy.size.width
        } action: { newWidth in
            if newWidth > 0, abs(newWidth - containerWidth) >= 2 {
                containerWidth = newWidth
            }
        }
    }
}

// MARK: - 4. Progress & Radial Gauge (Molecule)

/// Display style for `PanelProgressView`.
public enum PanelProgressStyle: String, Sendable, Equatable, Codable, CaseIterable {
    case bar
    case radial

    public static func parse(_ raw: String) -> PanelProgressStyle {
        let normalized = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        switch normalized {
        case "radial", "gauge", "ring", "circular", "circle":
            return .radial
        default:
            return .bar
        }
    }
}

/// Strictly typed model for determinate/indeterminate progress bars and radial gauges.
public struct PanelProgressModel: Sendable, Equatable, Codable {
    public let title: String?
    public let label: String?
    public let value: Double?
    public let total: Double
    public let style: PanelProgressStyle
    public let tone: PolyglotTone?
    public let detail: String?
    public let warningThreshold: Double?
    public let dangerThreshold: Double?

    public init(
        title: String? = nil,
        label: String? = nil,
        value: Double? = nil,
        total: Double = 100,
        style: PanelProgressStyle = .bar,
        tone: PolyglotTone? = nil,
        detail: String? = nil,
        warningThreshold: Double? = nil,
        dangerThreshold: Double? = nil
    ) {
        self.title = title
        self.label = label
        self.value = value
        self.total = max(0.0001, total)
        self.style = style
        self.tone = tone
        self.detail = detail
        self.warningThreshold = warningThreshold
        self.dangerThreshold = dangerThreshold
    }

    public func resolvedFraction(boundValue: Double? = nil) -> Double? {
        guard let active = boundValue ?? value else { return nil }
        return max(0, min(1, active / total))
    }

    public func resolvedTone(fraction: Double?) -> PolyglotTone {
        if let fraction {
            if let dangerThreshold, fraction >= dangerThreshold {
                return .danger
            }
            if let warningThreshold, fraction >= warningThreshold {
                return .warning
            }
        }
        return tone ?? .accent
    }

    public static func from(node: PolyglotPanelNode) -> PanelProgressModel {
        let props = node.props ?? [:]
        let styleRaw = props["style"]?.stringValue ?? props["variant"]?.stringValue ?? "bar"
        let total = props["total"]?.doubleValue ?? props["max"]?.doubleValue ?? 100
        let rawVal = props["value"]?.doubleValue
        // If total is not explicitly set and value is in 0...1, treat as unit fraction.
        let effectiveTotal: Double
        if props["total"] == nil && props["max"] == nil, let rawVal, rawVal >= 0 && rawVal <= 1 {
            effectiveTotal = 1.0
        } else {
            effectiveTotal = total
        }
        return PanelProgressModel(
            title: node.title ?? props["title"]?.stringValue,
            label: props["label"]?.stringValue ?? node.text,
            value: rawVal,
            total: effectiveTotal,
            style: PanelProgressStyle.parse(styleRaw),
            tone: node.tone,
            detail: props["detail"]?.stringValue,
            warningThreshold: props["warningThreshold"]?.doubleValue,
            dangerThreshold: props["dangerThreshold"]?.doubleValue
        )
    }
}

/// Determinate or indeterminate progress bar and radial gauge with semantic threshold tones.
public struct PanelProgressView: InspectableComponent {
    @Environment(\.workshopTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public let node: PolyglotPanelNode
    public let model: PanelProgressModel
    public let store: PanelProjectionStore

    public init(node: PolyglotPanelNode, store: PanelProjectionStore = PanelProjectionStore()) {
        self.node = node
        self.model = PanelProgressModel.from(node: node)
        self.store = store
    }

    public init(nodeID: String, model: PanelProgressModel, store: PanelProjectionStore = PanelProjectionStore()) {
        self.node = PolyglotPanelNode(id: nodeID, kind: .progress, title: model.title, tone: model.tone)
        self.model = model
        self.store = store
    }

    public var componentDescriptor: ComponentDescriptor {
        ComponentDescriptor(
            id: "molecule.panel-progress.\(node.id)",
            name: model.title ?? model.label ?? "Progress",
            atomicLevel: .molecule,
            kind: .surface
        )
    }

    private var boundNumericValue: Double? {
        guard let binding = node.binding else { return nil }
        return store.resolve(binding)?.doubleValue
    }

    public var componentBody: some View {
        let fraction = model.resolvedFraction(boundValue: boundNumericValue)
        let activeTone = model.resolvedTone(fraction: fraction)
        let pctLabel = fraction.map { "\(Int(($0 * 100).rounded()))%" } ?? "In progress"
        let displayTitle = model.title ?? model.label ?? "Progress"

        Group {
            switch model.style {
            case .bar:
                VStack(alignment: .leading, spacing: theme.space.s1_5) {
                    HStack(alignment: .firstTextBaseline, spacing: theme.space.s2) {
                        Text(verbatim: displayTitle)
                            .font(theme.font(\.small, weight: .semibold))
                            .foregroundStyle(theme.colors.text100.color)
                            .lineLimit(1)
                        Spacer(minLength: theme.space.s1)
                        Text(verbatim: pctLabel)
                            .font(theme.monospaced(\.caption, weight: .medium))
                            .foregroundStyle(activeTone.color(in: theme))
                    }

                    progressBarAtom(fraction: fraction, tone: activeTone, label: displayTitle)

                    if let detail = model.detail, !detail.isEmpty {
                        Text(verbatim: detail)
                            .font(theme.font(\.caption))
                            .foregroundStyle(theme.colors.text300.color)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            case .radial:
                HStack(alignment: .center, spacing: theme.space.s3) {
                    ZStack {
                        if let fraction {
                            Circle()
                                .stroke(theme.colors.bg200.color, lineWidth: 6)
                            Circle()
                                .trim(from: 0, to: CGFloat(fraction))
                                .stroke(
                                    activeTone.color(in: theme),
                                    style: StrokeStyle(lineWidth: 6, lineCap: .round)
                                )
                                .rotationEffect(.degrees(-90))
                                .animation(
                                    reduceMotion ? nil : theme.animation(\.fast, reduceMotion: false),
                                    value: fraction
                                )
                            Text(verbatim: pctLabel)
                                .font(theme.monospaced(\.caption, weight: .semibold))
                                .foregroundStyle(theme.colors.text100.color)
                        } else {
                            spinnerAtom(tone: activeTone, label: displayTitle)
                        }
                    }
                    .frame(width: 54, height: 54)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(verbatim: displayTitle)
                            .font(theme.font(\.small, weight: .semibold))
                            .foregroundStyle(theme.colors.text100.color)
                        if let label = model.label, !label.isEmpty, label != displayTitle {
                            Text(verbatim: label)
                                .font(theme.font(\.caption))
                                .foregroundStyle(theme.colors.text200.color)
                        }
                        if let detail = model.detail, !detail.isEmpty {
                            Text(verbatim: detail)
                                .font(theme.font(\.caption))
                                .foregroundStyle(theme.colors.text300.color)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    Spacer(minLength: 0)
                }
            }
        }
        .padding(theme.space.s3)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: theme.radius.md)
                .fill(theme.colors.bg100.color)
        )
        .overlay(
            RoundedRectangle(cornerRadius: theme.radius.md)
                .stroke(theme.colors.line200.color, lineWidth: 1)
        )
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(displayTitle): \(pctLabel)")
    }

    @ViewBuilder
    private func progressBarAtom(fraction: Double?, tone: PolyglotTone, label: String) -> some View {
        switch tone {
        case .success:
            ProgressBar(value: fraction, tone: .success, accessibilityLabel: label)
        case .warning:
            ProgressBar(value: fraction, tone: .warning, accessibilityLabel: label)
        case .danger:
            ProgressBar(value: fraction, tone: .danger, accessibilityLabel: label)
        case .accent:
            ProgressBar(value: fraction, tone: .accent, accessibilityLabel: label)
        case .primary, .secondary, .neutral:
            ProgressBar(value: fraction, tone: .accent, accessibilityLabel: label)
        }
    }

    @ViewBuilder
    private func spinnerAtom(tone: PolyglotTone, label: String) -> some View {
        switch tone {
        case .success:
            ActivitySpinner(tone: .success, accessibilityLabel: label)
        case .warning:
            ActivitySpinner(tone: .warning, accessibilityLabel: label)
        case .danger:
            ActivitySpinner(tone: .danger, accessibilityLabel: label)
        case .accent, .primary, .secondary, .neutral:
            ActivitySpinner(tone: .accent, accessibilityLabel: label)
        }
    }
}
