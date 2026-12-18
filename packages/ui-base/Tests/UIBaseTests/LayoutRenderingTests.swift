import SwiftUI
import Testing
import UIBase

@MainActor
struct LayoutRenderingTests {
    @Test func flowPlacesWholeChildrenAndRotatedLabelsOnSeparateRows() throws {
        let layout = FlowLayout(spacing: 4) {
            Color.red.frame(width: 30, height: 10)
            QuarterTurnLayout {
                Color.blue.frame(width: 20, height: 15).rotationEffect(.degrees(90))
            }
        }
        let renderer = ImageRenderer(content: layout.frame(width: 32))
        renderer.scale = 1
        let image = try #require(renderer.cgImage)
        #expect(image.height == 34)
        #expect(image.width == 32)
    }

    @Test(arguments: [InspectionMode.off, .developer, .debug])
    func inspectorUsesTheSlotContextAndRespectsVisibility(_ mode: InspectionMode) throws {
        var recorded: [InspectionOverlayContext] = []
        let descriptor = ComponentDescriptor(id: "title", name: "Title", atomicLevel: .atom, kind: .control)
        let hook = InspectionHook(
            mode: mode,
            selectedID: "title",
            hoveredID: "other",
            renderOverlay: { context in
                recorded.append(context)
                return AnyView(Color.clear)
            },
            elementPickerActive: mode == .developer,
            onReportSnapshot: { snapshot in
                #expect(snapshot.descriptor.id == descriptor.id)
            }
        )
        let view = Color.blue
            .frame(width: 50, height: 24)
            .inspectable(descriptor)
            .slotChild("header")
            .environment(\.inspectionHook, hook)
        let renderer = ImageRenderer(content: view)
        renderer.scale = 1
        let image = try #require(renderer.cgImage)
        #expect(image.width == 50)
        #expect(image.height == 24)
        if mode == .off {
            #expect(recorded.isEmpty)
        } else {
            let context = try #require(recorded.last)
            #expect(context.descriptor == descriptor)
            #expect(context.mode == mode)
            #expect(context.parentID == "header")
            #expect(context.depth == 1)
            #expect(context.isSelected)
            #expect(!context.isHovered)
        }
    }
}

extension LayoutRenderingTests {
    @Test func minimalPolicyRestoresDefaultsBeforePanesRegister() throws {
        let data = Data(#"{"panelID":"library","title":"Library"}"#.utf8)
        let policy = try JSONDecoder().decode(DockablePanelPolicy.self, from: data)
        #expect(policy == DockablePanelPolicy(panelID: "library", title: "Library"))
        let workspace = DockWorkspace<String>()
        #expect(workspace.group(at: policy.defaultLocation).items.isEmpty)
        #expect(workspace.size(policy.defaultLocation, default: policy.defaultSize) == nil)
    }

    @Test func transientRailDismissalKeepsKeyboardSizing() {
        var layout = SideRailLayout()
        layout.leading.isPinned = false
        let before = layout.leading.width
        layout.leading.step(by: SideRailState.keyboardStep)
        layout.dismissTransient()
        #expect(!layout.leading.isExpanded)
        #expect(layout.trailing.isExpanded)
        #expect(layout.leading.width == before + SideRailState.keyboardStep)
        #expect(SideRailEdge.allCases.map(\.accessibilityName) == ["Left panel", "Right panel"])
    }

    @Test func flowWithUnspecifiedWidthUsesItsNaturalSize() throws {
        let size = CGSize(width: 28, height: 16)
        let layout = FlowLayout(spacing: 6) {
            Color.red.frame(width: size.width, height: size.height)
            Color.blue.frame(width: size.width, height: size.height)
        }
        let arrangement = FlowLayout.arrange(sizes: [size, size], width: .infinity, spacing: 6)
        let renderer = ImageRenderer(content: layout)
        renderer.scale = 1
        let image = try #require(renderer.cgImage)
        #expect(arrangement.size == CGSize(width: image.width, height: image.height))
        #expect(arrangement.origins == [.zero, CGPoint(x: 34, y: 0)])
    }

    @Test func compactLabelsMaintainDistinctTechnicalIdentifiers() throws {
        let values = ["org.example.tools@1", "org.example.tools@2"]
        let segments = try SegmentOptions(values.map { SegmentOption($0, label: "Tools") })
        #expect(segments.options.map(\.id) == values)
        #expect(SourceLocation(filePath: "/", line: 1).displayString == "/:1")
    }
}
