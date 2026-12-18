import AppKit
import SwiftUI
import Testing
import UIBase
import WorkshopTheme
import WorkshopUI

@MainActor
struct DockInteractionTests {
    private final class Editor: NSTextField {
        var inspectionMode: InspectionMode?
    }

    private struct Pane: NSViewRepresentable {
        let id: Int

        func makeNSView(context: Context) -> Editor {
            let field = Editor()
            field.tag = id
            return field
        }

        func updateNSView(_ field: Editor, context: Context) {
            field.isEnabled = context.environment.isEnabled
            field.inspectionMode = context.environment.inspectionHook?.mode
        }
    }

    private func editors(in view: NSView) -> [Editor] {
        if let editor = view as? Editor { return [editor] }
        return view.subviews.flatMap { editors(in: $0) }
    }

    private func dock(_ group: DockGroup<Int>) -> some View {
        DockPaneGroup("Right dock", group: group, title: { "Pane \($0)" }, select: { _ in }) { id in
            Pane(id: id)
        }
        .environment(\.inspectionHook, InspectionHook(mode: .developer))
        .frame(width: 400, height: 500)
    }

    @Test func mountedEditorSurvivesTabSwitchReorderingAndClosingItsNeighbor() throws {
        _ = NSApplication.shared
        var group = DockGroup(items: [1])
        let host = NSHostingView(rootView: dock(group))
        let bounds = NSRect(x: 0, y: 0, width: 400, height: 500)
        let window = NSWindow(contentRect: bounds, styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        defer { window.close() }
        window.contentView = host
        host.layoutSubtreeIfNeeded()
        let first = try #require(editors(in: host).first)
        first.stringValue = "Unsent draft"
        let originalWidth = first.frame.width
        #expect(originalWidth > 0)

        group.reconcile([1, 2])
        host.rootView = dock(group)
        host.layoutSubtreeIfNeeded()
        let second = try #require(editors(in: host).first { $0.tag == 2 })
        #expect(!first.isEnabled)
        #expect(first.inspectionMode == nil)
        #expect(second.isEnabled)
        #expect(second.inspectionMode == .developer)
        #expect(second.frame.width == originalWidth)

        group.select(1)
        group.reconcile([2, 1])
        host.rootView = dock(group)
        host.layoutSubtreeIfNeeded()
        #expect(first.isEnabled)
        #expect(first.inspectionMode == .developer)
        #expect(!second.isEnabled)
        #expect(second.inspectionMode == nil)
        #expect(first.frame.width == originalWidth)
        #expect(editors(in: host).count == 2)

        group.reconcile([1])
        host.rootView = dock(group)
        host.layoutSubtreeIfNeeded()
        let remaining = editors(in: host)
        #expect(remaining.count == 1)
        #expect(remaining.first === first)
        #expect(remaining.first?.stringValue == "Unsent draft")
        #expect(first.frame.width == originalWidth)
    }

    private func mount(_ content: some View) -> NSWindow {
        _ = NSApplication.shared
        let bounds = NSRect(x: 0, y: 0, width: 1020, height: 700)
        let window = NSWindow(contentRect: bounds, styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        let host = NSHostingView(rootView: content
            .environment(\.accessibilityEnabled, true)
            .frame(width: bounds.width, height: bounds.height))
        host.frame = bounds
        window.contentView = host
        host.layoutSubtreeIfNeeded()
        host.displayIfNeeded()
        return window
    }

    // SwiftUI exposes AppKit accessibility selectors without formal NSAccessibilityProtocol conformance.
    private func find(_ name: String, in node: NSObject) -> NSObject? {
        let element = node as AnyObject
        if element.accessibilityLabel?() == name || element.accessibilityTitle?() == name {
            return node
        }
        for case let child as NSObject in element.accessibilityChildren?() ?? [] {
            if let match = find(name, in: child) { return match }
        }
        return nil
    }

    @Test func tabPressAndArrowKeysWrapFromEachEnd() throws {
        var selected: Int?
        let content = DockPaneGroup(
            "Left dock", group: DockGroup<Int>(items: [1, 2, 3]),
            title: { "Pane \($0)" }, select: { selected = $0 }
        ) { id in
            Text("Details \(id)")
        }
        let window = mount(content)
        defer { window.close() }
        let root = try #require(window.contentView)
        window.recalculateKeyViewLoop()
        let firstTab = try #require(root.nextKeyView)
        let lastTab = try #require(firstTab.nextKeyView?.nextKeyView)
        #expect(window.makeFirstResponder(lastTab))
        root.layoutSubtreeIfNeeded()
        let point = CGPoint(x: lastTab.frame.midX, y: root.bounds.height - lastTab.frame.midY)
        let hit = try #require(root.accessibilityHitTest(window.convertPoint(toScreen: point))) as AnyObject
        try #require(hit.accessibilityLabel?() == "Pane 3")
        #expect(hit.accessibilityPerformPress?() == true)
        #expect(selected == 3)
        try arrow(true, in: window)
        #expect(selected == 1)
        root.layoutSubtreeIfNeeded()
        #expect(window.makeFirstResponder(firstTab))
        try arrow(false, in: window)
        #expect(selected == 3)
    }

    private func arrow(_ right: Bool, in window: NSWindow) throws {
        let key = right ? "\u{F703}" : "\u{F702}"
        let event = try #require(NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: [.function, .numericPad],
            timestamp: 0, windowNumber: window.windowNumber, context: nil, characters: key,
            charactersIgnoringModifiers: key, isARepeat: false, keyCode: right ? 124 : 123
        ))
        window.sendEvent(event)
    }

