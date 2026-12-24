import Foundation
import Testing
import WorkshopContracts

@Suite("Plugin connections data")
struct PluginConnectionsDataTests {
    private func item(_ value: String, _ state: WorkFeedState, at seconds: TimeInterval) -> WorkFeedItem {
        WorkFeedItem(
            id: WorkItemID(source: "assistant-thread", value: value), kind: .thread, state: state,
            title: value, projectID: "notes", updatedAt: Date(timeIntervalSince1970: seconds)
        )
    }

    @Test func thePersonSeesTheLongestWaitFirst() {
        let feed = WorkFeed(revision: 1, health: .live, items: [
            item("new", .needsPerson, at: 30), item("old", .needsPerson, at: 10),
            item("running", .working, at: 20), item("queued", .queued, at: 40),
            item("failed", .failed, at: 50), item("finished", .done, at: 60)
        ])
        #expect(feed.needsPerson.map(\.title) == ["old", "new"])
        #expect(feed.underWay.map(\.title) == ["queued", "running"])
    }

    @Test func anUnknownFeedIsEmptyAndSaysSo() {
        #expect(WorkFeed.unavailable.health == .unavailable)
        #expect(WorkFeed.unavailable.items.isEmpty)
    }

    @Test func theSourceKeepsEqualIDsApart() {
        #expect(WorkItemID(source: "a", value: "1") != WorkItemID(source: "b", value: "1"))
    }

    @Test func theFeedSurvivesARoundTrip() throws {
        let feed = WorkFeed(revision: 7, health: .stale, items: [item("one", .needsPerson, at: 1)])
        let data = try JSONEncoder().encode(feed)
        #expect(try JSONDecoder().decode(WorkFeed.self, from: data) == feed)
        #expect(WorkFeedState.needsPerson.rawValue == "needs-person")
    }

    @Test func aRoleCanBeAddedWithoutANewSDK() throws {
        let role = SharedViewRole(rawValue: "example.timeline")
        let data = try JSONEncoder().encode([role, .review, .changes, .office])
        #expect(try JSONDecoder().decode([SharedViewRole].self, from: data) == [role, .review, .changes, .office])
    }
}
