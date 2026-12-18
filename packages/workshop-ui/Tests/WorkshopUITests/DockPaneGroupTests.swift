import AppKit
import SwiftUI
import Testing
import UIBase
import WorkshopTheme
import WorkshopUI

@MainActor
struct DockPaneGroupTests {
    @Test(arguments: ThemeTokens.all)
    func tabStripAndSelectedPane(_ theme: ThemeTokens) throws {
        let first = try render([0], selection: 0, theme: theme)
        let second = try render([1], selection: 1, theme: theme)
        let pair = try render([0, 1], selection: 0, theme: theme)
        let many = try render(Array(0..<10), selection: 9, theme: theme)
        let content = try #require(first.colorAt(x: 20, y: 80))
        let alternate = try #require(second.colorAt(x: 20, y: 80))
        #expect(content != alternate)
        #expect(first.colorAt(x: 20, y: 2) == content)
        #expect(pair.colorAt(x: 20, y: 2) != content)
        #expect(pair.colorAt(x: 20, y: 80) == content)
        #expect(many.colorAt(x: 20, y: 2) != alternate)
        #expect(many.colorAt(x: 20, y: 80) == alternate)
    }

    private func render(_ panes: [Int], selection: Int, theme: ThemeTokens) throws -> NSBitmapImageRep {
        let view = DockPaneGroup(
            "Left dock", group: DockGroup(items: panes, selection: selection),
            title: { "Pane \($0)" }, select: { _ in }
        ) { id in
            Rectangle().fill(id == 0 ? theme.color(\.accent) : theme.color(\.rose))
                .frame(minWidth: 600)
        }
        #expect(view.componentDescriptor.atomicLevel == .template)
        let renderer = ImageRenderer(content: view.environment(\.workshopTheme, theme))
        renderer.proposedSize = ProposedViewSize(width: 220, height: 150)
        renderer.scale = 1
        let image = try #require(renderer.cgImage)
        #expect(image.width == 220)
        #expect(image.height == 150)
        return NSBitmapImageRep(cgImage: image)
    }
}
