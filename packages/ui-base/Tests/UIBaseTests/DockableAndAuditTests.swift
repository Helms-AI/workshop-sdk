import CoreGraphics
import Foundation
import SwiftUI
import Testing
@testable import UIBase

@Suite("UIBase DockablePanel & ElementAudit")
struct DockableAndAuditTests {
    // MARK: - DockLocation & DockablePanelPolicy

    @Test("DockLocation exposes canonical cases, labels, and symbols")
    func dockLocationMetadata() {
        #expect(DockLocation.allCases == [.leading, .trailing, .bottom, .floating])

        #expect(DockLocation.leading.displayName == "Dock Left")
        #expect(DockLocation.trailing.displayName == "Dock Right")
        #expect(DockLocation.bottom.displayName == "Dock Bottom")
        #expect(DockLocation.floating.displayName == "Float")

        #expect(DockLocation.leading.shortLabel == "Left")
        #expect(DockLocation.trailing.shortLabel == "Right")
        #expect(DockLocation.bottom.shortLabel == "Bottom")
        #expect(DockLocation.floating.shortLabel == "Float")

        #expect(DockLocation.leading.symbolName == "sidebar.left")
        #expect(DockLocation.trailing.symbolName == "sidebar.right")
        #expect(DockLocation.bottom.symbolName == "dock.rectangle")
        #expect(DockLocation.floating.symbolName == "macwindow.on.rectangle")

        for location in DockLocation.allCases {
            #expect(location.id == location.rawValue)
        }
    }

    @Test("DockablePanelPolicy handles default all locations, custom subset, and empty fallback")
    func dockablePanelPolicyInvariants() throws {
        let defaultPolicy = DockablePanelPolicy(panelID: "inspector", title: "Inspector")
        #expect(defaultPolicy.allowedLocations == Set(DockLocation.allCases))
        #expect(defaultPolicy.orderedAllowedLocations == [.leading, .trailing, .bottom, .floating])
        #expect(defaultPolicy.defaultLocation == .trailing)
        #expect(defaultPolicy.allows(.bottom))

        let emptyFallback = DockablePanelPolicy(
            panelID: "empty",
            title: "Empty",
            allowedLocations: [],
            defaultLocation: .bottom
        )
        #expect(emptyFallback.allowedLocations == Set(DockLocation.allCases))
        #expect(emptyFallback.defaultLocation == .bottom)

        let subsetPolicy = DockablePanelPolicy(
            panelID: "drawer",
            title: "Drawer",
            allowedLocations: [.floating, .bottom],
            defaultLocation: .leading,
            minimumSize: 200,
            maximumSize: 500,
            defaultSize: 900
        )
        #expect(subsetPolicy.orderedAllowedLocations == [.bottom, .floating])
        #expect(subsetPolicy.defaultLocation == .bottom)
        #expect(!subsetPolicy.allows(.leading))
        #expect(subsetPolicy.allows(.bottom))
        #expect(subsetPolicy.allows(.floating))
        #expect(subsetPolicy.defaultSize == 500)
        #expect(subsetPolicy.clampSize(100) == 200)
        #expect(subsetPolicy.clampSize(350) == 350)
        #expect(subsetPolicy.clampSize(800) == 500)
        #expect(subsetPolicy.clampSize(.nan) == 500)

        let encoded = try JSONEncoder().encode(subsetPolicy)
        let decoded = try JSONDecoder().decode(DockablePanelPolicy.self, from: encoded)
        #expect(decoded == subsetPolicy)
    }

