import Testing
import UIBase

@Suite("Dock membership and selection")
struct DockGroupTests {
    @Test("Only distinct panes need tabs")
    func displayTransitions() {
        var group = DockGroup<Int>(items: [])
        #expect(group.selection == nil)
        #expect(!group.showsTabs)
        group.reconcile([1, 1])
        #expect(group.items == [1])
        #expect(group.selection == 1)
        #expect(!group.showsTabs)
        group.reconcile([2, 1, 2])
        #expect(group.items == [2, 1])
        #expect(group.selection == 2)
        #expect(group.showsTabs)
        group.reconcile([1])
        #expect(group.selection == 1)
        #expect(!group.showsTabs)
        group.reconcile([])
        #expect(group.selection == nil)
        #expect(!group.showsTabs)
    }

    @Test("Restore the selected pane only if present")
    func initialSelection() {
        let group = DockGroup(items: ["b", "a", "b"], selection: "a")
        #expect(group.items == ["b", "a"])
        #expect(group.selection == "a")
        #expect(DockGroup(items: [1, 2], selection: 3).selection == 1)
        #expect(DockGroup(items: [], selection: 3).selection == nil)
    }

    @Test("Reordering and removing other panes preserve the active pane")
    func selectionByIdentity() {
        var group = DockGroup(items: [1, 2, 3])
        #expect(group.selection == 1)
        group.select(2)
        group.select(4)
        #expect(group.selection == 2)
        group.reconcile([3, 2, 1])
        #expect(group.selection == 2)
        group.reconcile([2, 3])
        #expect(group.selection == 2)
        group.reconcile([3, 2, 3])
        #expect(group.items == [3, 2])
        #expect(group.selection == 2)
    }

    @Test("The last new pane gains focus even if inserted before the active pane")
    func insertions() {
        var group = DockGroup(items: [1, 2])
        group.reconcile([3, 1, 4, 2, 3])
        #expect(group.selection == 4)
        group.reconcile([3, 5, 1])
        #expect(group.selection == 5)
    }

    @Test("Closing the active pane selects its next surviving neighbor, then the previous one")
    func removal() {
        var group = DockGroup(items: [1, 2, 3, 4], selection: 2)
        group.reconcile([4, 1])
        #expect(group.selection == 4)
        group.reconcile([1])
        #expect(group.selection == 1)
        group.reconcile([1, 2, 3])
        group.reconcile([1, 2])
        #expect(group.selection == 2)
    }
}