    @Test func resizeAndRecover() throws {
        var revealed: DockLocation?
        var left: Double?
        var bottom: Double?
        let host = DockableWorkspaceHost(
            leadingWidth: 440, trailingWidth: 460, bottomHeight: 220,
            onRevealSide: { revealed = $0 },
            onResizeLeading: { left = $0 },
            onResizeTrailing: { _ in },
            onResizeBottom: { bottom = $0 },
            main: { Text("Center") }, leading: { Text("Left pane") },
            trailing: { Text("Right pane") }, bottom: { Text("Bottom pane") }
        )
        let window = mount(host)
        defer { window.close() }
        let root = try #require(window.contentView)
        let reveal = try #require(find("Expand Right dock", in: root)) as AnyObject
        #expect(reveal.accessibilityPerformPress?() == true)
        #expect(revealed == .trailing)
        let side = try #require(find("Resize left dock", in: root)) as AnyObject
        #expect(side.accessibilityPerformIncrement?() == true)
        #expect(left == 440 + ThemeTokens.helms.space.s4)
        let handle = try #require(find("Resize bottom dock", in: root)) as AnyObject
        #expect(handle.accessibilityPerformDecrement?() == true)
        #expect(bottom == 220 - ThemeTokens.helms.space.s4)
    }
}

extension DockInteractionTests {
    /// SwiftUI exposes accessibility actions as Objective-C optional selectors.
    private func press(_ label: String, in root: NSView) throws {
        let element = try #require(find(label, in: root), "Missing action \(label)") as AnyObject
        try #require(element.accessibilityPerformPress?() == true)
        root.layoutSubtreeIfNeeded()
    }

    @Test func copyPassesTheUnmodifiedValueToTheInjectedWriter() throws {
        var writes: [String] = []
        let writer = SystemClipboard { writes.append($0) }
        let value = "  Package@1.2.3\n"
        let window = mount(CopyButton(value: value, accessibilityName: "version", clipboard: writer))
        defer { window.close() }
        let root = try #require(window.contentView)
        #expect(writes.isEmpty)
        try press("Copy version", in: root)
        #expect(writes == [value])
    }

    @Test(arguments: [false, true])
    func paginationReportsOnlyExplicitPageRequests(_ compact: Bool) throws {
        var selections: [Int] = []
        let width: Double = compact ? 200 : 480
        let bar = PaginationBar(
            currentPage: 2, totalPages: 5, totalItems: 25, displayRange: 11...15,
            availableWidth: width, onSelectPage: { selections.append($0) }
        )
        let window = mount(bar.frame(width: width))
        defer { window.close() }
        let root = try #require(window.contentView)
        #expect(selections.isEmpty)
        try press("Previous page", in: root)
        try press("Next page", in: root)
        if compact {
            #expect(find("First page", in: root) == nil)
            #expect(find("Last page", in: root) == nil)
            #expect(selections == [1, 3])
        } else {
            try press("First page", in: root)
            try press("Last page", in: root)
            #expect(selections == [1, 3, 0, 4])
        }
    }

    @Test func cancellationAndConfirmationAreDistinctActions() throws {
        var accepted = 0
        let prompt = DestructiveActionText(trigger: "Remove…", question: "Remove this draft?", confirm: "Remove")
        let window = mount(DestructiveAction(prompt) { accepted += 1 })
        defer { window.close() }
        let root = try #require(window.contentView)
        try press("Remove…", in: root)
        try press("Cancel", in: root)
        #expect(accepted == 0)
        try press("Remove…", in: root)
        try press("Remove", in: root)
        #expect(accepted == 1)
    }
}

