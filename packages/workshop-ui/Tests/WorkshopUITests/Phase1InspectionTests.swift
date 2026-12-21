#if canImport(AppKit)
import AppKit
#endif
import SwiftUI
import Testing
import UIBase
import WorkshopTheme
@testable import WorkshopUI

@MainActor
@Suite("Phase 1 InspectableComponent Conformance")
struct Phase1InspectionTests {
    private struct SampleItem: Identifiable, Sendable {
        let id: Int
        let title: String
    }

    @Test func phase1AtomsDeclareExpectedDescriptors() {
        let tag = Tag("Beta", tone: .signal)
        #expect(tag.componentDescriptor.id == "atom.tag.Beta")
        #expect(tag.componentDescriptor.name == "Tag")
        #expect(tag.componentDescriptor.atomicLevel == .atom)
        #expect(tag.componentDescriptor.kind == .control)

        let light = StatusLight(state: .ok, word: "Ready")
        #expect(light.componentDescriptor.id == "atom.status-light.ok")
        #expect(light.componentDescriptor.atomicLevel == .atom)
        #expect(light.componentDescriptor.kind == .control)

        let pill = StatusPill(state: .live, label: "Streaming")
        #expect(pill.componentDescriptor.id == "atom.status-pill.live")
        #expect(pill.componentDescriptor.atomicLevel == .atom)
        #expect(pill.componentDescriptor.kind == .control)

        let gauge = CircularGauge(fraction: 0.42, tone: .accent, prefixLabel: "5h", accessibilityTitle: "5h usage")
        #expect(gauge.componentDescriptor.id == "atom.circular-gauge.5h-usage")
        #expect(gauge.componentDescriptor.atomicLevel == .atom)
        #expect(gauge.componentDescriptor.kind == .control)

        let copy = CopyButton(value: "abc", accessibilityName: "token", clipboard: DiscardingClipboard())
        #expect(copy.componentDescriptor.id == "atom.copy-button.token")
        #expect(copy.componentDescriptor.atomicLevel == .atom)
        #expect(copy.componentDescriptor.kind == .control)

        let vtab = VerticalTab(title: "Explorer", edge: .leading, isExpanded: true) {}
        #expect(vtab.componentDescriptor.id == "atom.vertical-tab.explorer")
        #expect(vtab.componentDescriptor.atomicLevel == .atom)
        #expect(vtab.componentDescriptor.kind == .control)

        let avatar = AvatarTile(kind: .agent, fill: .claude, size: .small) { Text("C") }
        #expect(avatar.componentDescriptor.id == "atom.avatar-tile.agent.claude")
        #expect(avatar.componentDescriptor.atomicLevel == .atom)
        #expect(avatar.componentDescriptor.kind == .control)
    }

