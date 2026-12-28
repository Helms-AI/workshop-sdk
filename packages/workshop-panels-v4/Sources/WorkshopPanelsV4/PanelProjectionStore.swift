import Foundation
import Observation
import SwiftUI

/// Key-scoped `@MainActor @Observable` reactive projection slot for `ade/panel@0.4`.
///
/// Uses `Equatable` gating so mutating one projection key only wakes SwiftUI views bound
/// to that key, never triggering full panel re-renders on sibling components.
@MainActor
@Observable
public final class PanelProjectionSlot {
    public let projectionKey: String
    public private(set) var value: PolyglotJSONValue
    public private(set) var revision: Int

    @ObservationIgnored
    public private(set) var mutationCount: Int = 0

    public init(
        projectionKey: String,
        value: PolyglotJSONValue = .null,
        revision: Int = 0
    ) {
        self.projectionKey = projectionKey
        self.value = value
        self.revision = revision
    }

    @discardableResult
    public func apply(value newValue: PolyglotJSONValue, revision newRevision: Int) -> Bool {
        guard newRevision >= revision else { return false }
        guard value != newValue else {
            revision = newRevision
            return false
        }
        value = newValue
        revision = newRevision
        mutationCount += 1
        return true
    }
}

/// Reactive `ProjectionStore` read plane for declarative `ade/panel@0.4` panels.
///
/// Supports optional layering over a parent host store via `init(parent:)`:
/// - Reads to host projection keys (e.g. `workshop.*`, `plugin.*`) observe live parent `@Observable` slots read-only.
/// - Writes to local overlay keys (`$state`, `$state.*`, `a2ui.*`) stay isolated in the local overlay store and never mutate the parent.
/// - Attempting to write a host read-only key on a layered child store is refused (`false`) so parent projections remain protected.
@MainActor
@Observable
public final class PanelProjectionStore {
    @ObservationIgnored
    private let parent: PanelProjectionStore?

    @ObservationIgnored
    private var slots: [String: PanelProjectionSlot] = [:]

    public init(parent: PanelProjectionStore? = nil) {
        self.parent = parent
    }

    /// True when `projectionKey` addresses a host-owned read-only projection namespace.
    public nonisolated static func isHostReadOnlyKey(_ projectionKey: String) -> Bool {
        projectionKey.hasPrefix("workshop.")
            || projectionKey.hasPrefix("$workshop.")
            || projectionKey.hasPrefix("plugin.")
            || projectionKey.hasPrefix("$plugin.")
    }

    /// True when `projectionKey` addresses a surface-local mutable overlay namespace.
    public nonisolated static func isLocalOverlayKey(_ projectionKey: String) -> Bool {
        projectionKey == "$state"
            || projectionKey == "state"
            || projectionKey.hasPrefix("$state.")
            || projectionKey.hasPrefix("state.")
            || projectionKey.hasPrefix("a2ui.")
    }

    /// Returns the key-scoped `@Observable` slot for `projectionKey`, observing `parent` read-only
    /// for non-local keys when layered.
    public func slot(for projectionKey: String) -> PanelProjectionSlot {
        let normalized = Self.normalizeProjectionKey(projectionKey)
        if let existing = slots[normalized] {
            return existing
        }
        if let parent, !Self.isLocalOverlayKey(normalized) {
            return parent.slot(for: normalized)
        }
        return localSlot(for: normalized)
    }

    /// Applies an incremental patch to a single local projection key without touching sibling keys or `parent`.
    @discardableResult
    public func apply(_ patch: PanelProjectionPatch) -> Bool {
        let normalized = Self.normalizeProjectionKey(patch.projectionKey)
        if parent != nil && Self.isHostReadOnlyKey(normalized) {
            return false
        }
        return localSlot(for: normalized).apply(
            value: .object(patch.value),
            revision: patch.revision
        )
    }

    /// Merges key-value entries into the surface-local `$state` overlay without touching sibling fields or `parent`.
    @discardableResult
    public func updateLocalState(
        _ patch: [String: PolyglotJSONValue],
        key: String = "$state"
    ) -> Bool {
        let normalized = Self.normalizeProjectionKey(key)
        guard !patch.isEmpty, Self.isLocalOverlayKey(normalized) else { return false }
        let slot = localSlot(for: normalized)
        var merged = slot.value.objectValue ?? [:]
        for (field, value) in patch {
            merged[field] = value
        }
        return slot.apply(
            value: .object(merged),
            revision: slot.revision + 1
        )
    }

    /// Copies surface-local overlay slots (`$state`, `a2ui.*`) into `target` when re-parenting a view cache.
    public func copyLocalOverlay(into target: PanelProjectionStore) {
        for (key, slot) in slots where Self.isLocalOverlayKey(key) {
            if case .object(let dict) = slot.value {
                _ = target.apply(PanelProjectionPatch(
                    projectionKey: key,
                    revision: max(1, slot.revision),
                    value: dict
                ))
            }
        }
    }

