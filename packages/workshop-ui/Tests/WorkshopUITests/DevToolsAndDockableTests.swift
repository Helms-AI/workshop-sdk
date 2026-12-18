import AppKit
import SwiftUI
import Testing
import UIBase
import WorkshopTheme
@testable import WorkshopUI

@MainActor
@Suite("DevTools & Dockable Chrome")
struct DevToolsAndDockableTests {
    private static func makeSampleSnapshots() -> [ComponentGeometrySnapshot] {
        let root = ComponentDescriptor(
            id: "page.workbench",
            name: "SamplePage",
            atomicLevel: .page,
            kind: .surface,
            sourceLocation: UIBase.SourceLocation(filePath: "Sample/Sources/Pages/SamplePage.swift", line: 18)
        )
        let organism = ComponentDescriptor(
            id: "organism.plugin-catalog",
            name: "SampleCatalog",
            atomicLevel: .organism,
            kind: .panel,
            sourceLocation: UIBase.SourceLocation(filePath: "Sample/Sources/Organisms/SampleCatalog.swift", line: 54)
        )
        let atom = ComponentDescriptor(
            id: "atom.status-tag",
            name: "StatusTag",
            atomicLevel: .atom,
            kind: .control,
            sourceLocation: UIBase.SourceLocation(filePath: "packages/workshop-ui/Sources/WorkshopUI/Atoms/Tag.swift", line: 28)
        )
        return [
            ComponentGeometrySnapshot(
                descriptor: root,
                parentID: nil,
                depth: 0,
                frame: CGRect(x: 0, y: 0, width: 1280, height: 800)
            ),
            ComponentGeometrySnapshot(
                descriptor: organism,
                parentID: root.id,
                depth: 1,
                frame: CGRect(x: 24, y: 48, width: 320, height: 600)
            ),
            ComponentGeometrySnapshot(
                descriptor: atom,
                parentID: organism.id,
                depth: 2,
                frame: CGRect(x: 40, y: 92, width: 72, height: 20)
            ),
        ]
    }

    // MARK: - ComponentDescriptor Conformance

    @Test func componentDescriptorsReportExpectedAtomicLevelsAndKinds() {
        let policy = DockablePanelPolicy(
            panelID: "devtools.inspector",
            title: "Inspector",
            allowedLocations: [.trailing, .bottom, .floating],
            defaultLocation: .trailing
        )
        let state = DockablePanelState(policy: policy)
        let chrome = DockablePanelChrome(policy: policy, state: .constant(state)) {
            Text("Body")
        }
        #expect(chrome.componentDescriptor.atomicLevel == .template)
        #expect(chrome.componentDescriptor.kind == .panel)
        #expect(chrome.componentDescriptor.name == "Inspector")
        #expect(chrome.componentDescriptor.id == "template.dockable-panel.devtools.inspector")

        let host = DockableWorkspaceHost(
            leadingWidth: 240,
            trailingWidth: 320,
            bottomHeight: 180,
            main: { Text("Main") },
            leading: { Text("Leading") },
            trailing: { Text("Trailing") },
            bottom: { Text("Bottom") }
        )
        #expect(host.componentDescriptor.atomicLevel == .template)
        #expect(host.componentDescriptor.kind == .surface)
        #expect(host.componentDescriptor.id == "template.dockable-workspace-host")

        let snapshots = Self.makeSampleSnapshots()
        let tooltip = ElementHoverTooltip(snapshot: snapshots[2], tokenSummary: "bg200 · accent")
        #expect(tooltip.componentDescriptor.atomicLevel == .molecule)
        #expect(tooltip.componentDescriptor.kind == .surface)
        #expect(tooltip.dimensionsText == "72 × 20")

        let boxModel = BoxModelDiagram(snapshot: snapshots[2])
        #expect(boxModel.componentDescriptor.atomicLevel == .molecule)
        #expect(boxModel.componentDescriptor.kind == .surface)
        #expect(boxModel.originText == "40, 92")
        #expect(boxModel.contentSizeText == "72 × 20")
        #expect(boxModel.cornerRadiusLabel == "0pt · square")

        let tree = ComponentTreeView(
            snapshots: snapshots,
            selectedID: snapshots[2].id,
            hoveredID: nil,
            searchQuery: .constant(""),
            onSelect: { _ in },
            onHover: { _ in }
        )
        #expect(tree.componentDescriptor.atomicLevel == .organism)
        #expect(tree.componentDescriptor.kind == .panel)

        let auditList = ElementAuditList(findings: [], contrastRatio: 7.5)
        #expect(auditList.componentDescriptor.atomicLevel == .organism)
        #expect(auditList.componentDescriptor.kind == .panel)
    }