    @Test("DockablePanelState enforces policy on move, resize, toggle, and JSON round-trip")
    func dockablePanelStateLifecycle() {
        let policy = DockablePanelPolicy(
            panelID: "devtools",
            title: "DevTools",
            allowedLocations: [.trailing, .bottom],
            defaultLocation: .trailing,
            minimumSize: 240,
            maximumSize: 480,
            defaultSize: 320
        )

        var state = DockablePanelState(policy: policy, location: .leading, size: 999)
        #expect(state.location == .trailing)
        #expect(state.size == 480)
        #expect(state.isExpanded)
        #expect(state.isPinned)

        // Disallowed move returns false and preserves state
        let refused = state.move(to: .floating, policy: policy)
        #expect(!refused)
        #expect(state.location == .trailing)

        // Allowed move returns true and updates location
        let moved = state.move(to: .bottom, policy: policy)
        #expect(moved)
        #expect(state.location == .bottom)

        // Resize clamps to bounds
        state.resize(to: 120, policy: policy)
        #expect(state.size == 240)
        state.resize(to: 360, policy: policy)
        #expect(state.size == 360)

        // Toggles
        state.toggleExpanded()
        #expect(!state.isExpanded)
        state.togglePinned()
        #expect(!state.isPinned)

        // JSON encode/decode round-trip
        let json = state.encodeJSON()
        let restored = DockablePanelState.decodeJSON(json, policy: policy)
        #expect(restored == state)

        // Decode against a stricter policy re-validates location and re-clamps size
        let stricterPolicy = DockablePanelPolicy(
            panelID: "devtools",
            title: "DevTools",
            allowedLocations: [.leading],
            defaultLocation: .leading,
            minimumSize: 260,
            maximumSize: 300,
            defaultSize: 280
        )
        let reclamped = DockablePanelState.decodeJSON(json, policy: stricterPolicy)
        #expect(reclamped.location == .leading)
        #expect(reclamped.size == 300)
        #expect(reclamped.isExpanded == false)
        #expect(reclamped.isPinned == false)

        // Malformed JSON falls back to policy defaults
        let fallback = DockablePanelState.decodeJSON("not valid json", policy: policy)
        #expect(fallback == DockablePanelState(policy: policy))
    }

    // MARK: - SourceLocation & ComponentDescriptor Auto-Capture

    @Test("ComponentDescriptor auto-captures SourceLocation and supports explicit override")
    func componentDescriptorSourceLocation() throws {
        let autoCaptured = ComponentDescriptor(
            id: "test.auto",
            name: "Auto",
            atomicLevel: .atom,
            kind: .control
        )
        let location = try #require(autoCaptured.sourceLocation)
        #expect(location.fileName == "DockableAndAuditTests.swift")
        #expect(location.line > 0)
        #expect(location.displayString == "DockableAndAuditTests.swift:\(location.line)")

        let explicit = UIBase.SourceLocation(filePath: "/repo/Sources/Button.swift", line: 42)
        let overridden = ComponentDescriptor(
            id: "test.explicit",
            name: "Explicit",
            atomicLevel: .atom,
            kind: .control,
            sourceLocation: explicit
        )
        #expect(overridden.sourceLocation == explicit)
        #expect(overridden.sourceLocation?.displayString == "Button.swift:42")

        // Legacy JSON without sourceLocation decodes with nil sourceLocation
        let legacyJSON = """
        {
            "id": "legacy.panel",
            "name": "Legacy",
            "atomicLevel": "organism",
            "kind": "panel",
            "implementation": "live",
            "zTier": 1,
            "properties": []
        }
        """
        let decodedLegacy = try JSONDecoder().decode(ComponentDescriptor.self, from: Data(legacyJSON.utf8))
        #expect(decodedLegacy.sourceLocation == nil)
    }

    // MARK: - ContrastMath

