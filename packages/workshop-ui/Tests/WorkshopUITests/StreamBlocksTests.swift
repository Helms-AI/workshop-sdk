import AppKit
import SwiftUI
import Testing
import UIBase
import WorkshopTheme
@testable import WorkshopUI

struct StreamBlocksTests {
    private static let reply = """
    matches(_:) joined each path, so "ops/db" matched "ops/dbx":

    ```swift
    func matches(_ path: TagPath) -> Bool {
      zip(levels, path.levels).allSatisfy(==)
    }
    ```
    This keeps three rules:
    - A parent includes its descendants.
    - Siblings never match by prefix.
    1. Direct memberships stay independent.

    | Tests | Failures |
    | 42 | 0 |
    ## Result
    make check passes.
    """

    @Test func splitsAFinishedReplyIntoKinds() {
        let blocks = StreamBlocks.parse(Self.reply, isFinal: true)
        #expect(blocks.map(\.kind) == [
            .prose, .code(language: "swift"), .prose, .list, .table, .heading(level: 2), .prose,
        ])
        #expect(blocks.allSatisfy { $0.isComplete })
        #expect(blocks.map(\.id) == Array(0..<7))
        #expect(blocks[1].text.hasPrefix("func matches"))
        #expect(blocks[3].items == [
            StreamListItemFixture.bullet("A parent includes its descendants."),
            StreamListItemFixture.bullet("Siblings never match by prefix."),
            StreamListItemFixture.ordered("1.", "Direct memberships stay independent."),
        ].map(\.item))
        #expect(blocks[5].text == "Result")
        #expect(blocks[0].items.isEmpty)
    }

    @Test func everyPrefixKeepsEarlierBlocksAndOnlyGrowsProse() {
        var previous: [StreamBlock] = []
        for end in Self.reply.indices {
            let blocks = StreamBlocks.parse(String(Self.reply[..<end]), isFinal: false)
            #expect(blocks.count >= previous.count)
            for (old, new) in zip(previous, blocks) {
                #expect(old.id == new.id)
                #expect(old.kind == new.kind)
                if old.kind == .prose { #expect(new.text.hasPrefix(old.text)) }
                if old.isComplete { #expect(new == old) }
            }
            previous = blocks
        }
    }

    @Test func holdsAPartialLineThatMightOpenABlock() {
        #expect(StreamBlocks.parse("Text\n``", isFinal: false).map(\.text) == ["Text"])
        #expect(StreamBlocks.parse("Text\n- ite", isFinal: false).map(\.text) == ["Text"])
        #expect(StreamBlocks.parse("Text\n42 tes", isFinal: false).map(\.text) == ["Text"])
        #expect(StreamBlocks.parse("Text\nmore wor", isFinal: false).map(\.text) == ["Text\nmore wor"])
        #expect(StreamBlocks.parse("42 tests", isFinal: true).map(\.text) == ["42 tests"])
    }

    @Test func openBlocksStayIncompleteUntilTheyClose() {
        let code = StreamBlocks.parse("```\nlet a = 1\nlet b", isFinal: false)
        #expect(code == [StreamBlock(id: 0, kind: .code(language: ""), text: "let a = 1", isComplete: false)])
        let list = StreamBlocks.parse("- one\n- two\n", isFinal: false)
        #expect(list.last?.kind == .list)
        #expect(list.last?.isComplete == false)
        let closed = StreamBlocks.parse("- one\n\nAfter", isFinal: false)
        #expect(closed.map(\.isComplete) == [true, false])
        let table = StreamBlocks.parse("| a |\nnext", isFinal: false)
        #expect(table.map(\.kind) == [.table, .prose])
        #expect(StreamBlocks.parse("| a |", isFinal: true).first?.isComplete == true)
        #expect(StreamBlocks.parse("~~~ js\nx", isFinal: true).first?.kind == .code(language: "js"))
        #expect(StreamBlocks.parse("```\nx\n- y", isFinal: false).first?.text == "x")
    }

    @Test func listItemsFollowPartialProseAndBlankLinesAreSkipped() {
        let blocks = StreamBlocks.parse("\n\n- a\nprose", isFinal: false)
        #expect(blocks.map(\.kind) == [.list, .prose])
        #expect(StreamBlocks.parse("- a\n\n\n", isFinal: true).count == 1)
        #expect(StreamBlocks.parse("| a |\n\n", isFinal: true).count == 1)
        #expect(StreamBlocks.parse("", isFinal: true).isEmpty)
        #expect(StreamBlocks.parse("para\n\n", isFinal: true).map(\.text) == ["para"])
    }

    @Test func markersNeedTheirSpace() {
        #expect(StreamBlocks.listMarker(in: "-x") == nil)
        #expect(StreamBlocks.listMarker(in: "-") == nil)
        #expect(StreamBlocks.listMarker(in: "12)") == nil)
        #expect(StreamBlocks.listMarker(in: "12)x") == nil)
        #expect(StreamBlocks.listMarker(in: "  ") == nil)
        #expect(StreamBlocks.listMarker(in: "1234567890. x") == nil)
        #expect(StreamBlocks.listMarker(in: "3) x")?.marker == "3)")
        #expect(StreamBlocks.headingLevel("#Title") == nil)
        #expect(StreamBlocks.headingLevel("####### x") == nil)
        #expect(StreamBlocks.mayOpenBlock("   ") == false)
    }

    @Test func blockPhasesFollowTheReply() {
        let open = StreamBlock(id: 0, kind: .prose, text: "a", isComplete: false)
        let done = StreamBlock(id: 0, kind: .prose, text: "a", isComplete: true)
        #expect(StreamingReplyPhases.phase(of: open, replyPhase: .streaming) == .streaming)
        #expect(StreamingReplyPhases.phase(of: done, replyPhase: .streaming) == .finished)
        #expect(StreamingReplyPhases.phase(of: done, replyPhase: .stopped) == .stopped)
        let code = StreamBlock(id: 1, kind: .code(language: ""), text: "x", isComplete: false)
        #expect(StreamingReplyPhases.isShown(code, replyPhase: .streaming))
        #expect(!StreamingReplyPhases.isShown(code, replyPhase: .stopped))
        #expect(!StreamingReplyPhases.isShown(StreamBlock(id: 2, kind: .list, text: "- a", isComplete: false),
                                              replyPhase: .streaming))
        #expect(StreamingReplyPhases.isShown(StreamBlock(id: 3, kind: .heading(level: 1), text: "a", isComplete: true),
                                             replyPhase: .stopped))
    }

    @Test func followStateFollowsOnlyAtTheBottom() {
        var state = ScrollFollowState(threshold: 24)
        #expect(state.update(contentHeight: 400, distanceFromBottom: 0) == .follow)
        #expect(state.update(contentHeight: 400, distanceFromBottom: 10) == .none)
        #expect(state.isPinned)
        #expect(state.update(contentHeight: 400, distanceFromBottom: 200) == .none)
        #expect(!state.isPinned)
        #expect(state.update(contentHeight: 480, distanceFromBottom: 280) == .none)
        #expect(state.hasUnseen)
        state.jump()
        #expect(state.isPinned && !state.hasUnseen)
        #expect(state.update(contentHeight: 520, distanceFromBottom: 40) == .follow)
        _ = state.update(contentHeight: 520, distanceFromBottom: 300)
        _ = state.update(contentHeight: 600, distanceFromBottom: 380)
        #expect(state.hasUnseen)
        _ = state.update(contentHeight: 600, distanceFromBottom: 0)
        #expect(!state.hasUnseen)
        #expect(ScrollFollowState(threshold: -5).threshold == 0)
    }

    @Test func upwardTrackpadScrollUnpinsImmediatelyEvenDuringStreamingGrowth() {
        var state = ScrollFollowState(threshold: 24)
        #expect(state.update(contentHeight: 800, viewportHeight: 400, scrollOffset: 400) == .follow)
        #expect(state.isPinned)
        // A 4pt upward trackpad scroll during a +20pt streaming line wrap must unpin instead of yanking back.
        #expect(state.update(contentHeight: 820, viewportHeight: 400, scrollOffset: 396) == .none)
        #expect(!state.isPinned)
        #expect(state.hasUnseen)
        #expect(state.floatingControl == .newReply)
    }

    @Test func gentleUpwardScrollWithinThresholdUnpinsAndRePinsOnDownwardReturn() {
        var state = ScrollFollowState(threshold: 24)
        _ = state.update(contentHeight: 800, viewportHeight: 400, scrollOffset: 400)
        // A 6pt upward scroll delta (well inside the 24pt threshold) unpins immediately.
        #expect(state.update(contentHeight: 800, viewportHeight: 400, scrollOffset: 394) == .none)
        #expect(!state.isPinned)
        #expect(!state.hasUnseen)
        // Subsequent content growth does not yank the reader back down.
        #expect(state.update(contentHeight: 824, viewportHeight: 400, scrollOffset: 394) == .none)
        #expect(state.hasUnseen)
        // Scrolling back down within the threshold re-pins and clears unseen state.
        #expect(state.update(contentHeight: 824, viewportHeight: 400, scrollOffset: 412) == .none)
        #expect(state.isPinned)
        #expect(!state.hasUnseen)
    }

    @Test func viewportShrinkWhilePinnedFollowsBottomAndContentShrinkStaysPinned() {
        var state = ScrollFollowState(threshold: 24)
        _ = state.update(contentHeight: 800, viewportHeight: 400, scrollOffset: 400)
        // Multi-line composer growth shrinks the viewport from 400pt to 340pt while pinned.
        #expect(state.update(contentHeight: 800, viewportHeight: 340, scrollOffset: 400) == .follow)
        #expect(state.isPinned)
        _ = state.update(contentHeight: 800, viewportHeight: 340, scrollOffset: 460)
        // Code skeleton replaced by a shorter 1-line code block clamps scrollOffset without unpinning.
        #expect(state.update(contentHeight: 760, viewportHeight: 340, scrollOffset: 420) == .none)
        #expect(state.isPinned)
    }

    @Test func floatingControlOffersJumpToBottomWhenReadingHistoryFarAboveEnd() {
        var state = ScrollFollowState(threshold: 24)
        _ = state.update(contentHeight: 1200, viewportHeight: 400, scrollOffset: 800)
        #expect(state.floatingControl == .none)
        // Minor upward nudge unpins without showing floating chrome.
        _ = state.update(contentHeight: 1200, viewportHeight: 400, scrollOffset: 760)
        #expect(!state.isPinned)
        #expect(state.floatingControl == .none)
        // Scrolling far up in finished history shows Jump to bottom.
        _ = state.update(contentHeight: 1200, viewportHeight: 400, scrollOffset: 500)
        #expect(state.floatingControl == .jumpToBottom)
        state.jump()
        #expect(state.isPinned && state.floatingControl == .none)
    }

    @Test(arguments: ThemeTokens.all.map(\.id))
    @MainActor func repliesRenderStillLiveAndStopped(themeID: String) throws {
        let theme = try #require(ThemeTokens.named(themeID))
        let still = try Self.render(StreamingReply(text: Self.reply, phase: .finished, motion: .still), theme: theme)
        let live = try Self.render(StreamingReply(text: Self.reply, phase: .streaming, motion: .live), theme: theme)
        let stopped = try Self.render(StreamingReply(text: "Hello\n```\nx", phase: .stopped, motion: .still),
                                      theme: theme)
        let writing = try Self.render(StreamingReply(text: "Hello\n```\nx", phase: .streaming, motion: .still),
                                      theme: theme)
        #expect(still.pixelsHigh > live.pixelsHigh / 2)
        #expect(writing.pixelsHigh > stopped.pixelsHigh)
    }

    @Test @MainActor func followingScrollShowsItsContentAndNewReplyButton() throws {
        let scroll = try Self.render(
            FollowingScrollView(
                accessibilityName: "Fixture",
                scrollTarget: .constant("missing"),
                isFollowingEnabled: true,
                followTrigger: 1
            ) {
                Text("Line").frame(height: 400)
            }.frame(height: 200), theme: .helms)
        #expect(scroll.pixelsHigh == 200)
        let jumpEnd = try Self.render(
            FollowingScrollView(
                accessibilityName: "EndFixture",
                scrollTarget: .constant(FollowingScrollView<EmptyView>.endID),
                isFollowingEnabled: false
            ) {
                Text("Top").frame(height: 120)
            }.frame(height: 100), theme: .helms)
        #expect(jumpEnd.pixelsHigh == 100)
        #expect(FollowingScrollView<EmptyView>.startID == "following-scroll-start")
        #expect(FollowingScrollView<EmptyView>.endID == "following-scroll-end")
        let button = try Self.render(NewReplyButton(title: "New reply", prominent: true) {}, theme: .helmsDark)
        #expect(button.pixelsHigh > 0)
        var geometry = FollowGeometry()
        FollowGeometryKey.reduce(value: &geometry) { FollowGeometry(height: 3, top: -1, bottom: 2) }
        #expect(geometry == FollowGeometry(height: 3, top: -1, bottom: 2))
    }

    @MainActor private static func render(_ view: some View, theme: ThemeTokens) throws -> NSBitmapImageRep {
        let renderer = ImageRenderer(content: view.environment(\.adeTheme, theme).frame(width: 440))
        renderer.scale = 1
        let image = try #require(renderer.cgImage)
        return NSBitmapImageRep(cgImage: image)
    }
}

private enum StreamListItemFixture {
    case bullet(String)
    case ordered(String, String)

    var item: StreamListItem {
        switch self {
        case .bullet(let text): StreamListItem(line: Substring("- " + text))!
        case .ordered(let marker, let text): StreamListItem(line: Substring(marker + " " + text))!
        }
    }
}