    // MARK: - DockablePanelChrome Location Filtering & Open Slots

    @Test func dockablePanelChromeFiltersLocationsAndExposesOpenSlots() {
        let singlePolicy = DockablePanelPolicy(
            panelID: "console.logs",
            title: "Console",
            allowedLocations: [.bottom],
            defaultLocation: .bottom
        )
        let singleState = DockablePanelState(policy: singlePolicy)
        let singleChrome = DockablePanelChrome(policy: singlePolicy, state: .constant(singleState)) {
            Text("Logs")
        }
        #expect(!singleChrome.showsDockMenu)
        #expect(singleChrome.allowedMenuLocations == [.bottom])
        #expect(singleChrome.showsPinControl)
        #expect(singleChrome.headerTrailingSlotID == "console.logs.header.trailing")
        #expect(singleChrome.footerSlotID == "console.logs.footer")

        let multiPolicy = DockablePanelPolicy(
            panelID: "devtools.inspector",
            title: "Inspector",
            allowedLocations: [.trailing, .bottom, .floating],
            defaultLocation: .floating
        )
        let floatingState = DockablePanelState(policy: multiPolicy, location: .floating)
        let floatingChrome = DockablePanelChrome(policy: multiPolicy, state: .constant(floatingState)) {
            Text("Inspector")
        }
        #expect(floatingChrome.showsDockMenu)
        #expect(floatingChrome.allowedMenuLocations == [.trailing, .bottom, .floating])
        #expect(!floatingChrome.allowedMenuLocations.contains(.leading))
        #expect(!floatingChrome.showsPinControl)
    }

    // MARK: - DockableWorkspaceHost Auto-Collapse

    @Test func dockableWorkspaceHostAutoCollapsesDrawersToPreserveMinCenterWidth() {
        let host = DockableWorkspaceHost(
            leadingWidth: 240,
            trailingWidth: 320,
            bottomHeight: 200,
            minCenterWidth: 480,
            main: { Text("Main") },
            leading: { Text("Leading") },
            trailing: { Text("Trailing") },
            bottom: { Text("Bottom") }
        )

        // Wide: 1200 - 240 - 320 = 640 >= 480 -> keep both drawers.
        let wide = host.resolvedZoneSizes(availableWidth: 1200, availableHeight: 800)
        #expect(wide.showsLeading)
        #expect(wide.showsTrailing)
        #expect(wide.showsBottom)
        #expect(wide.centerWidth == 640)
        #expect(wide.bottomHeight == 200)

        // Medium: 840 - 240 - 320 = 280 < 480, but 840 - 240 = 600 >= 480 -> auto-collapse trailing.
        let medium = host.resolvedZoneSizes(availableWidth: 840, availableHeight: 800)
        #expect(medium.showsLeading)
        #expect(!medium.showsTrailing)
        #expect(medium.centerWidth == 600)

        // Tight: 600 - 240 = 360 < 480 -> collapse both drawers so center gets full width.
        let tight = host.resolvedZoneSizes(availableWidth: 600, availableHeight: 180)
        #expect(!tight.showsLeading)
        #expect(!tight.showsTrailing)
        #expect(!tight.showsBottom)
        #expect(tight.centerWidth == 600)
    }

    // MARK: - ComponentTreeView Filtering & Ancestor Breadcrumbs