    @Test("ContrastMath computes WCAG 2.1 luminance, ratios, and AA/AAA thresholds")
    func contrastMathVerification() {
        let black = SRGBChannel(r: 0, g: 0, b: 0)
        let white = SRGBChannel(r: 1, g: 1, b: 1)
        let midGray = SRGBChannel(r: 0.46, g: 0.46, b: 0.46)

        #expect(ContrastMath.relativeLuminance(black) == 0.0)
        #expect(abs(ContrastMath.relativeLuminance(white) - 1.0) < 0.0001)

        let bwRatio = ContrastMath.ratio(foreground: black, background: white)
        #expect(abs(bwRatio - 21.0) < 0.001)
        #expect(abs(ContrastMath.ratio(foreground: white, background: black) - 21.0) < 0.001)

        let sameRatio = ContrastMath.ratio(foreground: midGray, background: midGray)
        #expect(abs(sameRatio - 1.0) < 0.0001)

        #expect(ContrastMath.meetsAA(4.5))
        #expect(!ContrastMath.meetsAA(4.49))
        #expect(ContrastMath.meetsAA(3.0, largeText: true))
        #expect(!ContrastMath.meetsAA(2.99, largeText: true))

        #expect(ContrastMath.meetsAAA(7.0))
        #expect(!ContrastMath.meetsAAA(6.99))
        #expect(ContrastMath.meetsAAA(4.5, largeText: true))
        #expect(!ContrastMath.meetsAAA(4.49, largeText: true))
    }

    // MARK: - ElementAuditEngine

    @Test("ElementAuditEngine evaluates contrast, accessibility, badge budget, traceability, and hit targets")
    func elementAuditEngineChecks() throws {
        let controlDescriptor = ComponentDescriptor(
            id: "toolbar.save",
            name: "Save Button",
            atomicLevel: .atom,
            kind: .control,
            sourceLocation: UIBase.SourceLocation(filePath: "/app/Toolbar.swift", line: 18)
        )
        let passingSnapshot = ComponentGeometrySnapshot(
            descriptor: controlDescriptor,
            parentID: "toolbar",
            depth: 2,
            frame: CGRect(x: 10, y: 10, width: 88.4, height: 28.6)
        )
        #expect(passingSnapshot.id == "toolbar.save")
        #expect(passingSnapshot.widthInt == 88)
        #expect(passingSnapshot.heightInt == 29)

        let passingFindings = ElementAuditEngine.audit(
            snapshot: passingSnapshot,
            foreground: SRGBChannel(r: 0, g: 0, b: 0),
            background: SRGBChannel(r: 1, g: 1, b: 1),
            accessibilityLabel: "Save changes",
            badgeCount: 2
        )
        #expect(passingFindings.count == 5)
        #expect(passingFindings.allSatisfy { $0.severity == .pass })

        // Warning / Fail case: low contrast, missing label on control, 4 badges, tiny hit target, missing source
        let legacyJSON = """
        {
            "id": "toolbar.tiny",
            "name": "Tiny Control",
            "atomicLevel": "atom",
            "kind": "control",
            "implementation": "live",
            "zTier": 2,
            "properties": []
        }
        """
        let noSourceDescriptor = try JSONDecoder().decode(ComponentDescriptor.self, from: Data(legacyJSON.utf8))
        let failingSnapshot = ComponentGeometrySnapshot(
            descriptor: noSourceDescriptor,
            parentID: "toolbar",
            depth: 2,
            frame: CGRect(x: 0, y: 0, width: 12, height: 12)
        )

        let failingFindings = ElementAuditEngine.audit(
            snapshot: failingSnapshot,
            foreground: SRGBChannel(r: 0.5, g: 0.5, b: 0.5),
            background: SRGBChannel(r: 0.55, g: 0.55, b: 0.55),
            accessibilityLabel: nil,
            badgeCount: 4
        )
        let byID = Dictionary(uniqueKeysWithValues: failingFindings.map { ($0.id, $0.severity) })
        #expect(byID["toolbar.tiny.contrast"] == .fail)
        #expect(byID["toolbar.tiny.accessibility-label"] == .warning)
        #expect(byID["toolbar.tiny.badge-budget"] == .fail)
        #expect(byID["toolbar.tiny.source-location"] == .warning)
        #expect(byID["toolbar.tiny.hit-target"] == .warning)

        // Medium contrast (between 3.0 and 4.5) triggers .warning
        let mediumFindings = ElementAuditEngine.audit(
            snapshot: passingSnapshot,
            foreground: SRGBChannel(r: 0.52, g: 0.52, b: 0.52),
            background: SRGBChannel(r: 1, g: 1, b: 1),
            accessibilityLabel: "Save"
        )
        let contrastFinding = try #require(mediumFindings.first { $0.id == "toolbar.save.contrast" })
        #expect(contrastFinding.severity == .warning)
    }

