import Foundation
import SPIKernel
import Testing

@Suite("Local fixture providers")
struct LocalProviderTests {
    private struct Chat: AssistantChatProvider, AssistantDisplayValidatorProvider {
        let descriptor: SpiProviderDescriptor
        var capabilities: AssistantChatCapabilities { Wire.assistantChatCapabilities }
        func send(_ request: AssistantChatRequest) -> AsyncThrowingStream<AssistantChatEvent, Error> {
            AsyncThrowingStream { $0.finish() }
        }
        func reset(runID: String) async {}
        func ingest(_ events: [AssistantDisplayEvent]) async throws -> AssistantChatDisplaySnapshot {
            Wire.assistantChatDisplaySnapshot
        }
    }

    @Test func chatOverridesCannotReachOtherProviders() async throws {
        let low = Chat(descriptor: AssistantChatPort.makeDescriptor(id: "low", priority: 10))
        let high = Chat(descriptor: AssistantChatPort.makeDescriptor(id: "high", priority: 20, features: ["tools"]))
        let display = Chat(descriptor: AssistantChatPort.makeDescriptor(id: "render", contract: AssistantChatPort.displayContract))
        let first = AssistantChatPort(container: SpiContainer(), chatProviders: [low])
        let port = first.registering(chatProviders: [low, high], displayProviders: [display])
        #expect(first.activePlan().selected == [low.descriptor])
        #expect(port.activePlan().selected == [high.descriptor])
        #expect(port.displayPlan().selected == [display.descriptor])
        #expect(port.resolveChatProvider(explicitProviderID: "low")?.descriptor == low.descriptor)
        #expect(port.resolveChatProvider(explicitProviderID: "low", requiredFeatures: ["tools"]) == nil)
        #expect(port.resolveDisplayValidator(explicitProviderID: "missing") == nil)
        #expect(port.resolveDisplayValidator()?.descriptor == display.descriptor)
        #expect(port.resolveDisplayValidator(explicitProviderID: "render")?.descriptor == display.descriptor)
        let chat = try #require(port.resolveChatProvider())
        await chat.warm(modelID: "sample", effort: "medium")
        await chat.cancel(correlationID: "example")
        await chat.close()
    }

    private struct Companion: CompanionActionProvider, CompanionObserverProvider, CompanionCharacterProvider,
        CompanionMemoryProvider, CompanionBrainProvider, HotReloadProvider
    {
        let providerID: String
        let priority: Int
        let supportsInPlaceReload = false
        func characters() async -> [CompanionCharacterDescriptor] { [Wire.companionCharacterDescriptor] }
        func descriptors() async -> [CompanionActionDescriptor] {
            [.init(id: "send", title: "Send", summary: "Example", scope: .confirmFirst, providerID: providerID)]
        }
        func execute(_ invocation: CompanionActionInvocation) async -> CompanionActionResult { Wire.companionActionResult }
        func observe() async -> [CompanionAmbientSignal] { [Wire.companionAmbientSignal] }
        func decide(_ input: CompanionDecisionInput) async -> CompanionDecisionOutput { Wire.companionDecisionOutput }
        func store(_ draft: CompanionMemoryDraft) async -> CompanionMemoryEntry { Wire.companionMemoryEntry }
        func recall(_ query: CompanionMemoryQuery) async -> [CompanionMemoryEntry] { [Wire.companionMemoryEntry] }
        func dueReminders(at now: Date, triggerEvent: String?) async -> [CompanionMemoryEntry] { [Wire.companionMemoryEntry] }
        func completeReminder(id: String) async -> Bool { id == "sample" }
        func delete(id: String) async -> Bool { id == "sample" }
        func allMemories(limit: Int) async -> [CompanionMemoryEntry] { [Wire.companionMemoryEntry] }
        func latestSignal() async -> HotReloadUpdateSignal? { Wire.hotReloadUpdateSignal }
        func acknowledge(_ buildID: String) async {}
        func apply(_ signal: HotReloadUpdateSignal) async -> HotReloadApplyResult { .deferred(reason: "offline") }
    }

    private let first = Companion(providerID: "first", priority: 1)
    private let second = Companion(providerID: "second", priority: 2)

