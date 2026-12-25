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
