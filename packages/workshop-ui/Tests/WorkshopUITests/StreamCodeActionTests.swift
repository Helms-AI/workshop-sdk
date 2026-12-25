import AppKit
import SwiftUI
import Testing
import UIBase
import WorkshopTheme
@testable import WorkshopUI

@MainActor
@Suite("Code block action")
struct StreamCodeActionTests {
    private final class Recorder {
        var codes: [String] = []
    }

    private static func action(
        unavailableReason: String? = nil, recorder: Recorder = Recorder()
    ) -> StreamCodeAction {
        StreamCodeAction(
            id: "run", systemName: "play.fill", label: "Run", unavailableReason: unavailableReason,
            appliesTo: { language, _ in language == "sh" }, perform: { recorder.codes.append($0) })
    }

    private static func block(_ language: String, _ action: StreamCodeAction?) -> some View {
        StreamCodeBlock(language: language, code: "ls", clipboard: DiscardingClipboard()).streamCodeAction(action)
    }

    @Test func performsWithTheExactCodeOnlyWhileAvailable() {
        let recorder = Recorder()
        Self.action(recorder: recorder).run("  ls\n\nls -l")
        Self.action(unavailableReason: "Turned off", recorder: recorder).run("rm")
        #expect(recorder.codes == ["  ls\n\nls -l"])
    }

    /// Presses the button in the block's header, as a person or an assistive tool does.
    @Test func aPressRunsTheBlockAndNothingRunsBefore() throws {
        let recorder = Recorder()
        try Self.withButton("Run", in: Self.block("sh", Self.action(recorder: recorder))) { button in
            #expect(button.isAccessibilityEnabled?() == true)
            #expect(recorder.codes.isEmpty)
            #expect(button.accessibilityPerformPress?() == true)
        }
        #expect(recorder.codes == ["ls"])
        try Self.withButton("Run. Off", in: Self.block("sh", Self.action(unavailableReason: "Off", recorder: recorder))) { button in
            #expect(button.isAccessibilityEnabled?() == false)
            _ = button.accessibilityPerformPress?()
        }
        #expect(recorder.codes == ["ls"])
    }

    private static func withButton(_ label: String, in view: some View, _ body: (AnyObject) throws -> Void) throws {
        _ = NSApplication.shared
        let host = NSHostingView(rootView: view.frame(width: 440).environment(\.adeTheme, .helms).environment(\.accessibilityEnabled, true))
        host.frame = NSRect(origin: .zero, size: host.fittingSize)
        let window = NSWindow(contentRect: host.frame, styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        defer { window.close() }
        host.layoutSubtreeIfNeeded()
        host.displayIfNeeded()
        // SwiftUI exposes AppKit accessibility selectors without formal NSAccessibilityProtocol conformance.
        func find(_ node: AnyObject) -> AnyObject? {
            if node.accessibilityLabel?() == label { return node }
            return (node.accessibilityChildren?() ?? []).lazy.compactMap { find($0 as AnyObject) }.first
        }
        try body(#require(find(host), "Missing button \(label)"))
    }

    @Test func saysWhyItIsUnavailable() {
        #expect(Self.action().spokenLabel == "Run")
        #expect(Self.action().help == "Run")
        let blocked = Self.action(unavailableReason: "The terminal is off")
        #expect(blocked.spokenLabel == "Run. The terminal is off")
        #expect(blocked.help == "The terminal is off")
    }

    @Test func comparesByWhatItShows() {
        #expect(Self.action() == Self.action())
        #expect(Self.action() != Self.action(unavailableReason: "Off"))
    }

    @Test(arguments: ThemeTokens.all.map(\.id))
    func drawsOnlyOnBlocksItAppliesTo(themeID: String) throws {
        let theme = try #require(ThemeTokens.named(themeID))
        func image(_ language: String, _ action: StreamCodeAction?) throws -> Data? {
            try RenderSupport.bitmap(Self.block(language, action), theme: theme).tiffRepresentation
        }
        // The first render of a view can differ from later ones, so leave it out of the comparison.
        _ = try image("sh", nil)
        _ = try image("sh", Self.action())
        let ready = try image("sh", Self.action())
        #expect(try ready != image("sh", nil))
        #expect(try ready != image("sh", Self.action(unavailableReason: "Off")))
        #expect(try image("swift", Self.action()) == image("swift", nil))
    }

    @Test func keepsTheBlockSize() throws {
        let plain = try RenderSupport.bitmap(Self.block("sh", nil), theme: .helms)
        let with = try RenderSupport.bitmap(Self.block("sh", Self.action()), theme: .helms)
        #expect(plain.pixelsHigh == with.pixelsHigh)
        #expect(plain.pixelsWide == with.pixelsWide)
    }

    @Test func describesTheButton() {
        let button = StreamCodeActionButton(action: Self.action(unavailableReason: "Off"), code: "ls")
        #expect(button.componentDescriptor.id == "stream-code-action.run")
        #expect(button.componentDescriptor.properties.first { $0.name == "available" }?.value == "false")
    }
}
