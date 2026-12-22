import Foundation
import SwiftUI
import UIBase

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
