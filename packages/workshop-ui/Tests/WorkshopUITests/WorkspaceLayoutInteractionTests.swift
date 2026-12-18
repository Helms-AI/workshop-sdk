import AppKit
import SwiftUI
import Testing
import UIBase
import WorkshopUI

@MainActor
struct WorkspaceLayoutInteractionTests {
    private func mount<Content: View>(_ content: Content) -> (NSWindow, NSHostingView<Content>) {
        _ = NSApplication.shared
        let bounds = NSRect(x: 0, y: 0, width: 1_200, height: 640)
        let window = NSWindow(contentRect: bounds, styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        let root = NSHostingView(rootView: content)
        root.frame = bounds
        window.contentView = root
        root.layoutSubtreeIfNeeded()
        root.displayIfNeeded()
        return (window, root)
    }

    // SwiftUI accessibility elements expose these AppKit selectors without adopting NSAccessibilityProtocol.
    private func find(_ label: String, in node: NSObject) -> NSObject? {
        let element = node as AnyObject
        if element.accessibilityLabel?() == label || element.accessibilityTitle?() == label { return node }
        for case let child as NSObject in element.accessibilityChildren?() ?? [] {
            if let match = find(label, in: child) { return match }
        }
        return nil
    }

    private func press(_ label: String, in root: NSView) throws {
        let button = try #require(find(label, in: root), "Missing action \(label)") as AnyObject
        try #require(button.accessibilityPerformPress?() == true)
        root.layoutSubtreeIfNeeded()
    }

    @Test func repinningClearsAllPreviewsBeforeTheNextUnpin() throws {
        func dock(pinned: Bool) -> some View {
            DockableWorkspaceHost(
                leadingWidth: 240, trailingWidth: 260, bottomHeight: 150,
                leadingPinned: pinned, trailingPinned: pinned, bottomPinned: pinned,
                leadingEdgeTabs: [DockEdgeTabItem(id: "files", title: "Files")],
                trailingEdgeTabs: [DockEdgeTabItem(id: "outline", title: "Outline")],
                bottomEdgeTabs: [DockEdgeTabItem(id: "activity", title: "Activity")],
                main: { Text("Document") }, leading: { Button("New file") {} },
                trailing: { Button("Show headings") {} }, bottom: { Button("Clear history") {} }
            )
            .environment(\.accessibilityEnabled, true)
            .transaction { $0.disablesAnimations = true }
        }

        let (window, root) = mount(dock(pinned: false))
        defer { window.close() }
        let edges = [("Expand Files", "New file"), ("Expand Outline", "Show headings"),
                     ("Preview Activity", "Clear history")]
        for (tab, action) in edges {
            try press(tab, in: root)
            #expect(find(action, in: root) != nil)
        }
        root.rootView = dock(pinned: true)
        root.layoutSubtreeIfNeeded()
        for (tab, action) in edges {
            #expect(find(tab, in: root) == nil)
            #expect(find(action, in: root) != nil)
        }
        root.rootView = dock(pinned: false)
        root.layoutSubtreeIfNeeded()
        for (tab, action) in edges {
            #expect(find(tab, in: root) != nil)
            #expect(find(action, in: root) == nil)
        }
    }

    @Test func focusedDividerUsesItsConfiguredArrowStep() throws {
        var widths: [Double] = []
        let divider = ResizeDivider(width: 310, keyboardStep: 24) { widths.append($0) }
        let (window, root) = mount(divider)
        defer { window.close() }
        window.recalculateKeyViewLoop()
        let focus = try #require(root.nextKeyView)
        try #require(window.makeFirstResponder(focus))
        root.layoutSubtreeIfNeeded()
        for (characters, keyCode) in [("\u{F702}", UInt16(123)), ("\u{F703}", UInt16(124))] {
            let key = try #require(NSEvent.keyEvent(
                with: .keyDown, location: .zero, modifierFlags: [.function, .numericPad],
                timestamp: 0, windowNumber: window.windowNumber, context: nil, characters: characters,
                charactersIgnoringModifiers: characters, isARepeat: false, keyCode: keyCode
            ))
            window.sendEvent(key)
        }
        #expect(widths == [334, 286])
    }

    @Test func filteringRowsResetsThePageEvenWhenTheTableFillsAgain() throws {
        let column = DataTableColumn<SegmentOption<Int>>(spec:
            TableColumnSpec(id: "name", title: "Name", minWidth: 120, priority: 1)
        ) { value in Text(verbatim: value.label) }
        func table(_ count: Int) -> some View {
            DataTable(rows: (0..<count).map { SegmentOption($0, label: "File \($0)") },
                      columns: [column], onSelect: { _ in })
                .frame(width: 400, height: 240)
                .environment(\.accessibilityEnabled, true)
        }
        let (window, root) = mount(table(40))
        defer { window.close() }
        try press("Last page", in: root)
        #expect(find("Row 0", in: root) == nil)
        root.rootView = table(1)
        root.layoutSubtreeIfNeeded()
        #expect(find("Next page", in: root) == nil)
        #expect(find("Row 0", in: root) != nil)
        root.rootView = table(40)
        root.layoutSubtreeIfNeeded()
        #expect(find("Next page", in: root) != nil)
        #expect(find("Row 0", in: root) != nil)
    }

    @Test func pinningACollapsedRailReopensItAtItsSavedWidth() throws {
        let leading = SideRailState(width: 250)
        var layout = SideRailLayout(leading: leading, trailing: SideRailState(
            isExpanded: false, isPinned: false, width: 330
        ))
        let shell = SideRailShell(
            layout: Binding(get: { layout }, set: { layout = $0 }),
            leadingTitle: "Files", trailingTitle: "Inspector",
            leading: { Text("Files") }, main: { Text("Document") }, trailing: { Text("Properties") }
        )
        let (window, root) = mount(shell.environment(\.accessibilityEnabled, true))
        defer { window.close() }
        #expect(find("Expand Inspector", in: root) != nil)
        try press("Pin Inspector", in: root)
        #expect(layout.trailing == SideRailState(isExpanded: true, isPinned: true, width: 330))
        #expect(layout.leading == leading)
    }

    private struct Marker: NSViewRepresentable {
        let title: String

        func makeNSView(context: Context) -> NSTextField {
            NSTextField(labelWithString: title)
        }

        func updateNSView(_ field: NSTextField, context: Context) {
            field.stringValue = title
        }
    }

    @Test(arguments: [true, false])
    func minimalWindowKeepsTheStageBetweenItsBarAndFooter(_ showHeader: Bool) throws {
        let shell = WindowShell(minHeight: 480, bar: { Marker(title: "Bar") }) {
            SplashStageLayout(
                showSidebar: !showHeader, showHeader: showHeader,
                backdrop: { Color.clear },
                headerLeading: { Marker(title: "Start") }, headerTrailing: { Marker(title: "End") },
                heroStage: { Marker(title: "Document") },
                rosterStrip: { Text("Team") }, authPanel: { Marker(title: "Account") },
                telemetryPanel: { Text("Ready") }, footerCenter: { Marker(title: "Footer") }
            )
        }
        let (window, root) = mount(shell)
        defer { window.close() }
        func frame(_ title: String, in view: NSView) -> NSRect? {
            if let label = view as? NSTextField, label.stringValue == title {
                return label.convert(label.bounds, to: nil)
            }
            for child in view.subviews {
                if let match = frame(title, in: child) { return match }
            }
            return nil
        }
        #expect((frame("Start", in: root) != nil) == showHeader)
        #expect((frame("End", in: root) != nil) == showHeader)
        #expect((frame("Account", in: root) != nil) == !showHeader)
        let bar = try #require(frame("Bar", in: root))
        let stage = try #require(frame("Document", in: root))
        let footer = try #require(frame("Footer", in: root))
        #expect(stage.height > 0)
        #expect(stage.maxY <= bar.minY)
        #expect(stage.minY >= footer.maxY)
        #expect(stage.minX > root.bounds.midX)
    }
}
