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
private final class LayoutHost: LayoutPluginHost {
    let mode = PluginSurfaceMode.demo
    let workFeed = WorkFeed.unavailable
    let places = [WorkbenchPlace(id: "code", title: "Code", symbol: "chevron.left.forwardslash.chevron.right", isCurrent: true)]
    func showStage() {}
    func popOutStage() {}
    func open(_ link: URL) {}
    func openWork(_ id: WorkItemID) {}
    func offers(_ role: SharedViewRole) -> Bool { false }
    func sharedView(_ role: SharedViewRole, for item: WorkItemID?) -> AnyView? { nil }
    func savedState(_ name: String) -> Data? { nil }
    func saveState(_ state: Data?, as name: String) -> Bool { false }
}

@MainActor
private final class AgencyHost: AgencyPagesPluginHost {
    let mode = PluginSurfaceMode.demo
    let workFeed = WorkFeed.unavailable
    let agencyFeed = AgencyFeed(revision: 1, connection: .signedOut)
    var isSignedIn = false
    var agencyPages: AnyView? { isSignedIn ? AnyView(Text("Tickets")) : nil }
    private(set) var connects = 0
    private(set) var opened: [AgencyTicketID] = []
    func showStage() {}
    func popOutStage() {}
    func open(_ link: URL) {}
    func openWork(_ id: WorkItemID) {}
    func offers(_ role: SharedViewRole) -> Bool { false }
    func sharedView(_ role: SharedViewRole, for item: WorkItemID?) -> AnyView? { nil }
    func savedState(_ name: String) -> Data? { nil }
    func saveState(_ state: Data?, as name: String) -> Bool { false }
    func connectAgency() { connects += 1 }
    func openAgencyTicket(_ id: AgencyTicketID) { opened.append(id) }
}

@MainActor
private final class LayoutSurfaces: LayoutPluginSurfaces {
    let layout = WorkbenchLayout(titleBar: .short, assistant: .trailing)
    func stage(in placement: PluginStagePlacement) -> AnyView { AnyView(EmptyView()) }
    func retire() {}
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
        #expect(host.saveState(Data("dense".utf8), as: "view"))
        #expect(host.savedState("view") == Data("dense".utf8))
        #expect(host.saveState(nil, as: "view"))
        #expect(host.savedState("view") == nil)
    }

    /// A host can share work without handing over the window, and only layout surfaces describe one.
    @Test func layoutIsASeparateConnection() {
        let connected: any PluginSurfaceHost = ConnectedHost()
        let layout: any PluginSurfaceHost = LayoutHost()
        let review: any PluginSurfaces = ReviewSurfaces()
        let workbench: any PluginSurfaces = LayoutSurfaces()
        #expect(connected as? any LayoutPluginHost == nil)
        #expect((layout as? any LayoutPluginHost)?.places.map(\.id) == ["code"])
        #expect(review as? any LayoutPluginSurfaces == nil)
        #expect((workbench as? any LayoutPluginSurfaces)?.layout.assistant == .trailing)
    }

    @Test func theAgencyIsASeparateConnection() throws {
        let connected: any PluginSurfaceHost = ConnectedHost()
        #expect(connected as? any AgencyPluginHost == nil)
        let host = AgencyHost(), ticket = AgencyTicketID(clientID: "bakery", number: 4)
        let agency = try #require((host as any PluginSurfaceHost) as? any AgencyPluginHost)
        #expect(agency.agencyFeed.connection == .signedOut)
        agency.connectAgency()
        agency.openAgencyTicket(ticket)
        #expect(host.connects == 1)
        #expect(host.opened == [ticket])
    }

    @Test func theAgencysPagesAppearAfterTheSignIn() throws {
        let host = AgencyHost()
        let agency = try #require((host as any PluginSurfaceHost) as? any AgencyPagesPluginHost)
        #expect(agency.agencyPages == nil)
        host.isSignedIn = true
        #expect(agency.agencyPages != nil)
    }

    @Test func openingWorkGoesThroughTheHost() {
        let host = ConnectedHost()
        host.openWork(item)
        #expect(host.opened == [item])
    }
}