extension DockInteractionTests {
    @Test func dockPreferencesUseSeparateActions() throws {
        let policy = DockablePanelPolicy(panelID: "outline", title: "Outline", allowedLocations: [.trailing])
        var state = DockablePanelState(policy: policy)
        let binding = Binding(get: { state }, set: { state = $0 })
        let dock = DockablePanelChrome(policy: policy, state: binding, content: { Text("Headings") },
                                       footer: { Text("One heading") })
        let window = mount(dock)
        defer { window.close() }
        let root = try #require(window.contentView)
        try press("Unpin Outline", in: root)
        #expect(!state.isPinned && state.isExpanded)
        try press("Collapse Outline", in: root)
        #expect(!state.isExpanded && !state.isPinned)
    }

    @Test func sideRailControlsPreserveIndependentWidths() throws {
        var layout = SideRailLayout()
        let binding = Binding(get: { layout }, set: { layout = $0 })
        let shell = SideRailShell(layout: binding, leadingTitle: "Files", trailingTitle: "Outline",
                                  leading: { Text("Files") }, main: { Text("Body") }, trailing: { Text("Headings") })
        let window = mount(shell)
        defer { window.close() }
        let root = try #require(window.contentView)
        let resize = try #require(find("Resize Files", in: root)) as AnyObject
        #expect(resize.accessibilityPerformIncrement?() == true)
        #expect(layout.leading.width == SideRailState.defaultWidth + SideRailState.keyboardStep)
        #expect(layout.trailing.width == SideRailState.defaultWidth)
        try press("Unpin Files", in: root)
        try press("Collapse Outline", in: root)
        #expect(!layout.leading.isPinned && layout.leading.isExpanded)
        #expect(!layout.trailing.isExpanded && layout.trailing.isPinned)
        let closed = mount(shell)
        defer { closed.close() }
        let closedRoot = try #require(closed.contentView)
        try press("Expand Outline", in: closedRoot)
        #expect(layout.trailing.isExpanded)
    }

    @Test func splitClampsTheRequestedWidthOnAdjustment() throws {
        var requests: [Double] = []
        let split = ResizableSplit(secondaryWidth: 558, maximumSecondaryWidth: 560,
                                   onResize: { width, _ in requests.append(width) },
                                   primary: { Text("Body") }, secondary: { Text("Details") })
        let window = mount(split)
        defer { window.close() }
        let root = try #require(window.contentView)
        let divider = try #require(find("Inspector width", in: root)) as AnyObject
        #expect(divider.accessibilityPerformIncrement?() == true)
        #expect(divider.accessibilityPerformDecrement?() == true)
        #expect(requests == [540, 540 - SplitLayoutMath.defaultKeyboardStep])
    }

    @Test func unpinnedDrawersCanBePreviewedFromTheirTabs() throws {
        let dock = DockableWorkspaceHost(
            leadingWidth: 240, trailingWidth: 260, bottomHeight: 150,
            leadingPinned: false, trailingPinned: false, bottomPinned: false,
            main: { Text("Body") }, leading: { Button("Sources") {} },
            trailing: { Button("Properties") {} }, bottom: { Button("Activity") {} }
        )
        let window = mount(dock)
        defer { window.close() }
        let root = try #require(window.contentView)
        for (label, contents) in [("Expand Left dock", "Sources"), ("Expand Right dock", "Properties"),
                                  ("Preview Bottom dock", "Activity")] {
            #expect(find(contents, in: root) == nil)
            try press(label, in: root)
            #expect(find(contents, in: root) != nil)
        }
    }

    @Test func formActionsOnlyAffectTheirOwnBinding() throws {
        var text = "Article"
        var query = "Heading"
        var searches: [String] = []
        var removals: [String] = []
        var tags: [String] = []
        let window = mount(VStack {
            TextInput("Title", text: Binding(get: { text }, set: { text = $0 }), isClearable: true)
            SearchBar(query: Binding(get: { query }, set: { query = $0 }), onQueryChange: { searches.append($0) })
            TokenInput(values: ["docs"], draft: .constant(""), onAdd: { _ in }, onRemove: { removals.append($0) })
            TagChips(chips: [TagChip(id: "tag0", label: "Design")], draft: .constant(""),
                     onAdd: { _ in }, onRemove: { tags.append($0.id) })
        })
        defer { window.close() }
        let root = try #require(window.contentView)
        try press("Clear Title", in: root)
        #expect(text.isEmpty && query == "Heading" && searches.isEmpty)
        try press("Clear search", in: root)
        #expect(query.isEmpty && searches == [""])
        try press("Remove docs", in: root)
        try press("Remove Design", in: root)
        #expect(removals == ["docs"])
        #expect(tags == ["tag0"])
    }