    // MARK: - ElementContextPayload & InspectionHook Extensions

    @Test("ElementContextPayload formats concise markdown promptSummary and round-trips JSON")
    func elementContextPayloadFormatting() throws {
        let payload = ElementContextPayload(
            componentID: "header.search",
            componentName: "Search Bar",
            atomicLevel: .molecule,
            sourceLocation: UIBase.SourceLocation(filePath: "/app/HeaderSearch.swift", line: 77),
            width: 320,
            height: 36,
            parentChain: ["workbench.page", "workbench.header"],
            properties: [
                ComponentProperty(name: "role", value: "search"),
                ComponentProperty(name: "variant", value: "compact")
            ],
            failingAudits: [
                ElementAuditFinding(
                    id: "header.search.contrast",
                    rule: "WCAG Contrast",
                    severity: .fail,
                    message: "Fails WCAG contrast (2.10:1)",
                    detail: "Contrast ratio below 3.00:1 minimum"
                )
            ]
        )

        #expect(payload.id == "header.search")
        let summary = payload.promptSummary
        #expect(summary.contains("### Element: Search Bar (`header.search`)"))
        #expect(summary.contains("- **Layer:** Molecule"))
        #expect(summary.contains("- **Size:** 320×36pt"))
        #expect(summary.contains("- **Source:** `HeaderSearch.swift:77`"))
        #expect(summary.contains("workbench.page > workbench.header"))
        #expect(summary.contains("`role=search`"))
        #expect(summary.contains("[FAIL] WCAG Contrast"))

        let encoded = try JSONEncoder().encode(payload)
        let decoded = try JSONDecoder().decode(ElementContextPayload.self, from: encoded)
        #expect(decoded == payload)
    }

    @Test("InspectionHook defaults new DevTools fields safely and invokes callbacks")
    @MainActor
    func inspectionHookDevToolsFields() {
        let defaults = InspectionHook()
        #expect(!defaults.elementPickerActive)
        #expect(defaults.onReportSnapshot == nil)
        #expect(defaults.onOpenInEditor == nil)
        #expect(defaults.onAttachToAssistant == nil)

        var reportedID: String?
        var openedLocation: UIBase.SourceLocation?
        var attachedComponentID: String?

        let hook = InspectionHook(
            mode: .developer,
            elementPickerActive: true,
            onReportSnapshot: { snapshot in reportedID = snapshot.id },
            onOpenInEditor: { location in openedLocation = location },
            onAttachToAssistant: { payload in attachedComponentID = payload.componentID }
        )

        #expect(hook.elementPickerActive)
        let descriptor = ComponentDescriptor(
            id: "dev.sample",
            name: "Sample",
            atomicLevel: .atom,
            kind: .control
        )
        let snapshot = ComponentGeometrySnapshot(
            descriptor: descriptor,
            frame: CGRect(x: 0, y: 0, width: 40, height: 24)
        )
        hook.onReportSnapshot?(snapshot)
        let source = UIBase.SourceLocation(filePath: "/app/Sample.swift", line: 12)
        hook.onOpenInEditor?(source)
        hook.onAttachToAssistant?(
            ElementContextPayload(
                componentID: "dev.sample",
                componentName: "Sample",
                atomicLevel: .atom,
                width: 40,
                height: 24
            )
        )

        #expect(reportedID == "dev.sample")
        #expect(openedLocation == source)
        #expect(attachedComponentID == "dev.sample")
    }
}
