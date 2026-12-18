import CoreGraphics
import Foundation
import Testing
@testable import UIBase

@Suite("UIBase Primitives")
struct PrimitivesTests {
    @Test("FlowLayout.arrange wraps items into rows with horizontal and vertical spacing")
    func flowLayoutArrange() {
        let empty = FlowLayout.arrange(sizes: [], width: 100, horizontalSpacing: 8, verticalSpacing: 6)
        #expect(empty == FlowArrangement(origins: [], size: .zero))

        let sizes = [
            CGSize(width: 40, height: 20),
            CGSize(width: 50, height: 24),
            CGSize(width: 30, height: 18),
        ]
        let arranged = FlowLayout.arrange(sizes: sizes, width: 100, horizontalSpacing: 8, verticalSpacing: 6)
        #expect(arranged.origins == [
            CGPoint(x: 0, y: 0),
            CGPoint(x: 48, y: 0),
            CGPoint(x: 0, y: 30),
        ])
        #expect(arranged.size == CGSize(width: 98, height: 48))

        let uniform = FlowLayout(spacing: 4)
        #expect(uniform.horizontalSpacing == 4)
        #expect(uniform.verticalSpacing == 4)
    }

    @Test("PagedSlice enforces 1-page, 2-page, 3-page, and compact width invariants")
    func pagedSliceInvariants() {
        #expect(PagedSlice<Int>.compactWidthThreshold == 260)

        let empty = PagedSlice(allItems: [Int](), page: 2, pageSize: 5)
        #expect(empty.items.isEmpty)
        #expect(empty.page == 0)
        #expect(empty.totalPages == 1)
        #expect(empty.displayRange == nil)
        #expect(!empty.isPaginationVisible)
        #expect(!empty.showsEdgeJumpControls)

        let singlePage = PagedSlice(allItems: [1, 2, 3], page: 0, pageSize: 5)
        #expect(singlePage.totalPages == 1)
        #expect(singlePage.displayRange == 1...3)
        #expect(!singlePage.isPaginationVisible)
        #expect(!singlePage.showsEdgeJumpControls)

        let twoPages = PagedSlice(allItems: Array(1...8), page: 1, pageSize: 5)
        #expect(twoPages.totalPages == 2)
        #expect(twoPages.items == [6, 7, 8])
        #expect(twoPages.displayRange == 6...8)
        #expect(twoPages.hasPrevious)
        #expect(!twoPages.hasNext)
        #expect(twoPages.isPaginationVisible)
        #expect(!twoPages.showsEdgeJumpControls)

        let threePages = PagedSlice(allItems: Array(1...12), page: 99, pageSize: 5)
        #expect(threePages.page == 2)
        #expect(threePages.totalPages == 3)
        #expect(threePages.items == [11, 12])
        #expect(threePages.isPaginationVisible)
        #expect(threePages.showsEdgeJumpControls)

        let rows = PagedSlice<Int>.fittedRowCount(
            availableHeight: 240,
            rowHeight: 36,
            spacing: 8,
            footerHeight: 36,
            minimumRows: 1,
            maximumRows: 10
        )
        #expect(rows == 4)

        let cols = PagedSlice<Int>.responsiveColumnCount(
            availableWidth: 500,
            minimumColumnWidth: 200,
            spacing: 12,
            maximumColumns: 3
        )
        #expect(cols == 2)
        #expect(PagedSlice<Int>.responsiveColumnCount(availableWidth: 500, minimumColumnWidth: nil) == 1)
    }

    @Test("SideRailState and SideRailLayout manage outer strip, fitting, dragging, and JSON persistence")
    func sideRailLayout() {
        var rail = SideRailState(isExpanded: true, isPinned: true, width: 300, minimumWidth: 180, maximumWidth: 420)
        #expect(!rail.showsOuterStrip)
        #expect(rail.presentation == .docked(width: 300))

        rail.toggle()
        #expect(rail.showsOuterStrip)
        #expect(rail.presentation == .hidden)

        rail.togglePin()
        #expect(rail.isExpanded)
        #expect(!rail.isPinned)
        #expect(rail.presentation == .overlay(width: 300))

        rail.dismissTransient()
        #expect(!rail.isExpanded)

        let draggedLead = rail.resized(from: 240, translation: 40, edge: .leading)
        #expect(draggedLead.width == 280)
        let draggedTrail = rail.resized(from: 240, translation: 40, edge: .trailing)
        #expect(draggedTrail.width == 200)

        var layout = SideRailLayout(
            leading: SideRailState(isExpanded: true, isPinned: true, width: 300, minimumWidth: 200, maximumWidth: 500),
            trailing: SideRailState(isExpanded: true, isPinned: true, width: 300, minimumWidth: 200, maximumWidth: 500),
            mainMinimumWidth: 400
        )
        // Available 900 -> budget 500 -> overflow 100 -> each shrinks by 50
        let fitted = layout.fittedWidths(available: 900)
        #expect(fitted == SideRailWidths(leading: 250, trailing: 250))

        layout[.trailing].isPinned = false
        let withOverlay = layout.fittedWidths(available: 900)
        #expect(withOverlay == SideRailWidths(leading: 300, trailing: 0))

        let json = layout.encodeJSON()
        #expect(!json.isEmpty)
        let decoded = SideRailLayout.decodeJSON(json)
        #expect(decoded == layout)
        #expect(SideRailLayout.decodeJSON("not-json", fallback: layout) == layout)
    }

    @Test("SplitLayoutMath clamps widths, steps cleanly, and detects collapse threshold")
    func splitLayoutMath() {
        #expect(SplitLayoutMath.defaultKeyboardStep == 16)
        #expect(
            SplitLayoutMath.clampWidth(350, available: 800, minimum: 180, maximum: 400, mainMinimum: 480) == 320
        )
        #expect(
            SplitLayoutMath.clampWidth(100, available: 800, minimum: 180, maximum: 400, mainMinimum: 480) == 180
        )
        #expect(
            SplitLayoutMath.clampWidth(.nan, available: 800, minimum: 180, maximum: 400, mainMinimum: 480) == 180
        )
        #expect(
            SplitLayoutMath.stepped(from: 200, delta: 16, available: 800, minimum: 180, maximum: 400, mainMinimum: 480) == 216
        )
        #expect(SplitLayoutMath.shouldCollapse(available: 500, threshold: 640))
        #expect(!SplitLayoutMath.shouldCollapse(available: 640, threshold: 640))
    }

    @Test("DestructiveActionState requires explicit request before confirm and resets after perform")
    func destructiveActionState() {
        var state = DestructiveActionState()
        #expect(state.phase == .idle)
        #expect(state.confirm() == .ignored)

        state.request()
        #expect(state.phase == .confirming)
        state.cancel()
        #expect(state.phase == .idle)

        state.request()
        #expect(state.confirm() == .perform)
        #expect(state.phase == .idle)
        #expect(state.confirm() == .ignored)

        let text = DestructiveActionText(trigger: "Remove…", question: "Remove plugin?", confirm: "Remove")
        #expect(text.cancel == "Cancel")
    }

    @Test("SegmentOptions validates count 2...5 and uniqueness")
    func segmentOptionsValidation() {
        let one = [SegmentOption("a", label: "A")]
        #expect(throws: SegmentOptionsError.count(1)) {
            _ = try SegmentOptions(one)
        }
        #expect(SegmentOptions.validated(one) == nil)

        let dup = [SegmentOption("a", label: "A"), SegmentOption("a", label: "A2")]
        #expect(throws: SegmentOptionsError.duplicateValue) {
            _ = try SegmentOptions(dup)
        }

        let six = (1...6).map { SegmentOption($0, label: "\($0)") }
        #expect(throws: SegmentOptionsError.count(6)) {
            _ = try SegmentOptions(six)
        }

        let valid = SegmentOptions.validated([
            SegmentOption("live", label: "Live", count: 3),
            SegmentOption("all", label: "All"),
        ])
        #expect(valid?.options.count == 2)
    }

    @Test("TokenDraftCommit trims whitespace and rejects empty or duplicate values")
    func tokenDraftCommit() {
        let existing = [TokenItem(id: "work/ios", label: "work > ios", secondaryLabel: "+2 nested")]
        #expect(TokenDraftCommit.evaluate(draft: "   \n ", existing: existing) == .empty)
        #expect(!TokenDraftCommit.empty.clearsDraft)

        #expect(TokenDraftCommit.evaluate(draft: " work/ios ", existing: existing) == .duplicate("work/ios"))
        #expect(TokenDraftCommit.evaluate(draft: "work > ios", existing: existing) == .duplicate("work > ios"))
        #expect(!TokenDraftCommit.duplicate("work/ios").clearsDraft)

        let added = TokenDraftCommit.evaluate(draft: "  personal  ", existing: existing)
        #expect(added == .add("personal"))
        #expect(added.clearsDraft)
    }

    @Test("ValidationState and ProtectedCapabilityState report honest form states")
    func formFieldStates() {
        #expect(ValidationState.idle.errorMessage == nil)
        #expect(!ValidationState.valid.isInvalid)
        #expect(ValidationState.invalid("Required").isInvalid)
        #expect(ValidationState.invalid("Required").errorMessage == "Required")

        let protected = ProtectedCapabilityState(isEnabled: true, isProtected: true, reason: "Required by host")
        #expect(!protected.isEditable)
        #expect(protected.isEnabled)
        #expect(protected.reason == "Required by host")
    }

    @Test("TableSortState toggles active column direction and resets direction on column switch")
    func dataTableState() {
        var sort = TableSortState(columnID: "name")
        #expect(sort.direction == .ascending)

        sort.toggle(columnID: "name")
        #expect(sort == TableSortState(columnID: "name", direction: .descending))

        sort.toggle(columnID: "updated")
        #expect(sort == TableSortState(columnID: "updated", direction: .ascending))

        let col = TableColumnSpec(id: "name", title: "Name", minWidth: 140, priority: 1, isSortable: true)
        #expect(col.id == "name")
        #expect(col.isSortable)
    }

    @Test("SearchHighlightState navigates bounds and normalizes queries")
    func searchHighlightState() {
        let ids = ["a", "b", "c"]
        #expect(SearchHighlightState.move(nil, by: 1, in: ids) == "a")
        #expect(SearchHighlightState.move(nil, by: -1, in: ids) == "c")
        #expect(SearchHighlightState.move("a", by: 1, in: ids) == "b")
        #expect(SearchHighlightState.move("c", by: 5, in: ids) == "c")
        #expect(SearchHighlightState.move("a", by: -5, in: ids) == "a")
        #expect(SearchHighlightState.move("a", by: 1, in: []) == nil)

        #expect(SearchHighlightState.normalize("  hello  ", previous: "hello") == nil)
        #expect(SearchHighlightState.normalize("  hello world  ", previous: "hello", limit: 7) == "hello w")
    }

    @Test("OpenSlotPrimitive resolves contributions, developer drafts, triggers, debug outlines, and hidden")
    func openSlotResolution() {
        let item = SlotContributionItem(id: "c1", title: "Status", summary: "Live status", sourceProvider: "core")
        let draft = SlotDraftItem(slotID: "slot.footer", title: "Draft", summary: "Pending", isReady: true)

        #expect(OpenSlotPrimitive.resolve(slotID: "slot.footer", contributions: [item], hook: nil) == .contributions([item]))
        #expect(OpenSlotPrimitive.resolve(slotID: "slot.footer", contributions: [], hook: nil) == .hidden)
        #expect(OpenSlotPrimitive.resolve(slotID: "slot.footer", contributions: [], hook: InspectionHook(mode: .off)) == .hidden)

        let debugHook = InspectionHook(mode: .debug)
        #expect(OpenSlotPrimitive.resolve(slotID: "slot.footer", contributions: [], hook: debugHook) == .debugOutline)

        let debugNoSlots = InspectionHook(mode: .debug, visibleLevels: [.atom])
        #expect(OpenSlotPrimitive.resolve(slotID: "slot.footer", contributions: [], hook: debugNoSlots) == .hidden)

        let devWithDraft = InspectionHook(mode: .developer, activeSlotDraft: draft)
        #expect(OpenSlotPrimitive.resolve(slotID: "slot.footer", contributions: [], hook: devWithDraft) == .developerDraft(draft))
        #expect(OpenSlotPrimitive.resolve(slotID: "slot.other", contributions: [], hook: devWithDraft) == .developerTrigger)
    }

    @Test("DiscardingClipboard conforms to ClipboardWriting")
    @MainActor
    func clipboardWriting() {
        let clipboard: any ClipboardWriting = DiscardingClipboard()
        clipboard.write("sample")
    }
}

extension PrimitivesTests {
    @Test @MainActor func clipboardUsesOnlyTheSuppliedWriter() {
        let disconnected = SystemClipboard()
        #expect(!disconnected.isAvailable)
        disconnected.write("ignored")
        var writes: [String] = []
        let clipboard: any ClipboardWriting = SystemClipboard { writes.append($0) }
        #expect(clipboard.isAvailable)
        clipboard.write("one")
        clipboard.write("two")
        #expect(writes == ["one", "two"])
    }
}
