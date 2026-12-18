import Foundation
import Testing
import SPIKernel

@Suite("AssistantMemoryPort (ade/assistant-memory@1)")
struct AssistantMemoryPortTests {
    private actor InMemoryProvider: AssistantMemoryProvider {
        let providerID = "test.memory"
        let priority = 100
        var items: [AssistantMemoryItem] = []

        func remember(_ item: AssistantMemoryItem) async {
            items.removeAll { $0.id == item.id }
            items.append(item)
        }

        func recall(_ query: AssistantMemoryQuery) async -> [AssistantMemoryItem] {
            let scoped = items.filter { $0.projectID == query.projectID }
            return AssistantMemoryScoring.rank(scoped, for: query)
        }

        func listAll(projectID: String) async -> [AssistantMemoryItem] {
            items.filter { $0.projectID == projectID }
        }

        func forget(id: String, projectID: String) async {
            items.removeAll { $0.id == id && $0.projectID == projectID }
        }

        func setPinned(id: String, projectID: String, pinned: Bool) async {
            if let idx = items.firstIndex(where: { $0.id == id && $0.projectID == projectID }) {
                items[idx].pinned = pinned
            }
        }
    }

    @Test func recallsPinnedAndKeywordMatchedMemoriesAcrossThreads() async {
        let port = AssistantMemoryPort(providers: [InMemoryProvider()])
        #expect(AssistantMemoryPort.contract == "ade/assistant-memory@1")

        let pref = AssistantMemoryItem(
            id: "m1",
            projectID: "notes",
            sourceThreadID: "thread-1",
            kind: .preference,
            title: "Work on develop",
            content: "The sample uses a develop branch.",
            tags: ["git", "develop"],
            pinned: true
        )
        let fact = AssistantMemoryItem(
            id: "m2",
            projectID: "notes",
            sourceThreadID: "thread-1",
            kind: .fact,
            title: "Splash Screen Plugin",
            content: "The splash template has two named zones.",
            tags: ["splash", "template"]
        )
        await port.remember(pref)
        await port.remember(fact)

        let recalled = await port.recall(AssistantMemoryQuery(
            projectID: "notes",
            promptText: "Update the splash template zones",
            excludeThreadID: "thread-2",
            limit: 5
        ))
        #expect(recalled.count == 2)
        #expect(recalled[0].id == "m1") // Pinned preference comes first
        #expect(recalled[1].id == "m2") // Keyword-matched fact

        let block = AssistantMemoryScoring.formatContextBlock(recalled)
        #expect(block.contains("<assistant_memory>"))
        #expect(block.contains("Work on develop"))
        #expect(block.contains("</assistant_memory>"))
    }
}

extension AssistantMemoryPortTests {
    @Test func stateNeverCrossesInjectedStores() async {
        let port = AssistantMemoryPort(providers: [InMemoryProvider(), InMemoryProvider()])
        await port.register(InMemoryProvider())
        #expect(await port.activeProviderID == "test.memory")
        let item = Wire.assistantMemoryItem
        await port.remember(item)
        #expect(await port.listAll(projectID: item.projectID) == [item])
        await port.setPinned(id: item.id, projectID: item.projectID, pinned: false)
        #expect(await port.listAll(projectID: item.projectID).first?.pinned == false)
        await port.forget(id: item.id, projectID: item.projectID)
        #expect(await port.listAll(projectID: item.projectID).isEmpty)
        #expect(await AssistantMemoryPort().listAll(projectID: item.projectID).isEmpty)
    }
}
