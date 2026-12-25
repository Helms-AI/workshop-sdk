import Foundation
import SwiftUI
import UIBase
import WorkshopContracts

/// Whether the plugin is shown in the disconnected demo or in the working app.
public enum PluginSurfaceMode: String, Sendable {
    /// Use sample data. Start nothing and connect to nothing.
    case demo
    case live
}

/// Where the host draws a plugin's main view.
public enum PluginStagePlacement: String, Sendable {
    /// Inside the Workshop window.
    case workbench
    /// In a window of its own.
    case window
}

/// What the host lends a plugin's views. Hold it weakly: the host owns the plugin's surfaces.
///
/// It grants no permission. Work that needs approval still goes through the host's own review.
@MainActor
public protocol PluginSurfaceHost: AnyObject {
    var mode: PluginSurfaceMode { get }
    /// Brings the plugin's main view forward.
    func showStage()
    /// Moves the plugin's main view into a window of its own.
    func popOutStage()
    /// Asks the host to open a link. The host may refuse it.
    func open(_ link: URL)
}

/// The native views one plugin adds to Workshop. They share one lifetime.
@MainActor
public protocol PluginSurfaces: AnyObject {
    func stage(in placement: PluginStagePlacement) -> AnyView
    /// Where the dock panel may sit. `nil` when the plugin has no dock panel.
    var dockPolicy: DockablePanelPolicy? { get }
    /// The dock panel with its own header, or `nil` when the plugin has none.
    func dock(_ state: Binding<DockablePanelState>) -> AnyView?
    /// The plugin's page in Settings, or `nil` when it has none.
    var settings: AnyView? { get }
    /// Stops all work. The host calls this once, when the plugin is turned off or its window closes.
    func retire()
}

extension PluginSurfaces {
    public var dockPolicy: DockablePanelPolicy? { nil }
    public func dock(_ state: Binding<DockablePanelState>) -> AnyView? { nil }
    public var settings: AnyView? { nil }
}

/// The class a plugin bundle names as its principal class.
///
/// Workshop loads only bundles that ship inside the app and are signed with it. Every other plugin
/// contributes a declarative ``WorkshopContracts/PluginPanel`` and runs outside the app.
@MainActor
public protocol PluginSurfacesEntry: AnyObject {
    static func makeSurfaces(host: any PluginSurfaceHost) -> any PluginSurfaces
}

/// A host that also shares the project's work and the views of other plugins.
///
/// Cast the host to this protocol. A host without it still shows the plugin, which then works alone.
/// Reading `workFeed` in a view's body keeps the view up to date.
@MainActor
public protocol PluginConnectionsHost: PluginSurfaceHost {
    /// The work of the current project. The host replaces the whole copy when something changes.
    var workFeed: WorkFeed { get }
    /// Shows a piece of work where the person can act on it. Approvals keep the host's own card.
    func openWork(_ id: WorkItemID)
    /// Whether an enabled plugin lends this view.
    func offers(_ role: SharedViewRole) -> Bool
    /// The view another enabled plugin lends, or `nil`. It goes away when that plugin is turned off.
    func sharedView(_ role: SharedViewRole, for item: WorkItemID?) -> AnyView?
    /// What the plugin saved under this name, or `nil`. No other plugin can read it.
    func savedState(_ name: String) -> Data?
    /// Saves a small choice, such as a setting, for the next launch. `nil` removes it.
    /// - Returns: Whether the host took it. It can refuse a state that is too large.
    @discardableResult func saveState(_ state: Data?, as name: String) -> Bool
}

/// Surfaces that lend views to other plugins through the host.
@MainActor
public protocol SharedPluginSurfaces: PluginSurfaces {
    var sharedRoles: Set<SharedViewRole> { get }
    /// The view for a role in `sharedRoles`, or `nil` when there is nothing to show for the item.
    func sharedView(_ role: SharedViewRole, for item: WorkItemID?) -> AnyView?
}

/// A host that also shares what the person's agency knows.
///
/// Cast the host to this protocol. Reading `agencyFeed` in a view's body keeps the view up to date.
@MainActor
public protocol AgencyPluginHost: PluginConnectionsHost {
    /// The host replaces the whole copy when something changes.
    var agencyFeed: AgencyFeed { get }
    /// Asks Workshop to start the sign-in. Workshop talks to the person, never the plugin.
    func connectAgency()
    /// Shows a ticket where the person can act on it. The agency checks and records each action.
    func openAgencyTicket(_ id: AgencyTicketID)
}

/// A host that also shows the agency's own pages inside Workshop, signed in as the person.
///
/// Cast the host to this protocol. The person acts on the agency's page itself, so its rules and questions stay the same.
/// The plugin only places the view. It can't read the pages, and it can't press anything on them.
@MainActor
public protocol AgencyPagesPluginHost: AgencyPluginHost {
    /// The pages, or `nil` while there is nothing to show, such as before the sign-in. Use it at one place at a time.
    ///
    /// While the plugin shows this view, `openAgencyTicket(_:)` opens the ticket in it and not in the browser.
    var agencyPages: AnyView? { get }
}

/// A host that also lets a plugin describe the layout of the window.
///
/// Cast the host to this protocol. Reading `places` in a view's body keeps the view up to date.
@MainActor
public protocol LayoutPluginHost: PluginConnectionsHost {
    /// The places that the person can go to, in the host's order.
    var places: [WorkbenchPlace] { get }
}

/// Surfaces that describe the layout of the window. The host draws it, and only while the plugin is on.
@MainActor
public protocol LayoutPluginSurfaces: PluginSurfaces {
    /// Make the surfaces observable, so the host sees each change.
    var layout: WorkbenchLayout { get }
}
