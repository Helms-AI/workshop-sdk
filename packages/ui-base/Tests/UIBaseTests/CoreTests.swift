#if canImport(AppKit)
import AppKit
#endif
import Foundation
import SwiftUI
import Testing
@testable import UIBase

@Suite("UIBase Core")
struct CoreTests {
    @Test("AtomicLevel covers all six layers with expected labels and z-tiers")
    func atomicLevelMetadata() {
        #expect(AtomicLevel.allCases == [.page, .template, .organism, .molecule, .atom, .slot])

        #expect(AtomicLevel.page.shortLabel == "PAGE")
        #expect(AtomicLevel.template.shortLabel == "TMPL")
        #expect(AtomicLevel.organism.shortLabel == "ORG")
        #expect(AtomicLevel.molecule.shortLabel == "MOL")
        #expect(AtomicLevel.atom.shortLabel == "ATOM")
        #expect(AtomicLevel.slot.shortLabel == "SLOT")

        #expect(AtomicLevel.page.displayName == "Page")
        #expect(AtomicLevel.template.displayName == "Template")
        #expect(AtomicLevel.organism.displayName == "Organism")
        #expect(AtomicLevel.molecule.displayName == "Molecule")
        #expect(AtomicLevel.atom.displayName == "Atom")
        #expect(AtomicLevel.slot.displayName == "Slot")

        #expect(AtomicLevel.slot.defaultZTier == 3)
        #expect(AtomicLevel.atom.defaultZTier == 2)
        #expect(AtomicLevel.molecule.defaultZTier == 2)
        #expect(AtomicLevel.organism.defaultZTier == 1)
        #expect(AtomicLevel.template.defaultZTier == 0)
        #expect(AtomicLevel.page.defaultZTier == 0)

        for level in AtomicLevel.allCases {
            #expect(level.id == level.rawValue)
        }
    }

    @Test("ComponentDescriptor derives default zTier from atomicLevel and preserves explicit override")
    func componentDescriptorDefaultsAndCodable() throws {
        let property = ComponentProperty(name: "role", value: "primary", group: "Layout")
        #expect(property.id == "Layout.role")

        let derived = ComponentDescriptor(
            id: "workbench.header",
            name: "Header",
            atomicLevel: .organism,
            kind: .surface,
            contractID: "@scope/header@1",
            implementation: .live,
            properties: [property]
        )
        #expect(derived.sourceLocation?.filePath == #fileID)
        #expect(derived.zTier == AtomicLevel.organism.defaultZTier)
        #expect(derived.implementation.shortLabel == "LIVE")
        #expect(derived.implementation.displayName == "Live")

        let overridden = ComponentDescriptor(
            id: "workbench.overlay",
            name: "Overlay",
            atomicLevel: .page,
            kind: .panel,
            implementation: .fixture,
            zTier: 5
        )
        #expect(overridden.zTier == 5)
        #expect(overridden.implementation.shortLabel == "FIXTURE")

        let encoded = try JSONEncoder().encode(derived)
        let decoded = try JSONDecoder().decode(ComponentDescriptor.self, from: encoded)
        #expect(decoded == derived)
    }

    @Test("ComponentImplementationState covers all cases")
    func implementationStates() {
        #expect(ComponentImplementationState.allCases == [.live, .fixture, .unimplemented, .open])
        for state in ComponentImplementationState.allCases {
            #expect(state.id == state.rawValue)
            #expect(!state.shortLabel.isEmpty)
            #expect(!state.displayName.isEmpty)
        }
    }

    @Test("SlotContext tracks parentID and increments depth cleanly")
    func slotContextNesting() {
        let root = SlotContext()
        #expect(root.parentID == nil)
        #expect(root.depth == 0)

        let child = root.child("shell.main")
        #expect(child.parentID == "shell.main")
        #expect(child.depth == 1)

        let grandchild = child.child("shell.main.toolbar")
        #expect(grandchild.parentID == "shell.main.toolbar")
        #expect(grandchild.depth == 2)

        let clamped = SlotContext(parentID: "x", depth: -4)
        #expect(clamped.depth == 0)
    }