    @Test func componentTreeViewFiltersAndBuildsAncestorBreadcrumbChain() {
        let snapshots = Self.makeSampleSnapshots()
        let unfiltered = ComponentTreeView(
            snapshots: snapshots,
            selectedID: snapshots[2].id,
            hoveredID: snapshots[1].id,
            searchQuery: .constant(""),
            onSelect: { _ in },
            onHover: { _ in }
        )
        #expect(unfiltered.filteredSnapshots.count == 3)
        #expect(unfiltered.selectedAncestorChain.map(\.id) == [
            "page.workbench",
            "organism.plugin-catalog",
            "atom.status-tag",
        ])
        #expect(unfiltered.breadcrumbItems.map(\.title) == ["SamplePage", "SampleCatalog", "StatusTag"])
        #expect(unfiltered.breadcrumbItems.last?.isCurrent == true)
        #expect(unfiltered.breadcrumbItems.first?.isCurrent == false)

        let filtered = ComponentTreeView(
            snapshots: snapshots,
            selectedID: snapshots[2].id,
            hoveredID: nil,
            searchQuery: .constant("Tag.swift"),
            onSelect: { _ in },
            onHover: { _ in }
        )
        #expect(filtered.filteredSnapshots.map(\.id) == ["atom.status-tag"])
    }

    // MARK: - ElementAuditList WCAG Tones & Severity Mapping

    @Test func elementAuditListMapsContrastTonesAndSeverities() {
        let aaaList = ElementAuditList(findings: [], contrastRatio: 8.2)
        #expect(aaaList.aaBadgeTone == .success)
        #expect(aaaList.aaaBadgeTone == .success)

        let aaOnlyList = ElementAuditList(findings: [], contrastRatio: 5.0)
        #expect(aaOnlyList.aaBadgeTone == .success)
        #expect(aaOnlyList.aaaBadgeTone == .warning)

        let largeOnlyList = ElementAuditList(findings: [], contrastRatio: 3.4)
        #expect(largeOnlyList.aaBadgeTone == .warning)
        #expect(largeOnlyList.aaaBadgeTone == .danger)

        let failingList = ElementAuditList(findings: [], contrastRatio: 1.8)
        #expect(failingList.aaBadgeTone == .danger)
        #expect(failingList.aaaBadgeTone == .danger)

        #expect(ElementAuditList.statusLightState(for: .pass) == .ok)
        #expect(ElementAuditList.statusLightState(for: .warning) == .warn)
        #expect(ElementAuditList.statusLightState(for: .fail) == .fail)
    }

    // MARK: - Render Verification

    @Test func allDevToolsAndDockableViewsRenderCleanly() throws {
        let snapshots = Self.makeSampleSnapshots()
        let policy = DockablePanelPolicy(
            panelID: "devtools.inspector",
            title: "Inspector",
            allowedLocations: [.leading, .trailing, .bottom, .floating],
            defaultLocation: .trailing
        )
        let seam = SeamInteraction(
            seam: SeamDescriptor(id: "seam.devtools", label: "Inspector Seam", kind: .surface),
            isInspecting: true,
            isSelected: true
        )
        let findings = ElementAuditEngine.audit(
            snapshot: snapshots[2],
            foreground: SRGBChannel(r: 0.95, g: 0.97, b: 1.0),
            background: SRGBChannel(r: 0.05, g: 0.09, b: 0.19),
            accessibilityLabel: "Live status tag",
            badgeCount: 1
        )

        let views: [(String, CGSize, AnyView)] = [
            (
                "DockablePanelChrome",
                CGSize(width: 360, height: 220),
                AnyView(
                    DockablePanelChrome(
                        policy: policy,
                        state: .constant(DockablePanelState(policy: policy)),
                        seamInteraction: seam
                    ) {
                        Tag("LIVE", tone: .success)
                    } content: {
                        Text("Panel body").padding()
                    } footer: {
                        Text("Ready").padding(.horizontal)
                    }
                )
            ),
            (
                "DockableWorkspaceHost",
                CGSize(width: 960, height: 480),
                AnyView(
                    DockableWorkspaceHost(
                        leadingWidth: 180,
                        trailingWidth: 220,
                        bottomHeight: 120,
                        main: { Text("Center") },
                        leading: { Text("Leading") },
                        trailing: { Text("Trailing") },
                        bottom: { Text("Bottom") },
                        floating: { Tag("Floating", tone: .accent) }
                    )
                )
            ),
            (
                "ElementHoverTooltip",
                CGSize(width: 280, height: 84),
                AnyView(ElementHoverTooltip(snapshot: snapshots[2], tokenSummary: "bg200 · accent"))
            ),
            (
                "BoxModelDiagram",
                CGSize(width: 280, height: 200),
                AnyView(BoxModelDiagram(snapshot: snapshots[2]))
            ),
            (
                "ComponentTreeView",
                CGSize(width: 340, height: 260),
                AnyView(
                    ComponentTreeView(
                        snapshots: snapshots,
                        selectedID: snapshots[2].id,
                        hoveredID: snapshots[1].id,
                        searchQuery: .constant(""),
                        onSelect: { _ in },
                        onHover: { _ in }
                    )
                )
            ),
            (
                "ElementAuditList",
                CGSize(width: 340, height: 300),
                AnyView(ElementAuditList(findings: findings, contrastRatio: 15.2))
            ),
        ]

        for (label, size, view) in views {
            let renderer = ImageRenderer(
                content: view
                    .frame(width: size.width, height: size.height)
                    .environment(\.adeTheme, .helms)
            )
            renderer.scale = 1
            let image = try #require(renderer.cgImage, "Failed to render \(label)")
            #expect(image.width == Int(size.width))
            #expect(image.height == Int(size.height))
        }
    }
}
