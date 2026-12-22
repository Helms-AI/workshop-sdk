import AppKit
import SwiftUI
import Testing
import UIBase
@testable import WorkshopPanels

@MainActor
private final class RecordingHost: PluginSurfaceHost {
    let mode: PluginSurfaceMode
    private(set) var calls: [String] = []

    init(mode: PluginSurfaceMode) {
        self.mode = mode
    }

    func showStage() { calls.append("show") }
    func popOutStage() { calls.append("pop out") }
    func open(_ link: URL) { calls.append(link.absoluteString) }
}

@MainActor
private final class NotesSurfaces: PluginSurfaces {
    private weak var host: (any PluginSurfaceHost)?
    private(set) var isRetired = false

    init(host: any PluginSurfaceHost) {
        self.host = host
    }

    func stage(in placement: PluginStagePlacement) -> AnyView {
        AnyView(Text(placement.rawValue).onAppear { [weak self] in self?.host?.popOutStage() })
    }

    func retire() { isRetired = true }
}

@objc(WorkshopPanelsTestsNotesEntry)
private final class NotesEntry: NSObject, PluginSurfacesEntry {
    static func makeSurfaces(host: any PluginSurfaceHost) -> any PluginSurfaces { NotesSurfaces(host: host) }
}

@MainActor
@Suite("Plugin surfaces")
struct PluginSurfacesTests {
    /// A host finds the entry by the class name in the bundle, so the class alone must be enough.
    @Test func anEntryIsFoundThroughItsClass() throws {
        let principal: AnyClass = try #require(NSClassFromString("WorkshopPanelsTestsNotesEntry"))
        let entry = try #require(principal as? any PluginSurfacesEntry.Type)
        let host = RecordingHost(mode: .demo)
        let surfaces = entry.makeSurfaces(host: host)
        #expect(surfaces is NotesSurfaces)
        #expect((NSString.self as AnyClass) as? any PluginSurfacesEntry.Type == nil)
    }

    /// A plugin with only a main view declares nothing else.
    @Test func theDockAndSettingsAreOptional() {
        let host = RecordingHost(mode: .live)
        let surfaces: any PluginSurfaces = NotesSurfaces(host: host)
        #expect(surfaces.dockPolicy == nil)
        #expect(surfaces.dock(.constant(DockablePanelState(policy: DockablePanelPolicy(panelID: "n", title: "N")))) == nil)
        #expect(surfaces.settings == nil)
    }

    @Test(arguments: [PluginStagePlacement.workbench, .window])
    func aMountedStageReachesItsHost(placement: PluginStagePlacement) async throws {
        let host = RecordingHost(mode: .demo)
        let surfaces = NotesSurfaces(host: host)
        let view = NSHostingView(rootView: surfaces.stage(in: placement).frame(width: 120, height: 40))
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 120, height: 40), styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = view
        window.orderFrontRegardless()
        defer { window.close() }
        for _ in 0..<100 where host.calls.isEmpty {
            view.layoutSubtreeIfNeeded()
            try await Task.sleep(for: .milliseconds(20))
        }
        #expect(host.calls == ["pop out"])
        surfaces.retire()
        #expect(surfaces.isRetired)
    }
}
