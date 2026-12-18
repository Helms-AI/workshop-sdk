import AppKit
import SwiftUI
import Testing
import UIBase
import WorkshopTheme
@testable import WorkshopUI

@MainActor
@Suite("Phase 1 Rule Fixes")
struct Phase1RuleFixTests {
    @Test func tagPreservesCaseAndSupportsSuccessAndSignalTones() {
        let regular = Tag("active", tone: .success)
        #expect(regular.displayText == "ACTIVE")
        #expect(regular.tone.tone == .success)

        let preserved = Tag("@helms-ai/ade-harness@2", tone: .signal, preserveCase: true)
        #expect(preserved.displayText == "@helms-ai/ade-harness@2")
        #expect(preserved.tone.tone == .signal)

        let codeTag = CodeTag("refs/heads/main", tone: .info)
        #expect(codeTag.text == "refs/heads/main")
        #expect(codeTag.tone == .info)
    }

    @Test func paginationBarVisibilityEdgeControlsAndCompactThreshold() {
        let singlePage = PagedSlice(allItems: [1, 2, 3], page: 0, pageSize: 5)
        let hiddenBar = PaginationBar(slice: singlePage) { _ in }
        #expect(!hiddenBar.isVisible)
        #expect(!hiddenBar.showsEdgeJumpControls)

        let forcedBar = PaginationBar(slice: singlePage, showWhenSinglePage: true) { _ in }
        #expect(forcedBar.isVisible)

        let twoPages = PagedSlice(allItems: [1, 2, 3, 4], page: 0, pageSize: 2)
        let twoPageBar = PaginationBar(slice: twoPages) { _ in }
        #expect(twoPageBar.isVisible)
        #expect(!twoPageBar.showsEdgeJumpControls)

        let threePages = PagedSlice(allItems: [1, 2, 3, 4, 5, 6], page: 1, pageSize: 2)
        let threePageBar = PaginationBar(slice: threePages) { _ in }
        #expect(threePageBar.isVisible)
        #expect(threePageBar.showsEdgeJumpControls)
        #expect(threePageBar.isCompact(for: 220))
        #expect(!threePageBar.isCompact(for: 260))
        #expect(!threePageBar.isCompact(for: 360))
    }

    @MainActor
    @Test func paginationBarHidesWhenSinglePageAndRendersCompactWhenNarrow() throws {
        let singleSlice = PagedSlice(allItems: [1, 2], page: 0, pageSize: 5)
        let hiddenRenderer = ImageRenderer(
            content: PaginationBar(slice: singleSlice) { _ in }
                .environment(\.workshopTheme, .helms)
        )
        #expect(hiddenRenderer.cgImage == nil)

        let multiSlice = PagedSlice(allItems: Array(1...9), page: 1, pageSize: 3)
        let compactRenderer = ImageRenderer(
            content: PaginationBar(slice: multiSlice, availableWidth: 200) { _ in }
                .frame(width: 200)
                .environment(\.workshopTheme, .helms)
        )
        compactRenderer.scale = 1
        let compactImage = try #require(compactRenderer.cgImage)
        #expect(compactImage.width == 200)
        #expect(compactImage.height > 16)
    }

    @Test func sideRailShellHidesOuterStripWhenExpanded() {
        let expanded = SideRailState(isExpanded: true, isPinned: true, width: 240)
        #expect(!expanded.showsOuterStrip)

        let collapsed = SideRailState(isExpanded: false, isPinned: true, width: 240)
        #expect(collapsed.showsOuterStrip)
    }

    @Test func selectUsesDisclosureChevronAndConformsToInspectableComponent() {
        #expect(SelectFace.chevronSymbol == "chevron.down")
        let select = Select(
            "Harness Provider",
            selection: .constant("claude"),
            options: [SelectOption("claude", title: "Claude")],
            isInvalid: true
        )
        #expect(select.componentDescriptor.atomicLevel == .atom)
        #expect(select.componentDescriptor.kind == .control)
        #expect(select.componentDescriptor.name == "Harness Provider")
    }

    @MainActor
    @Test func inspectionOverlayOpenSlotSheetHeaderAndCircularGaugeRender() throws {
        let descriptor = ComponentDescriptor(
            id: "test.atom",
            name: "Test Atom",
            atomicLevel: .atom,
            kind: .control
        )
        let debugCtx = InspectionOverlayContext(
            descriptor: descriptor,
            depth: 2,
            parentID: "root",
            isSelected: true,
            isHovered: false,
            showLabels: true,
            mode: .debug
        )
        let devCtx = InspectionOverlayContext(
            descriptor: descriptor,
            depth: 2,
            parentID: "root",
            isSelected: false,
            isHovered: true,
            showLabels: true,
            mode: .developer
        )
        let seam = SeamInteraction(
            seam: SeamDescriptor(id: "seam.bar", label: "Top Bar", kind: .slot),
            isInspecting: true,
            isSelected: true
        )
        let views: [AnyView] = [
            AnyView(InspectionOverlayView(context: debugCtx).frame(width: 160, height: 48)),
            AnyView(InspectionOverlayView(context: devCtx).frame(width: 160, height: 48)),
            AnyView(Text("Seam").padding().seamBoundary(seam)),
            AnyView(Text("Surface").padding().surface(\.bg200, border: \.line200, radius: \.sm).focusRing(isFocused: true)),
            AnyView(CircularGauge(fraction: 0.65, tone: .signal, prefixLabel: "5h", valueText: "65%")),
            AnyView(SheetHeader(title: "Settings", subtitle: "Workspace", onDone: {}) {
                Button("Reset") {}.buttonStyle(.workshop(.quiet, size: .small))
            }),
            AnyView(
                OpenSlot(slotID: "header.center", label: "Header Slot")
                    .environment(\.inspectionHook, InspectionHook(mode: .developer))
            ),
            AnyView(
                OpenSlot(slotID: "header.center", label: "Header Slot")
                    .environment(\.slotContributions, [
                        "header.center": [
                            SlotContributionItem(id: "c1", title: "Status", summary: "Live", sourceProvider: "core")
                        ]
                    ])
            ),
            AnyView(
                OpenSlot(slotID: "header.center", label: "Header Slot")
                    .environment(\.inspectionHook, InspectionHook(mode: .debug))
            ),
        ]
        for view in views {
            let renderer = ImageRenderer(content: view.environment(\.workshopTheme, .helms).frame(width: 240))
            renderer.scale = 1
            let image = try #require(renderer.cgImage)
            #expect(image.height > 0)
        }
    }
}
