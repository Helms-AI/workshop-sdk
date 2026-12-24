import SwiftUI
import Testing
import WorkshopContracts
@testable import WorkshopPanels

@MainActor
private final class PlainHost: PluginSurfaceHost {
    let mode = PluginSurfaceMode.demo
    func showStage() {}
    func popOutStage() {}
    func open(_ link: URL) {}
}

@MainActor
private final class ConnectedHost: PluginConnectionsHost {
    let mode = PluginSurfaceMode.demo
    let workFeed = WorkFeed.unavailable
    var lender: (any SharedPluginSurfaces)?
    private(set) var opened: [WorkItemID] = []
    private var states: [String: Data] = [:]

    func showStage() {}
    func popOutStage() {}
    func open(_ link: URL) {}
    func openWork(_ id: WorkItemID) { opened.append(id) }
    func offers(_ role: SharedViewRole) -> Bool { lender?.sharedRoles.contains(role) == true }
    func sharedView(_ role: SharedViewRole, for item: WorkItemID?) -> AnyView? {
        offers(role) ? lender?.sharedView(role, for: item) : nil
    }
    func savedState(_ name: String) -> Data? { states[name] }
    func saveState(_ state: Data?, as name: String) -> Bool {
        states[name] = state
        return true
    }
}

@MainActor
private final class ReviewSurfaces: SharedPluginSurfaces {
    let sharedRoles: Set<SharedViewRole> = [.review]
    func stage(in placement: PluginStagePlacement) -> AnyView { AnyView(EmptyView()) }
    func sharedView(_ role: SharedViewRole, for item: WorkItemID?) -> AnyView? {
        item.map { AnyView(Text($0.value)) }
    }
    func retire() {}
}

@MainActor
@Suite("Plugin connections")
struct PluginConnectionsTests {
    private let item = WorkItemID(source: "assistant-thread", value: "42")

    /// An older or simpler host offers no connections, and a plugin finds that out by casting.
    @Test func aPlainHostHasNoConnections() {
        let plain: any PluginSurfaceHost = PlainHost()
        let connected: any PluginSurfaceHost = ConnectedHost()
        #expect(plain as? any PluginConnectionsHost == nil)
        #expect(connected is any PluginConnectionsHost)
    }

    @Test func aLentViewLastsAsLongAsItsPlugin() {
        let host = ConnectedHost()
        #expect(!host.offers(.review))
        #expect(host.sharedView(.review, for: item) == nil)
        host.lender = ReviewSurfaces()
        #expect(host.offers(.review))
        #expect(host.sharedView(.review, for: item) != nil)
        #expect(host.sharedView(.review, for: nil) == nil)
        #expect(!host.offers(.office))
        #expect(host.sharedView(.office, for: item) == nil)
        host.lender = nil
        #expect(host.sharedView(.review, for: item) == nil)
    }

    @Test func aSavedChoiceComesBackUntilItIsRemoved() {
        let host = ConnectedHost()
        host.saveState(Data("dense".utf8), as: "view")
        #expect(host.savedState("view") == Data("dense".utf8))
        host.saveState(nil, as: "view")
        #expect(host.savedState("view") == nil)
    }

    @Test func openingWorkGoesThroughTheHost() {
        let host = ConnectedHost()
        host.openWork(item)
        #expect(host.opened == [item])
    }
}
