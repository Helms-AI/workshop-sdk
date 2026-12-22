import AppKit
import SwiftUI
import Testing
import UIBase
import WorkshopTheme
@testable import WorkshopUI

@MainActor @Observable private final class TranscriptFixture {
    struct Row: Identifiable {
        let id: Int
        var height: CGFloat
    }

    var rows: [Row] = (0..<12).map { Row(id: $0, height: 60) }
    var following = true
    var trigger = 0
    var target: String?
    var composerHeight: CGFloat = 40
}

private struct TranscriptHarness: View {
    let model: TranscriptFixture

    var body: some View {
        @Bindable var model = model
        VStack(spacing: 0) {
            FollowingScrollView(
                accessibilityName: "Fixture transcript",
                scrollTarget: $model.target,
                isFollowingEnabled: model.following,
                followTrigger: model.trigger
            ) {
                ForEach(model.rows) { row in
                    Color.blue.frame(height: row.height).id("row-\(row.id)")
                }
            }
            Color.red.frame(height: model.composerHeight)
        }
        .environment(\.adeTheme, ThemeTokens.helms)
    }
}

/// A transcript mounted in a window, driven the way AppKit drives it.
@MainActor private struct MountedTranscript {
    let model = TranscriptFixture()
    let host: NSHostingView<TranscriptHarness>
    let window: NSWindow

    init() {
        _ = NSApplication.shared
        host = NSHostingView(rootView: TranscriptHarness(model: model))
        window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 360, height: 400),
                          styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
    }

    func close() {
        window.contentView = nil
        window.close()
    }

    var scroll: NSScrollView? { Self.find(NSScrollView.self, in: host) }

    static func find<V: NSView>(_ type: V.Type, in view: NSView) -> V? {
        if let match = view as? V { return match }
        for child in view.subviews {
            if let match = find(type, in: child) { return match }
        }
        return nil
    }

    /// Lays the window out until `condition` holds.
    func wait(_ what: String, until condition: () -> Bool) async throws {
        let held = try await poll {
            host.layoutSubtreeIfNeeded()
            return condition()
        }
        if !held { Issue.record("Timed out waiting for \(what)") }
    }
}

/// Polls until `condition` holds. It gives up only after a long time and many polls, so a loaded machine
/// or a stalled main thread makes this take longer and cannot fail it.
@MainActor private func poll(until condition: () -> Bool) async throws -> Bool {
    let deadline = ContinuousClock.now + .seconds(45)
    var polls = 0
    while !condition() {
        if polls >= 400, ContinuousClock.now > deadline { return false }
        polls += 1
        try await Task.sleep(for: .milliseconds(10))
    }
    return true
}

@MainActor private func height(_ scroll: NSScrollView) -> CGFloat {
    scroll.documentView?.frame.height ?? 0
}

/// How far the newest text sits below the visible area.
@MainActor private func gap(_ scroll: NSScrollView) -> CGFloat {
    height(scroll) - scroll.contentView.bounds.maxY
}

/// Moves the view the way a trackpad gesture does: AppKit brackets it with live-scroll notices.
@MainActor private func readerScroll(_ delta: CGFloat, _ scroll: NSScrollView) {
    let center = NotificationCenter.default
    center.post(name: NSScrollView.willStartLiveScrollNotification, object: scroll)
    systemMove(delta, scroll)
    center.post(name: NSScrollView.didEndLiveScrollNotification, object: scroll)
}

/// Moves the view the way the system does when it restores or re-estimates a position.
@MainActor private func systemMove(_ delta: CGFloat, _ scroll: NSScrollView) {
    var origin = scroll.contentView.bounds.origin
    origin.y += delta
    scroll.contentView.scroll(to: origin)
    scroll.reflectScrolledClipView(scroll.contentView)
}