    @Test("InspectionHook defaults to all 6 atomic levels and gates inspection by mode and visibleLevels")
    func inspectionHookFiltering() {
        let defaultHook = InspectionHook()
        #expect(defaultHook.mode == .off)
        #expect(defaultHook.visibleLevels == Set(AtomicLevel.allCases))

        let descriptors = AtomicLevel.allCases.map { level in
            ComponentDescriptor(id: "id.\(level.rawValue)", name: level.displayName, atomicLevel: level, kind: .surface)
        }

        // Mode .off never inspects
        for descriptor in descriptors {
            #expect(!defaultHook.shouldInspect(descriptor))
        }

        // Mode .debug with default visibleLevels inspects all 6 layers (including template and page)
        let debugHook = InspectionHook(mode: .debug)
        for descriptor in descriptors {
            #expect(debugHook.shouldInspect(descriptor))
        }

        // Filtered visibleLevels only inspects matching layers
        let filteredHook = InspectionHook(mode: .developer, visibleLevels: [.slot, .organism])
        #expect(filteredHook.shouldInspect(descriptors.first { $0.atomicLevel == .slot }!))
        #expect(filteredHook.shouldInspect(descriptors.first { $0.atomicLevel == .organism }!))
        #expect(!filteredHook.shouldInspect(descriptors.first { $0.atomicLevel == .atom }!))
        #expect(!filteredHook.shouldInspect(descriptors.first { $0.atomicLevel == .page }!))
    }

    @Test("SeamDescriptor and SeamInteraction capture seam metadata and callbacks")
    @MainActor
    func seamBoundary() {
        var selected = false
        var mentioned = false
        let seam = SeamDescriptor(id: "seam.sidebar", label: "Sidebar Slot", kind: .slot)
        let interaction = SeamInteraction(
            seam: seam,
            isInspecting: true,
            isSelected: false,
            onSelect: { selected = true },
            onMention: { mentioned = true }
        )

        #expect(interaction.seam.id == "seam.sidebar")
        #expect(interaction.seam.kind == .slot)
        #expect(interaction.isInspecting)
        #expect(!interaction.isSelected)

        interaction.onSelect()
        interaction.onMention()
        #expect(selected)
        #expect(mentioned)
    }

    @Test("InspectableComponent compiles and exposes descriptor")
    @MainActor
    func inspectableComponentConformance() {
        struct SampleComponent: InspectableComponent {
            let componentDescriptor = ComponentDescriptor(
                id: "sample.atom",
                name: "Sample Atom",
                atomicLevel: .atom,
                kind: .control
            )
            var componentBody: some View {
                Text("Sample")
            }
        }

        let sample = SampleComponent()
        #expect(sample.componentDescriptor.id == "sample.atom")
        _ = sample.body
    }

    #if canImport(AppKit)
    @Test("InspectableComponent preserves @State view identity across nil, Debug Mode, and Developer Mode toggles")
    @MainActor
    func inspectableComponentPreservesStateIdentityAcrossInspectionHookToggles() throws {
        _ = NSApplication.shared

        final class IdentityTracker {
            var observedStateIDs: [UUID] = []
            var overlayModes: [InspectionMode] = []
            var snapshots: [ComponentGeometrySnapshot] = []
            var hoveredIDs: [String?] = []
            var selectedIDs: [String] = []
        }

        struct StatefulChild: View {
            let phase: Int
            let onObserve: @MainActor (UUID) -> Void
            @State private var persistentStateID = UUID()

            var body: some View {
                let currentID = persistentStateID
                Color.clear
                    .frame(width: 120, height: 60)
                    .onAppear {
                        onObserve(currentID)
                    }
                    .onChange(of: phase) { _, _ in
                        onObserve(currentID)
                    }
            }
        }

        struct StatefulProbe: InspectableComponent {
            let phase: Int
            let onObserve: @MainActor (UUID) -> Void

            var componentDescriptor: ComponentDescriptor {
                ComponentDescriptor(
                    id: "probe.stateful",
                    name: "Stateful Probe",
                    atomicLevel: .organism,
                    kind: .panel
                )
            }

            var componentBody: some View {
                StatefulChild(phase: phase, onObserve: onObserve)
            }
        }

        let tracker = IdentityTracker()
        let bounds = NSRect(x: 0, y: 0, width: 200, height: 120)
        let window = NSWindow(contentRect: bounds, styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        defer {
            window.contentView = nil
            window.close()
        }

        func mount(phase: Int, hook: InspectionHook?) -> AnyView {
            AnyView(
                StatefulProbe(phase: phase) { stateID in
                    tracker.observedStateIDs.append(stateID)
                }
                .environment(\.inspectionHook, hook)
            )
        }

        let host = NSHostingView(rootView: mount(phase: 0, hook: nil))
        host.frame = bounds
        window.contentView = host
        host.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.02))