    private func localSlot(for projectionKey: String) -> PanelProjectionSlot {
        if let existing = slots[projectionKey] {
            return existing
        }
        let created = PanelProjectionSlot(projectionKey: projectionKey)
        slots[projectionKey] = created
        return created
    }

    private static func normalizeProjectionKey(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.hasPrefix("$workshop.") {
            return String(trimmed.dropFirst())
        }
        if trimmed.hasPrefix("$plugin.") {
            return String(trimmed.dropFirst())
        }
        return trimmed
    }

    /// Applies multiple incremental patches in order.
    public func apply(_ patches: [PanelProjectionPatch]) {
        for patch in patches {
            apply(patch)
        }
    }

    /// Resolves a `PanelProjectionBinding` against its key-scoped slot.
    public func resolve(_ binding: PanelProjectionBinding) -> PolyglotJSONValue? {
        let currentSlot = slot(for: binding.projectionKey)
        guard currentSlot.value != .null else { return nil }
        return currentSlot.value.resolve(jsonPath: binding.jsonPath)
    }

    /// Resolves a `PanelProjectionBinding` as display text, falling back to `binding.fallbackText`.
    public func resolveText(_ binding: PanelProjectionBinding, default fallback: String) -> String {
        if let resolved = resolve(binding), resolved != .null {
            let text = resolved.displayString
            if !text.isEmpty { return text }
        }
        return binding.fallbackText ?? fallback
    }
}

/// Host-authorized `@helms-ai/ui-command@1` dispatcher for declarative panel triggers.
@MainActor
public protocol PanelCommandDispatching: AnyObject {
    func dispatch(
        trigger: PanelCommandTrigger,
        arguments: [String: PolyglotJSONValue],
        approvedByUser: Bool
    ) -> PanelCommandExecutionResult

    func dispatchAsync(
        trigger: PanelCommandTrigger,
        arguments: [String: PolyglotJSONValue],
        confirmationToken: String?
    ) async -> PanelCommandExecutionResult

    func cancelConfirmation(token: String)
}

public extension PanelCommandDispatching {
    func dispatchAsync(
        trigger: PanelCommandTrigger,
        arguments: [String: PolyglotJSONValue] = [:],
        confirmationToken: String? = nil
    ) async -> PanelCommandExecutionResult {
        let hasToken = !(confirmationToken?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true)
        return dispatch(
            trigger: trigger,
            arguments: arguments,
            approvedByUser: hasToken
        )
    }

    func cancelConfirmation(token: String) {}
}

/// Default host-authorized command dispatcher enforcing correlation IDs and `confirmRequired` gating.
@MainActor
@Observable
public final class HostAuthorizedPanelCommandDispatcher: PanelCommandDispatching {
    public typealias Executor = @MainActor (PanelCommandInvocationEnvelope) -> PanelCommandExecutionResult
    public typealias AsyncExecutor = @MainActor (PanelCommandInvocationEnvelope) async -> PanelCommandExecutionResult
    public typealias CancelConfirmationHandler = @MainActor (String) -> Void

    private struct IssuedLocalConfirmation: Equatable {
        let commandID: String
        let pluginID: String
        let arguments: [String: PolyglotJSONValue]
    }

    public private(set) var auditTrail: [PanelCommandInvocationEnvelope] = []
    public private(set) var lastResult: PanelCommandExecutionResult?

    @ObservationIgnored
    private var executor: Executor?

    @ObservationIgnored
    private var asyncExecutor: AsyncExecutor?

    @ObservationIgnored
    private var cancelConfirmationHandler: CancelConfirmationHandler?

    @ObservationIgnored
    private var issuedLocalConfirmations: [String: IssuedLocalConfirmation] = [:]

    @ObservationIgnored
    private var nextCorrelationSeq: Int = 0

    public init(
        executor: Executor? = nil,
        asyncExecutor: AsyncExecutor? = nil,
        cancelConfirmationHandler: CancelConfirmationHandler? = nil
    ) {
        self.executor = executor
        self.asyncExecutor = asyncExecutor
        self.cancelConfirmationHandler = cancelConfirmationHandler
    }

    public func setExecutor(_ executor: Executor?) {
        self.executor = executor
    }

    public func setAsyncExecutor(_ asyncExecutor: AsyncExecutor?) {
        self.asyncExecutor = asyncExecutor
    }

    public func setCancelConfirmationHandler(_ handler: CancelConfirmationHandler?) {
        self.cancelConfirmationHandler = handler
    }

    public func cancelConfirmation(token: String) {
        let trimmed = token.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        issuedLocalConfirmations.removeValue(forKey: trimmed)
        cancelConfirmationHandler?(trimmed)
    }