    @Test func controlsSendTypedSelectionChanges() throws {
        var expanded = false
        var visible = false
        var selected = "open"
        var navigation: [String] = []
        let options = try SegmentOptions([SegmentOption("open", label: "Open"), SegmentOption("closed", label: "Closed")])
        let window = mount(VStack {
            DisclosureSection("Section", isExpanded: Binding(get: { expanded }, set: { expanded = $0 })) {
                Text("Content")
            }
            Toggle("Show files", isOn: Binding(get: { visible }, set: { visible = $0 })).toggleStyle(.switchControl)
            SegmentedControl("Status", options: options, selection: Binding(get: { selected }, set: { selected = $0 }))
            BreadcrumbBar(items: [BreadcrumbItem(id: "root", title: "Library"),
                                  BreadcrumbItem(id: "leaf", title: "Overview")],
                          onSelect: { navigation.append($0.id) })
        })
        defer { window.close() }
        let root = try #require(window.contentView)
        try press("Section", in: root)
        try press("Show files", in: root)
        try press("Closed", in: root)
        try press("Navigate to Library", in: root)
        #expect(expanded && visible)
        #expect(selected == "closed")
        #expect(navigation == ["root"])
        #expect(find("Navigate to Overview", in: root) == nil)
    }

    @Test func developerActionsPreserveTheSlotAndSeamIdentities() throws {
        var slots: [String] = []
        var mentions: [String] = []
        let draft = SlotDraftItem(slotID: "edit", title: "Save", summary: "Store", isReady: true)
        let hook = InspectionHook(mode: .developer, activeSlotDraft: draft, onSelectOpenSlot: { slots.append($0) })
        let seam = SeamDescriptor(id: "main", label: "Sidebar", kind: .surface)
        let interaction = SeamInteraction(seam: seam, isInspecting: true, isSelected: true,
                                          onMention: { mentions.append(seam.id) })
        let policy = DockablePanelPolicy(panelID: "files", title: "Files")
        let window = mount(VStack {
            OpenSlot(slotID: "create", label: "Add")
            OpenSlot(slotID: "edit", label: "Update")
            DockablePanelChrome(policy: policy, state: .constant(DockablePanelState(policy: policy)),
                                seamInteraction: interaction, headerAccessory: { Text("Actions") },
                                content: { Text("Items") })
        }.environment(\.inspectionHook, hook))
        defer { window.close() }
        let root = try #require(window.contentView)
        try press("Add contribution to Add", in: root)
        try press("Draft in Update: Save", in: root)
        try press("Mention Sidebar", in: root)
        #expect(slots == ["create", "edit"])
        #expect(mentions == ["main"])
    }
}

extension DockInteractionTests {
    @Test func pagedGridWritesBackItsRequestedPage() throws {
        var page = 0
        let values = (0..<30).map { SegmentOption($0, label: "Item \($0)") }
        let grid = ResponsivePagedList(
            items: values, estimatedRowHeight: 36, minimumColumnWidth: 160,
            page: Binding(get: { page }, set: { page = $0 })
        ) { item in
            Text(verbatim: item.label)
        }
        let window = mount(grid.frame(width: 520, height: 210))
        defer { window.close() }
        let root = try #require(window.contentView)
        try press("Next page", in: root)
        #expect(page == 1)
    }

    @Test func sortableTableEmitsTheOriginalSelection() throws {
        let column = DataTableColumn<SegmentOption<Int>>(spec:
            TableColumnSpec(id: "name", title: "Name", minWidth: 140, priority: 1, isSortable: true)
        ) { value in Text(verbatim: value.label) }
        let values = (0..<30).map { SegmentOption($0, label: "Item \($0)") }
        var sort = TableSortState(columnID: "name", direction: .ascending)
        var selection: SegmentOption<Int>?
        let table = DataTable(rows: values, columns: [column],
                              sort: Binding(get: { sort }, set: { sort = $0 }), onSelect: { selection = $0 })
        let window = mount(table.frame(width: 520, height: 250))
        defer { window.close() }
        let root = try #require(window.contentView)
        try press("Sort by Name", in: root)
        #expect(sort.direction == .descending)
        try press("Row 1", in: root)
        #expect(selection == values[1])
        try press("Next page", in: root)
        #expect(find("Row 1", in: root) == nil)
    }