@MainActor
struct FollowingScrollTests {
    @Test func aPinnedTranscriptFollowsLayoutChangesAndMovesNobodyMade() async throws {
        let mounted = MountedTranscript()
        defer { mounted.close() }
        let model = mounted.model
        try await mounted.wait("the scroll view") { mounted.scroll.map { height($0) > 700 } ?? false }
        let scroll = try #require(mounted.scroll)
        try #require(scroll.documentView?.isFlipped == true)
        // Opens at the newest text.
        try await mounted.wait("the first bottom") { abs(gap(scroll)) < 1 }
        #expect(abs(gap(scroll)) < 1)

        // A new turn, then a reply that grows as it streams.
        var expected = height(scroll) + 36
        model.rows.append(.init(id: 100, height: 36))
        try await mounted.wait("a new turn") { height(scroll) >= expected - 1 && abs(gap(scroll)) < 1 }
        #expect(abs(gap(scroll)) < 1)
        for step in 1...5 {
            expected += 40
            model.rows[model.rows.count - 1].height = 36 + CGFloat(step) * 40
            try await mounted.wait("streamed text \(step)") { height(scroll) >= expected - 1 && abs(gap(scroll)) < 1 }
        }
        #expect(abs(gap(scroll)) < 1)

        // A tool row appears above the text and the composer grows.
        expected += 44
        let viewport = scroll.contentView.bounds.height
        model.rows.insert(.init(id: 101, height: 44), at: 5)
        model.composerHeight = 120
        try await mounted.wait("a row above and a taller composer") {
            height(scroll) >= expected - 1 && scroll.contentView.bounds.height <= viewport - 79 && abs(gap(scroll)) < 1
        }
        #expect(abs(gap(scroll)) < 1)

        // A move nobody made does not strand a pinned reader, and later text is still followed.
        systemMove(-150, scroll)
        #expect(abs(gap(scroll)) < 1)
        expected += 40
        model.rows.append(.init(id: 150, height: 40))
        try await mounted.wait("text after a system move") { height(scroll) >= expected - 1 && abs(gap(scroll)) < 1 }
        #expect(abs(gap(scroll)) < 1)
    }

    @Test func aReaderWhoScrollsUpIsLeftAloneUntilTheyReturn() async throws {
        let mounted = MountedTranscript()
        defer { mounted.close() }
        let model = mounted.model
        try await mounted.wait("the scroll view") { mounted.scroll.map { height($0) > 700 && abs(gap($0)) < 1 } ?? false }
        let scroll = try #require(mounted.scroll)

        // The reader scrolls up. New text no longer moves them.
        readerScroll(-200, scroll)
        #expect(abs(gap(scroll) - 200) < 1)
        let reading = scroll.contentView.bounds.minY
        var expected = height(scroll) + 80
        model.rows.append(.init(id: 102, height: 80))
        try await mounted.wait("text below a reader") { height(scroll) >= expected - 1 }
        #expect(abs(scroll.contentView.bounds.minY - reading) < 1)
        #expect(gap(scroll) > 250)

        // Returning to the bottom follows again.
        readerScroll(gap(scroll), scroll)
        expected += 80
        model.rows.append(.init(id: 103, height: 80))
        try await mounted.wait("text after the return") { height(scroll) >= expected - 1 && abs(gap(scroll)) < 1 }
        #expect(abs(gap(scroll)) < 1)

        // Sending a message returns a reader who scrolled up, and the glide lands on the real bottom.
        readerScroll(-300, scroll)
        #expect(gap(scroll) > 250)
        model.trigger += 1
        try await mounted.wait("the glide to the newest text") { abs(gap(scroll)) < 1 }
        expected += 80
        model.rows.append(.init(id: 104, height: 80))
        try await mounted.wait("text after sending") { height(scroll) >= expected - 1 && abs(gap(scroll)) < 1 }
        #expect(abs(gap(scroll)) < 1)

        // A chosen turn is shown and stays shown while text arrives.
        model.target = "row-2"
        try await mounted.wait("the chosen turn") { model.target == nil && gap(scroll) > 100 }
        #expect(model.target == nil)
        let chosen = scroll.contentView.bounds.minY
        expected += 80
        model.rows.append(.init(id: 105, height: 80))
        try await mounted.wait("text below a chosen turn") { height(scroll) >= expected - 1 }
        #expect(abs(scroll.contentView.bounds.minY - chosen) < 1)
        model.target = FollowingScrollView<EmptyView>.endID
        try await mounted.wait("the end target") { model.target == nil && abs(gap(scroll)) < 1 }
        #expect(abs(gap(scroll)) < 1)

        // Another view in the slot reads from the top. The transcript returns at the newest text.
        model.following = false
        try await mounted.wait("the top") { scroll.contentView.bounds.minY < 1 }
        expected += 80
        model.rows.append(.init(id: 106, height: 80))
        try await mounted.wait("text while not following") { height(scroll) >= expected - 1 }
        #expect(scroll.contentView.bounds.minY < 1)
        model.following = true
        try await mounted.wait("the newest text again") { abs(gap(scroll)) < 1 }
        #expect(abs(gap(scroll)) < 1)
    }