    @Test func companionSlots() async throws {
        let characters = CompanionCharacterPort(providers: [first, second])
        await characters.register(first)
        #expect(await characters.allCharacters() == [Wire.companionCharacterDescriptor])
        #expect(Set(CompanionCharacterRendererKind.allCases.map(\.label)).count == 5)
        let brain = CompanionBrainPort(providers: [first, second])
        await brain.register(first)
        #expect(await brain.activeProviderID() == "second")
        #expect(await brain.decide(Wire.companionDecisionInput) == Wire.companionDecisionOutput)
        await brain.unregister(providerID: "second")
        await brain.unregister(providerID: "first")
        let decision = await brain.decide(Wire.companionDecisionInput)
        #expect(!decision.shouldSpeak)
        let memory = CompanionMemoryPort()
        await #expect(throws: SpiProviderError.self) { try await memory.store(Wire.companionMemoryDraft) }
        await memory.register(first)
        await memory.register(second)
        #expect(try await memory.store(Wire.companionMemoryDraft) == Wire.companionMemoryEntry)
        #expect(await memory.recall(Wire.companionMemoryQuery) == [Wire.companionMemoryEntry])
        #expect(await memory.dueReminders() == [Wire.companionMemoryEntry])
        #expect(await memory.allMemories() == [Wire.companionMemoryEntry])
        #expect(await memory.completeReminder(id: "sample"))
        #expect(await memory.delete(id: "sample"))
    }

    @Test func confirmationAndReplacement() async {
        let actions = CompanionActionPort(providers: [first])
        await actions.register(first)
        #expect(await actions.allDescriptors().count == 1)
        let declined = await actions.execute(.init(actionID: "send", userConfirmed: false))
        #expect(!declined.succeeded)
        #expect(await actions.execute(.init(actionID: "send", userConfirmed: true)).succeeded)
        let missing = await actions.execute(.init(actionID: "missing", userConfirmed: true))
        #expect(!missing.succeeded)
        let observers = CompanionObserverPort(providers: [first])
        await observers.register(second)
        #expect(await observers.collectSignals().count == 2)
    }

    @Test func reloadRequiresInjection() async {
        let reload = HotReloadPort(providers: [first, second])
        await reload.register(first)
        #expect(await reload.activeProviderID == "second")
        #expect(await reload.pollLatestSignal() == Wire.hotReloadUpdateSignal)
        #expect(await reload.apply(Wire.hotReloadUpdateSignal) == .deferred(reason: "offline"))
        await reload.acknowledge("sample")
        await reload.unregister(providerID: "second")
        await reload.unregister(providerID: "first")
        #expect(await reload.pollLatestSignal() == nil)
        guard case .failed = await reload.apply(Wire.hotReloadUpdateSignal) else {
            Issue.record("An unbound reload must fail")
            return
        }
    }

    @Test func detachedFallback() async {
        let port = DetachedTurnRunnerPort()
        #expect(await port.isWorkerAlive(pid: 0) == false)
        #expect(await port.readEvents(from: "sample", afterSeq: 0).isEmpty)
        #expect(await port.requestCancel(pid: 0) == false)
        let stream = await port.tailEvents(turnID: "sample", journalPath: "sample", workerPID: 0, afterSeq: 0)
        for await _ in stream { Issue.record("An absent provider cannot emit events") }
    }

    @Test func detachedRunnersFollowPriorityAndReplaceTheirOwnEntry() async throws {
        let port = DetachedTurnRunnerPort(providers: [
            DetachedRunnerFixture(providerID: "low", priority: 1), DetachedRunnerFixture(providerID: "high", priority: 5),
        ])
        #expect(await port.activeProvider?.providerID == "high")
        await port.register(DetachedRunnerFixture(providerID: "middle", priority: 3))
        #expect(await port.activeProvider?.providerID == "high")
        // The same provider again, now with a lower priority, must not keep its old place.
        await port.register(DetachedRunnerFixture(providerID: "high", priority: 0))
        #expect(await port.activeProvider?.providerID == "middle")
        #expect(await port.isWorkerAlive(pid: 3))
        #expect(await port.requestCancel(pid: 3))
        try await port.appendEvent(Wire.detachedTurnEvent, to: "sample")
        #expect(await port.readEvents(from: "sample", afterSeq: 0) == [Wire.detachedTurnEvent])
        var tailed: [DetachedTurnEvent] = []
        for await event in await port.tailEvents(turnID: "sample", journalPath: "sample", workerPID: 3, afterSeq: 0) {
            tailed.append(event)
        }
        #expect(tailed == [Wire.detachedTurnEvent])
    }