    @Test func componentTreeSelectionAndBreadcrumbPreserveIdentity() throws {
        let page = ComponentDescriptor(id: "page", name: "Library", atomicLevel: .page, kind: .surface)
        let child = ComponentDescriptor(id: "search", name: "Filter", atomicLevel: .atom, kind: .control)
        let frame = CGRect(x: 0, y: 0, width: 120, height: 40)
        let snapshots = [
            ComponentGeometrySnapshot(descriptor: page, frame: frame),
            ComponentGeometrySnapshot(descriptor: child, parentID: page.id, depth: 1, frame: frame)
        ]
        var ids: [String] = []
        let tree = ComponentTreeView(snapshots: snapshots, selectedID: child.id, hoveredID: nil,
                                     searchQuery: .constant(""), onSelect: { ids.append($0.id) }, onHover: { _ in })
        let window = mount(tree)
        defer { window.close() }
        let root = try #require(window.contentView)
        try press("Atom Filter, 120 by 40", in: root)
        try press("Navigate to Library", in: root)
        #expect(ids == [child.id, page.id])
    }

    @Test func actionsUseTheirCommandIDsAndKeepOtherBindingsIntact() throws {
        var expanded = false
        var commands: [String] = []
        var dismissed = false
        let steps = [WorkedStep(id: "build", title: "Build", status: .done(seconds: 8))]
        let window = mount(VStack {
            WorkedSteps(steps: steps, elapsedSeconds: 8, isExpanded: Binding(get: { expanded }, set: { expanded = $0 }))
            ToastCard(tone: .info, title: "Complete", message: "Your build is ready.",
                      actions: [ToastAction(id: "logs", label: "Read logs")],
                      onAction: { commands.append($0) }, onDismiss: { dismissed = true })
        })
        defer { window.close() }
        let root = try #require(window.contentView)
        try press("Worked for 8.0s", in: root)
        #expect(expanded)
        try press("Read logs", in: root)
        #expect(commands == ["logs"])
        #expect(!dismissed)
        try press("Dismiss notification", in: root)
        #expect(dismissed)
    }
}

extension DockInteractionTests {
    @Test func smallerResultsResetTheBoundPage() throws {
        _ = NSApplication.shared
        var page = 4
        func grid(_ count: Int) -> some View {
            ResponsivePagedList(
                items: (0..<count).map { SegmentOption($0, label: "Item \($0)") },
                estimatedRowHeight: 36, page: Binding(get: { page }, set: { page = $0 })
            ) { item in Text(verbatim: item.label) }
                .frame(width: 500, height: 220)
        }
        let host = NSHostingView(rootView: grid(100))
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 500, height: 220),
                              styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        defer { window.close() }
        window.contentView = host
        host.layoutSubtreeIfNeeded()
        #expect(page == 4)
        host.rootView = grid(0)
        host.layoutSubtreeIfNeeded()
        #expect(page == 0)
    }

    @Test func disclosureKeepsSecretInputBoundToItsValue() throws {
        var value = "fixture"
        let field = SecureInput("Access code", text: Binding(get: { value }, set: { value = $0 }))
        let window = mount(field)
        defer { window.close() }
        let root = try #require(window.contentView)
        try press("Reveal Access code", in: root)
        try press("Hide Access code", in: root)
        #expect(value == "fixture")
    }

    @Test func inspectorOffersAnEmptyStateBeforeSelection() throws {
        let tree = ComponentTreeView(snapshots: [], selectedID: nil, hoveredID: nil,
                                     searchQuery: .constant(""), onSelect: { _ in }, onHover: { _ in })
        let audit = ElementAuditList(findings: [], contrastRatio: nil)
        let window = mount(HStack {
            tree
            audit
        })
        defer { window.close() }
        let root = try #require(window.contentView)
        #expect(tree.selectedAncestorChain.isEmpty)
        #expect(tree.filteredSnapshots.isEmpty)
        #expect(find("Next page", in: root) == nil)
    }

    @Test func headerActionsRemainAvailableWhenASheetOmitsItsFooter() throws {
        var closes = 0
        var saved = 0
        let window = mount(SheetFrame(title: "Draft", onDone: { closes += 1 },
                                      headerActions: { Button("Save") { saved += 1 } },
                                      content: { Text("Content") }))
        defer { window.close() }
        let root = try #require(window.contentView)
        try press("Save", in: root)
        #expect(saved == 1 && closes == 0)
        try press("Done", in: root)
        #expect(closes == 1)
    }
}