    @Test func layoutChangesNeverReleaseAPinnedReader() {
        var state = ScrollFollowState(threshold: 24)
        #expect(state.isPinned && state.floatingControl == .none)
        // Content grows, shrinks and reports a stale gap: the reader still follows.
        #expect(state.layoutChanged(grew: true, distanceFromBottom: 400) == .follow)
        #expect(state.layoutChanged(grew: false, distanceFromBottom: 90) == .follow)
        #expect(state.isPinned && !state.hasUnseen && state.distanceFromBottom == 0)
        // Moving down, or a tremor at the bottom, keeps the pin.
        state.readerScrolled(movedUp: false, distanceFromBottom: 300)
        state.readerScrolled(movedUp: true, distanceFromBottom: 3)
        #expect(state.isPinned)
        // A move nobody made is not measured against a pinned reader.
        state.positionChanged(distanceFromBottom: 300)
        #expect(state.isPinned && state.distanceFromBottom == 3 && state.floatingControl == .none)
    }

    @Test func scrollingUpReleasesAndOffersLatestThenNewReply() {
        var state = ScrollFollowState(threshold: 24)
        state.readerScrolled(movedUp: true, distanceFromBottom: 10)
        #expect(!state.isPinned)
        // Just above the bottom with nothing new: no control yet.
        #expect(state.floatingControl == .none)
        state.readerScrolled(movedUp: true, distanceFromBottom: 200)
        #expect(state.floatingControl == .jumpToBottom)
        // Text that arrives below is not followed. It is announced.
        #expect(state.layoutChanged(grew: true, distanceFromBottom: 260) == .none)
        #expect(state.hasUnseen && state.floatingControl == .newReply && state.distanceFromBottom == 260)
        #expect(state.layoutChanged(grew: false, distanceFromBottom: 250) == .none)
        #expect(state.floatingControl == .newReply)
        // Scrolling down but not to the bottom keeps the announcement.
        state.readerScrolled(movedUp: false, distanceFromBottom: 100)
        #expect(!state.isPinned && state.floatingControl == .newReply)
        state.readerScrolled(movedUp: false, distanceFromBottom: 20)
        #expect(state.isPinned && !state.hasUnseen && state.floatingControl == .none)
    }

