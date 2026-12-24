import SwiftUI
import WorkshopContracts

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
}

/// Surfaces that lend views to other plugins through the host.
@MainActor
public protocol SharedPluginSurfaces: PluginSurfaces {
    var sharedRoles: Set<SharedViewRole> { get }
    /// The view for a role in `sharedRoles`, or `nil` when there is nothing to show for the item.
    func sharedView(_ role: SharedViewRole, for item: WorkItemID?) -> AnyView?
}