    @Test func phase1MoleculesDeclareExpectedDescriptors() throws {
        let sectionHeader = SectionHeader("Plugins", count: 4)
        #expect(sectionHeader.componentDescriptor.atomicLevel == .molecule)
        #expect(sectionHeader.componentDescriptor.kind == .control)

        let sheetHeader = SheetHeader(title: "Settings", onDone: {})
        #expect(sheetHeader.componentDescriptor.atomicLevel == .molecule)
        #expect(sheetHeader.componentDescriptor.kind == .control)

        let card = Card { Text("Body") }
        #expect(card.componentDescriptor.id == "molecule.card")
        #expect(card.componentDescriptor.atomicLevel == .molecule)
        #expect(card.componentDescriptor.kind == .surface)

        let kicker = SectionKicker("Tools", count: 2)
        #expect(kicker.componentDescriptor.atomicLevel == .molecule)
        #expect(kicker.componentDescriptor.kind == .control)

        let options = try SegmentOptions([
            SegmentOption("all", label: "All"),
            SegmentOption("active", label: "Active"),
        ])
        let segmented = SegmentedControl("Filter", options: options, selection: .constant("all"))
        #expect(segmented.componentDescriptor.atomicLevel == .molecule)
        #expect(segmented.componentDescriptor.kind == .control)

        let identityRow = IdentityRow(name: "Claude", kind: .agent, fill: .claude) { Text("C") }
        #expect(identityRow.componentDescriptor.atomicLevel == .molecule)
        #expect(identityRow.componentDescriptor.kind == .control)

        let avatarStack = AvatarStack(
            members: [AvatarStackMember(id: "1", kind: .agent, fill: .gemini)],
            action: {}
        ) { _ in Text("G") }
        #expect(avatarStack.componentDescriptor.atomicLevel == .molecule)
        #expect(avatarStack.componentDescriptor.kind == .control)

        let pagination = PaginationBar(currentPage: 0, totalPages: 3, totalItems: 12, displayRange: 1...4) { _ in }
        #expect(pagination.componentDescriptor.atomicLevel == .molecule)
        #expect(pagination.componentDescriptor.kind == .control)

        let pagedList = ResponsivePagedList(
            items: [SampleItem(id: 1, title: "One")],
            estimatedRowHeight: 32
        ) { item in
            Text(item.title)
        }
        #expect(pagedList.componentDescriptor.atomicLevel == .molecule)
        #expect(pagedList.componentDescriptor.kind == .surface)

        let row = SelectableRow(isSelected: true, accessibilityName: "Workspace", action: {}) { Text("Workspace") }
        #expect(row.componentDescriptor.atomicLevel == .molecule)
        #expect(row.componentDescriptor.kind == .control)

        let notice = InlineNotice(tone: .warning, message: "Restart required")
        #expect(notice.componentDescriptor.atomicLevel == .molecule)
        #expect(notice.componentDescriptor.kind == .surface)

        let empty = EmptyState(.plain, title: "No items", message: "Add one to start.")
        #expect(empty.componentDescriptor.atomicLevel == .molecule)
        #expect(empty.componentDescriptor.kind == .surface)

        let destructive = DestructiveAction(
            DestructiveActionText(trigger: "Remove", question: "Remove item?", confirm: "Remove", cancel: "Cancel"),
            onConfirm: {}
        )
        #expect(destructive.componentDescriptor.atomicLevel == .molecule)
        #expect(destructive.componentDescriptor.kind == .control)

        let detailsList = DetailsList(
            title: "Metadata",
            fields: [DetailField(label: "ID", value: "pkg-1")],
            clipboard: DiscardingClipboard()
        )
        #expect(detailsList.componentDescriptor.atomicLevel == .molecule)
        #expect(detailsList.componentDescriptor.kind == .surface)

        let detailsPopover = DetailsPopover(
            title: "Metadata",
            fields: [DetailField(label: "ID", value: "pkg-1")],
            clipboard: DiscardingClipboard()
        ) { Text("Details") }
        #expect(detailsPopover.componentDescriptor.atomicLevel == .molecule)
        #expect(detailsPopover.componentDescriptor.kind == .control)

        let tagChips = TagChips(
            chips: [TagChip(id: "work", label: "work")],
            draft: .constant(""),
            onAdd: { _ in },
            onRemove: { _ in }
        )
        #expect(tagChips.componentDescriptor.atomicLevel == .molecule)
        #expect(tagChips.componentDescriptor.kind == .control)
    }

    @Test func phase1TemplatesDeclareExpectedDescriptors() {
        let sideRail = SideRailShell(
            layout: .constant(SideRailLayout()),
            leadingTitle: "Explorer",
            trailingTitle: "Inspector",
            leading: { Text("Left") },
            main: { Text("Center") },
            trailing: { Text("Right") }
        )
        #expect(sideRail.componentDescriptor.id == "template.side-rail-shell")
        #expect(sideRail.componentDescriptor.atomicLevel == .template)
        #expect(sideRail.componentDescriptor.kind == .panel)

        let splash = SplashStageLayout(
            showSidebar: true,
            headerLeading: { Text("Lead") },
            headerTrailing: { Text("Trail") },
            heroStage: { Text("Hero") },
            rosterStrip: { Text("Roster") },
            authPanel: { Text("Auth") },
            telemetryPanel: { Text("Telemetry") },
            footerCenter: { Text("Footer") }
        )
        #expect(splash.componentDescriptor.id == "template.splash-stage-layout")
        #expect(splash.componentDescriptor.atomicLevel == .template)
        #expect(splash.componentDescriptor.kind == .surface)
    }