    @Test func jumpReleaseAndFittingContentChangeThePin() {
        var state = ScrollFollowState(threshold: 0)
        state.readerScrolled(movedUp: true, distanceFromBottom: 500)
        _ = state.layoutChanged(grew: true, distanceFromBottom: 600)
        state.jump()
        #expect(state.isPinned && !state.hasUnseen && state.distanceFromBottom == 0 && state.floatingControl == .none)
        state.readerScrolled(movedUp: true, distanceFromBottom: 500)
        // With no threshold, the slack still counts as the bottom.
        state.readerScrolled(movedUp: false, distanceFromBottom: ScrollFollowState.slack)
        #expect(state.isPinned)
        state.readerScrolled(movedUp: true, distanceFromBottom: 500)
        // The content shrank until nothing is left below.
        #expect(state.layoutChanged(grew: false, distanceFromBottom: -12) == .follow)
        #expect(state.isPinned)
        // A chosen earlier turn releases the pin, and a move nobody made is then measured.
        state.release()
        state.positionChanged(distanceFromBottom: 300)
        #expect(!state.isPinned && state.floatingControl == .jumpToBottom)
        _ = state.layoutChanged(grew: true, distanceFromBottom: 340)
        let wider = state.withThreshold(48)
        #expect(wider.threshold == 48 && !wider.isPinned && wider.hasUnseen && wider.distanceFromBottom == 340)
        let metrics = FollowScrollMetrics(contentHeight: 100, viewportHeight: 300, offset: 0)
        #expect(metrics.bottomOffset == 0 && metrics.distanceFromBottom == -200)
    }

    @Test func onlyScrollInputInsideTheTranscriptCountsAsTheReader() {
        typealias Controller = FollowScrollController
        #expect(Controller.isReaderInput(scrollWheel: true, keyCode: 0, inWindow: true, inside: true))
        #expect(!Controller.isReaderInput(scrollWheel: true, keyCode: 0, inWindow: true, inside: false))
        #expect(!Controller.isReaderInput(scrollWheel: true, keyCode: 0, inWindow: false, inside: true))
        #expect(Controller.isReaderInput(scrollWheel: false, keyCode: 116, inWindow: true, inside: false))
        #expect(!Controller.isReaderInput(scrollWheel: false, keyCode: 36, inWindow: true, inside: true))
    }

    @Test func controllerCountsAMoveAsTheReadersOnlyAfterTheirInput() async throws {
        _ = NSApplication.shared
        var instant = ContinuousClock.now
        let controller = FollowScrollController(threshold: 24) { instant }
        // Without a scroll view there is nothing to move or measure.
        controller.jump(glide: nil)
        controller.release()
        controller.reconcile()
        controller.note(scrollWheel: true, keyCode: 0, windowNumber: 0, location: .zero)
        #expect(controller.control == .none)

        let scroll = NSScrollView(frame: NSRect(x: 0, y: 0, width: 200, height: 100))
        let document = NSView(frame: NSRect(x: 0, y: 0, width: 200, height: 1000))
        scroll.documentView = document
        let window = NSWindow(contentRect: scroll.frame, styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        defer { window.contentView = nil; window.close() }
        window.contentView = scroll
        let clip = scroll.contentView
        controller.setThreshold(0)
        controller.setThreshold(0)
        controller.attach(to: scroll)
        controller.attach(to: scroll)
        // AppKit's plain document view is not flipped: its bottom is at y 0.
        #expect(clip.bounds.minY < 1)

        // A move without the reader is undone while pinned. Input in another window is not the reader.
        controller.note(scrollWheel: true, keyCode: 0, windowNumber: window.windowNumber + 7, location: .zero)
        clip.scroll(to: NSPoint(x: 0, y: 400))
        #expect(clip.bounds.minY < 1 && controller.control == .none)
        // Neither is a wheel tick outside the transcript, nor a key that does not scroll.
        controller.note(scrollWheel: true, keyCode: 0, windowNumber: window.windowNumber, location: NSPoint(x: 900, y: 900))
        controller.note(scrollWheel: false, keyCode: 36, windowNumber: window.windowNumber, location: .zero)
        clip.scroll(to: NSPoint(x: 0, y: 400))
        #expect(clip.bounds.minY < 1 && controller.state.isPinned)
        // Input that is older than the window no longer counts.
        controller.note(scrollWheel: true, keyCode: 0, windowNumber: window.windowNumber, location: NSPoint(x: 50, y: 50))
        instant += FollowScrollController.inputWindow + .milliseconds(1)
        clip.scroll(to: NSPoint(x: 0, y: 400))
        #expect(clip.bounds.minY < 1 && controller.state.isPinned)

        // AppKit shows every wheel event to the monitor. One that belongs to no window changes nothing.
        let wheel = try #require(CGEvent(scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 1, wheel1: -10,
                                         wheel2: 0, wheel3: 0).flatMap(NSEvent.init(cgEvent:)))
        try #require(wheel.window == nil)
        NSApp.sendEvent(wheel)
        #expect(controller.observe(wheel) === wheel)
        clip.scroll(to: NSPoint(x: 0, y: 400))
        #expect(clip.bounds.minY < 1 && controller.state.isPinned)
        // A scroll key on its way to the window makes the next move the reader's.
        let key = try Self.key(116, windowNumber: window.windowNumber)
        #expect(controller.observe(key) === key)
        instant += .milliseconds(100)
        clip.scroll(to: NSPoint(x: 0, y: 400))
        #expect(controller.control == .jumpToBottom && !controller.state.isPinned)
        // Text that arrives below is announced and does not move the reader.
        document.setFrameSize(NSSize(width: 200, height: 1200))
        #expect(controller.control == .newReply)
        #expect(abs(clip.bounds.minY - 400) < 1)

