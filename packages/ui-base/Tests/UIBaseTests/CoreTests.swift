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
}