    public func dispatch(
        trigger: PanelCommandTrigger,
        arguments: [String: PolyglotJSONValue] = [:],
        approvedByUser: Bool = false
    ) -> PanelCommandExecutionResult {
        let envelope = makeEnvelope(
            trigger: trigger,
            arguments: arguments,
            approvedByUser: approvedByUser,
            confirmationToken: nil
        )
        auditTrail.append(envelope)

        if trigger.safety == .confirmRequired && !approvedByUser {
            let blocked = PanelCommandExecutionResult(
                correlationID: envelope.correlationID,
                commandID: trigger.commandID,
                status: .confirmationRequired,
                message: "Command \(trigger.commandID) requires explicit user confirmation.",
                confirmationToken: "confirm-\(envelope.correlationID)"
            )
            lastResult = blocked
            return blocked
        }

        let result: PanelCommandExecutionResult
        if let executor {
            result = executor(envelope)
        } else {
            result = PanelCommandExecutionResult(
                correlationID: envelope.correlationID,
                commandID: trigger.commandID,
                status: .executed,
                message: "Executed \(trigger.commandID)"
            )
        }
        lastResult = result
        return result
    }

    public func dispatchAsync(
        trigger: PanelCommandTrigger,
        arguments: [String: PolyglotJSONValue] = [:],
        confirmationToken: String? = nil
    ) async -> PanelCommandExecutionResult {
        let normalizedToken = confirmationToken?.trimmingCharacters(in: .whitespacesAndNewlines)
        let effectiveToken = (normalizedToken?.isEmpty ?? true) ? nil : normalizedToken
        let envelope = makeEnvelope(
            trigger: trigger,
            arguments: arguments,
            approvedByUser: effectiveToken != nil,
            confirmationToken: effectiveToken
        )
        auditTrail.append(envelope)

        if let asyncExecutor {
            let result = await asyncExecutor(envelope)
            lastResult = result
            return result
        }

        if trigger.safety == .confirmRequired {
            let validLocalToken: Bool
            if let token = effectiveToken,
               let record = issuedLocalConfirmations[token],
               record.commandID == trigger.commandID,
               record.pluginID == trigger.pluginID,
               record.arguments == envelope.arguments {
                issuedLocalConfirmations.removeValue(forKey: token)
                validLocalToken = true
            } else {
                validLocalToken = false
            }
            if !validLocalToken {
                let freshToken = "confirm-\(envelope.correlationID)"
                issuedLocalConfirmations = issuedLocalConfirmations.filter { $0.value.commandID != trigger.commandID }
                issuedLocalConfirmations[freshToken] = IssuedLocalConfirmation(
                    commandID: trigger.commandID,
                    pluginID: trigger.pluginID,
                    arguments: envelope.arguments
                )
                let blocked = PanelCommandExecutionResult(
                    correlationID: envelope.correlationID,
                    commandID: trigger.commandID,
                    status: .confirmationRequired,
                    message: "Command \(trigger.commandID) requires explicit user confirmation.",
                    confirmationToken: freshToken
                )
                lastResult = blocked
                return blocked
            }
        }

        let result: PanelCommandExecutionResult
        if let executor {
            result = executor(envelope)
        } else {
            result = PanelCommandExecutionResult(
                correlationID: envelope.correlationID,
                commandID: trigger.commandID,
                status: .executed,
                message: "Executed \(trigger.commandID)"
            )
        }
        lastResult = result
        return result
    }

    private func makeEnvelope(
        trigger: PanelCommandTrigger,
        arguments: [String: PolyglotJSONValue],
        approvedByUser: Bool,
        confirmationToken: String?
    ) -> PanelCommandInvocationEnvelope {
        nextCorrelationSeq += 1
        let correlationID = "panel-cmd-\(nextCorrelationSeq)"
        var mergedArgs = trigger.staticArguments ?? [:]
        for (key, value) in arguments {
            mergedArgs[key] = value
        }
        return PanelCommandInvocationEnvelope(
            correlationID: correlationID,
            commandID: trigger.commandID,
            pluginID: trigger.pluginID,
            surfaceID: trigger.surfaceID,
            safety: trigger.safety,
            arguments: mergedArgs,
            approvedByUser: approvedByUser,
            confirmationToken: confirmationToken
        )
    }
}

public extension EnvironmentValues {
    /// Host-authorized panel command dispatcher inherited by inline OpenUI, A2UI, and Tier-2 Canvas surfaces.
    @Entry var panelCommandDispatcher: (any PanelCommandDispatching)? = nil

    /// Live host projection store inherited read-only by inline OpenUI, A2UI, and Tier-2 Canvas surfaces.
    @Entry var panelProjectionStore: PanelProjectionStore? = nil
}
