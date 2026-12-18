import SwiftUI
import Testing
import UIBase
import WorkshopTheme
import WorkshopUI

@MainActor
struct AuthoringLayoutTests {
    @Test func barPropagatesSlotIdentityToInjectedChildren() throws {
        let child = ComponentDescriptor(id: "title", name: "Title", atomicLevel: .atom, kind: .control)
        var contexts: [InspectionOverlayContext] = []
        let hook = InspectionHook(mode: .developer, renderOverlay: { context in
            contexts.append(context)
            return AnyView(EmptyView())
        })
        let bar = SlotBar(
            slotID: "panel.header",
            leading: { Text("Panel").inspectable(child) },
            centerSlot: { OpenSlot(slotID: "panel.filter", label: "Filter") },
            trailing: { Text("Preview") },
            trailingSlot: { OpenSlot(slotID: "panel.action", label: "Action") }
        )
        let renderer = ImageRenderer(content: bar.environment(\.inspectionHook, hook).frame(width: 420))
        renderer.scale = 1
        let image = try #require(renderer.cgImage)
        #expect(image.width == 420)
        let title = try #require(contexts.first { $0.descriptor.id == "title" })
        #expect(title.parentID == "panel.header")
        #expect(title.depth == 1)
    }

    @Test func contributionsStackVerticallyOrHorizontally() throws {
        let items = [
            SlotContributionItem(id: "one", title: "Search", summary: "Find entries", sourceProvider: "Catalog"),
            SlotContributionItem(id: "two", title: "Review", summary: "", sourceProvider: "Catalog")
        ]
        func measure(_ axis: OpenSlotAxis) throws -> CGSize {
            let slot = OpenSlot(slotID: "tools", label: "Tools", axis: axis)
                .environment(\.slotContributions, ["tools": items])
            let renderer = ImageRenderer(content: slot)
            renderer.scale = 1
            let image = try #require(renderer.cgImage)
            return CGSize(width: image.width, height: image.height)
        }
        let column = try measure(.vertical)
        let row = try measure(.horizontal)
        #expect(column.height > row.height)
        #expect(column.width < row.width)
    }

    @Test(arguments: [false, true])
    func draftRendersWithoutAProvider(_ ready: Bool) throws {
        let draft = SlotDraftItem(slotID: "tools", title: "Export", summary: "Export this list", isReady: ready)
        let hook = InspectionHook(mode: .developer, activeSlotDraft: draft)
        let slot = OpenSlot(slotID: "tools", label: "Tools").environment(\.inspectionHook, hook)
        let renderer = ImageRenderer(content: slot)
        renderer.scale = 1
        let image = try #require(renderer.cgImage)
        #expect(image.height >= Int(ThemeTokens.helms.size.controlXs))
    }

    @Test(arguments: [false, true])
    func splashSupportsStandaloneRenderingWithOptionalSidebar(_ sidebar: Bool) throws {
        let stage = SplashStageLayout(
            showSidebar: sidebar,
            headerLeading: { Text("Preview") },
            headerTrailing: { Text("Offline") },
            heroStage: { Text("Welcome") },
            rosterStrip: { Text("Teams") },
            authPanel: { Text("Account") },
            telemetryPanel: { Text("Status") },
            footerCenter: { Text("Help") }
        )
        let renderer = ImageRenderer(content: stage.frame(width: 640, height: 480))
        renderer.scale = 1
        let image = try #require(renderer.cgImage)
        #expect(image.width == 640)
        #expect(image.height == 480)
        #expect(stage.componentDescriptor.properties.contains(
            ComponentProperty(name: "showSidebar", value: String(sidebar), group: "layout")))
    }
}

extension AuthoringLayoutTests {
    @Test func customGaugeUsesTheRequestedDiameterAndBoundsTheValue() throws {
        let gauge = CircularGauge(fraction: 1.1, tint: .blue, diameter: 24)
        let renderer = ImageRenderer(content: gauge)
        renderer.scale = 1
        let image = try #require(renderer.cgImage)
        #expect(gauge.fraction == 1)
        #expect(image.width == 24 && image.height == 24)
    }

    @Test func emptyWorkspacePreservesTheCenter() throws {
        let host = DockableWorkspaceHost(main: { Text("Document") }, leading: { EmptyView() },
                                         trailing: { EmptyView() }, bottom: { EmptyView() })
        let renderer = ImageRenderer(content: host.frame(width: 560, height: 240))
        renderer.scale = 1
        let image = try #require(renderer.cgImage)
        #expect(image.width == 560 && image.height == 240)
        #expect(host.leadingWidth == nil && host.trailingWidth == nil && host.bottomHeight == nil)
    }
}