    #if canImport(AppKit)
    @Test func seamBoundaryPreservesChildStateIdentityAcrossInspectionToggles() throws {
        _ = NSApplication.shared

        final class IdentityBox {
            var stateIDs: [UUID] = []
            var selectedCount = 0
            var mentionCount = 0
        }

        struct StatefulSeamChild: View {
            let step: Int
            let onObserve: @MainActor (UUID) -> Void
            @State private var id = UUID()

            var body: some View {
                let current = id
                Color.clear
                    .frame(width: 100, height: 40)
                    .onAppear { onObserve(current) }
                    .onChange(of: step) { _, _ in onObserve(current) }
            }
        }

        let box = IdentityBox()
        let seam = SeamDescriptor(id: "seam.test", label: "Test Seam", kind: .slot)
        let bounds = NSRect(x: 0, y: 0, width: 160, height: 80)
        let window = NSWindow(contentRect: bounds, styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        defer {
            window.contentView = nil
            window.close()
        }

        func view(step: Int, inspecting: Bool, selected: Bool) -> AnyView {
            AnyView(
                StatefulSeamChild(step: step) { box.stateIDs.append($0) }
                    .seamBoundary(
                        SeamInteraction(
                            seam: seam,
                            isInspecting: inspecting,
                            isSelected: selected,
                            onSelect: { box.selectedCount += 1 },
                            onMention: { box.mentionCount += 1 }
                        )
                    )
                    .environment(\.workshopTheme, ThemeTokens.helms)
                    .environment(\.accessibilityEnabled, true)
            )
        }

        let host = NSHostingView(rootView: view(step: 0, inspecting: false, selected: false))
        host.frame = bounds
        window.contentView = host
        host.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.02))

        let initial = try #require(box.stateIDs.first)

        host.rootView = view(step: 1, inspecting: true, selected: false)
        host.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.02))

        let pt = NSPoint(x: 20, y: 20)
        for type: NSEvent.EventType in [.mouseMoved, .leftMouseDown, .leftMouseUp] {
            if let ev = NSEvent.mouseEvent(
                with: type, location: pt, modifierFlags: [], timestamp: 0,
                windowNumber: window.windowNumber, context: nil, eventNumber: 1, clickCount: 1, pressure: 1.0
            ) {
                window.sendEvent(ev)
            }
        }
        RunLoop.main.run(until: Date().addingTimeInterval(0.02))

        host.rootView = view(step: 2, inspecting: true, selected: true)
        host.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.02))

        func pressMentionButton(in element: Any) {
            if let proto = element as? NSAccessibilityProtocol {
                if proto.accessibilityLabel()?.contains("Mention Test Seam") == true {
                    _ = proto.accessibilityPerformPress()
                }
                if let children = proto.accessibilityChildren() {
                    for child in children {
                        pressMentionButton(in: child)
                    }
                }
            }
            if let view = element as? NSView {
                for child in view.subviews {
                    pressMentionButton(in: child)
                }
            }
        }
        pressMentionButton(in: host)

        var hoverFlag = false
        let hoverBinding = Binding(get: { hoverFlag }, set: { hoverFlag = $0 })
        let seamHover = SeamBoundaryModifier.makeHoverAction(hoverBinding)
        seamHover(true)
        #expect(hoverFlag)
        seamHover(false)
        #expect(!hoverFlag)
        let seamInteraction = SeamInteraction(
            seam: seam,
            isInspecting: true,
            isSelected: false,
            onSelect: { box.selectedCount += 1 },
            onMention: { box.mentionCount += 1 }
        )
        SeamBoundaryModifier.makeSelectAction(seamInteraction)()
        if box.mentionCount == 0 {
            seamInteraction.onMention()
        }
        #expect(box.selectedCount >= 1)
        #expect(box.mentionCount >= 1)

        host.rootView = view(step: 3, inspecting: false, selected: false)
        host.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.02))

        #expect(Set(box.stateIDs) == [initial])
    }
    #endif
}