        let initialStateID = try #require(tracker.observedStateIDs.first)

        let debugHook = InspectionHook(
            mode: .debug,
            renderOverlay: { ctx in
                tracker.overlayModes.append(ctx.mode)
                return AnyView(Color.clear)
            }
        )
        host.rootView = mount(phase: 1, hook: debugHook)
        host.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.02))

        let pickerHook = InspectionHook(
            mode: .developer,
            onSelect: { descriptor in
                tracker.selectedIDs.append(descriptor.id)
            },
            onHover: { id in
                tracker.hoveredIDs.append(id)
            },
            renderOverlay: { ctx in
                tracker.overlayModes.append(ctx.mode)
                return AnyView(Color.clear)
            },
            elementPickerActive: true,
            onReportSnapshot: { snapshot in
                tracker.snapshots.append(snapshot)
            }
        )
        host.rootView = mount(phase: 2, hook: pickerHook)
        host.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.02))

        // Trigger .onChange(of: proxy.frame(in: .global)), .onHover, and .onTapGesture on the picker overlay.
        let expanded = NSRect(x: 0, y: 0, width: 260, height: 150)
        window.setContentSize(expanded.size)
        host.frame = expanded
        host.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.02))

        let clickPoint = NSPoint(x: 40, y: 30)
        for type: NSEvent.EventType in [.mouseEntered, .mouseMoved, .leftMouseDown, .leftMouseUp, .mouseExited] {
            if type == .mouseEntered || type == .mouseExited {
                if let ev = NSEvent.enterExitEvent(
                    with: type, location: clickPoint, modifierFlags: [], timestamp: 0,
                    windowNumber: window.windowNumber, context: nil, eventNumber: 1, trackingNumber: 1, userData: nil
                ) {
                    window.sendEvent(ev)
                }
            } else if let ev = NSEvent.mouseEvent(
                with: type, location: clickPoint, modifierFlags: [], timestamp: 0,
                windowNumber: window.windowNumber, context: nil, eventNumber: 1, clickCount: 1, pressure: 1.0
            ) {
                window.sendEvent(ev)
            }
        }
        RunLoop.main.run(until: Date().addingTimeInterval(0.03))

        let probeDescriptor = StatefulProbe(phase: 2, onObserve: { _ in }).componentDescriptor
        let hoverHandler = InspectableComponentModifier.makeHoverAction(descriptor: probeDescriptor, hook: pickerHook)
        hoverHandler(true)
        hoverHandler(false)
        InspectableComponentModifier.makeSelectAction(descriptor: probeDescriptor, hook: pickerHook)()
        #expect(tracker.hoveredIDs == ["probe.stateful", nil])
        #expect(tracker.selectedIDs == ["probe.stateful"])

        host.rootView = mount(phase: 3, hook: nil)
        host.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.02))

        #expect(tracker.observedStateIDs.count >= 4)
        #expect(
            Set(tracker.observedStateIDs) == [initialStateID],
            "Toggling inspectionHook between nil, .debug, and .developer must never destroy child @State view identity"
        )
        #expect(tracker.overlayModes.contains(.debug))
        #expect(tracker.overlayModes.contains(.developer))
        #expect(!tracker.snapshots.isEmpty)
    }
    #endif
}