        // The reader scrolls up while the text grows: the reader wins.
        controller.jump(glide: nil)
        #expect(controller.control == .none && clip.bounds.minY < 1)
        controller.readerBegan()
        clip.setBoundsOrigin(NSPoint(x: 0, y: 300))
        document.setFrameSize(NSSize(width: 200, height: 1250))
        controller.readerEnded()
        #expect(controller.control == .newReply)

        // While another view is shown, nothing is offered, followed or released.
        controller.setFollowing(false)
        #expect(controller.control == .none)
        controller.setFollowing(false)
        controller.jump(glide: 0.05)
        controller.release()
        document.setFrameSize(NSSize(width: 200, height: 1300))
        #expect(controller.control == .none && !controller.isFollowing)
        controller.setFollowing(true)
        #expect(clip.bounds.minY < 1)

        // A chosen turn releases the pin. The glide back ends at the bottom however long the machine takes.
        instant += FollowScrollController.inputWindow + .milliseconds(1)
        controller.release()
        clip.scroll(to: NSPoint(x: 0, y: 300))
        #expect(controller.control == .jumpToBottom && !controller.state.isPinned)
        controller.jump(glide: 0.05)
        #expect(controller.control == .none && controller.state.isPinned)
        #expect(controller.gliding)
        // The view can reach the bottom before AppKit reports that the glide finished, so wait for both.
        #expect(try await poll { clip.bounds.minY < 1 && !controller.gliding })
        controller.attach(to: nil)
        controller.reconcile()
        clip.scroll(to: NSPoint(x: 0, y: 300))
        #expect(abs(clip.bounds.minY - 300) < 1)
    }

    private static func key(_ code: UInt16, windowNumber: Int) throws -> NSEvent {
        try #require(NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: windowNumber,
            context: nil, characters: "", charactersIgnoringModifiers: "", isARepeat: false, keyCode: code))
    }

    @Test func theProbeIsAnInspectableAtomThatDrawsNothing() {
        let probe = FollowScrollProbe(controller: FollowScrollController())
        #expect(probe.componentDescriptor.id == "following-scroll-probe")
        #expect(probe.componentDescriptor.atomicLevel == .atom)
        let view = FollowingScrollView(accessibilityName: "Fixture") { EmptyView() }
        #expect(view.componentDescriptor.id == "following-scroll-view")
        #expect(view.componentDescriptor.atomicLevel == .template)
    }
}