    @Test func modelRanking() {
        typealias Selector = CompanionLowCostModelRanker
        let models = ["standard", "other", "pro-max", "fast", "mini", "flash", "flash-lite", "haiku", "terra", "local"].map {
            CompanionAvailableModel(id: $0, providerID: "provider", providerName: "Provider", displayName: $0, isLocal: $0 == "local")
        }
        #expect(Selector.resolve(preference: .init(), available: models)?.id == "terra")
        #expect(Selector.resolve(preference: .init(), available: []) == nil)
        let manual = CompanionBrainModelPreference(autoPickLowCost: false, selectedModelID: "fast")
        #expect(Selector.resolve(preference: manual, available: models)?.id == "fast")
        var unmatched = manual
        unmatched.selectedProviderID = "other"
        #expect(Selector.resolve(preference: unmatched, available: models)?.id == "fast")
        #expect(CompanionModelCostTier.freeLocal < .standard)
    }

    @Test func reminderRelevance() {
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        let query = CompanionMemoryQuery(queryText: "review", triggerEvent: "finish", now: now)
        func score(_ kind: CompanionMemoryKind, completed: Bool = false) -> Double {
            let entry = CompanionMemoryEntry(
                kind: kind, content: "Review", createdAt: now, dueAt: now, triggerEvent: "finish",
                completedAt: completed ? now : nil
            )
            return CompanionMemoryScoring.score(entry: entry, query: query)
        }
        #expect(score(.reminder) > score(.habit))
        #expect(score(.habit) > score(.episodic))
        #expect(score(.reminder, completed: true) < 0)
    }
}

extension LocalProviderTests {
    @Test func replacingOneChatSlotPreservesTheOther() {
        let chat = Chat(descriptor: AssistantChatPort.makeDescriptor(id: "chat"))
        let display = Chat(descriptor: AssistantChatPort.makeDescriptor(id: "render", contract: AssistantChatPort.displayContract))
        let original = AssistantChatPort(container: SpiContainer(), chatProviders: [chat], displayProviders: [display])
        let chatOnly = original.registering(displayProviders: [])
        let displayOnly = original.registering(chatProviders: [])
        #expect(chatOnly.resolveChatProvider()?.descriptor == chat.descriptor)
        #expect(chatOnly.resolveDisplayValidator() == nil)
        #expect(displayOnly.resolveDisplayValidator()?.descriptor == display.descriptor)
        #expect(displayOnly.resolveChatProvider() == nil)
        #expect(original.resolveChatProvider()?.descriptor == chat.descriptor)
        #expect(original.resolveDisplayValidator()?.descriptor == display.descriptor)
    }

    @Test func unboundMemoryCannotAcknowledgeOrRetainChanges() async {
        let port = CompanionMemoryPort()
        #expect(await port.activeProvider() == nil)
        #expect(await port.recall(Wire.companionMemoryQuery).isEmpty)
        #expect(await port.dueReminders(at: Wire.companionMemoryQuery.now).isEmpty)
        #expect(await port.completeReminder(id: "sample") == false)
        #expect(await port.delete(id: "sample") == false)
        #expect(await port.allMemories().isEmpty)
    }

    @Test func memoryProviderReplacementReordersByPriority() async {
        let port = CompanionMemoryPort(providers: [first, second])
        #expect(await port.activeProvider()?.providerID == second.providerID)
        await port.register(Companion(providerID: second.providerID, priority: 0))
        #expect(await port.activeProvider()?.providerID == first.providerID)
    }

    @Test func reminderTriggersMatchWithinLongerEventNames() {
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        let reminder = CompanionMemoryEntry(kind: .reminder, content: "Review", createdAt: now, triggerEvent: "Finish")
        func score(_ event: String) -> Double {
            CompanionMemoryScoring.score(entry: reminder, query: .init(triggerEvent: event, now: now))
        }
        #expect(score("task.finished") == score("finish"))
        #expect(score("task.finished") > score("task.started"))
    }
}

/// A runner whose worker has the process ID of its priority.
private struct DetachedRunnerFixture: DetachedTurnRunnerProvider {
    let providerID: String
    let priority: Int

    func isWorkerAlive(pid: Int32) -> Bool { Int(pid) == priority }
    func appendEvent(_ event: DetachedTurnEvent, to journalPath: String) async throws {}
    func readEvents(from journalPath: String, afterSeq: Int64) async -> [DetachedTurnEvent] { [Wire.detachedTurnEvent] }
    func tailEvents(
        turnID: String, journalPath: String, workerPID: Int32, afterSeq: Int64
    ) -> AsyncStream<DetachedTurnEvent> {
        AsyncStream {
            $0.yield(Wire.detachedTurnEvent)
            $0.finish()
        }
    }
    func requestCancel(pid: Int32) async -> Bool { Int(pid) == priority }
}
