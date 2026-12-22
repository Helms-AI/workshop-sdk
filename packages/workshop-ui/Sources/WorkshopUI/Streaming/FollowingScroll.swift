import AppKit
import Observation
import SwiftUI
import UIBase
import WorkshopTheme

/// Whether a transcript follows new text.
///
/// Report what happened with `readerScrolled`, `layoutChanged`, `positionChanged`, `jump` and `release`.
/// Then only the reader changes the pin: scrolling up releases it, returning to the bottom or asking for
/// the newest text restores it. A layout change never releases it, so text that arrives in bursts, rows
/// that change height after they load and a composer that grows cannot leave a pinned reader behind.
///
/// The two `update` methods infer the reader's intent from geometry alone. They cannot tell a scroll that
/// landed short from a reader who scrolled up, so `FollowingScrollView` no longer calls them. They remain
/// for callers that have no input events to go by.
public struct ScrollFollowState: Sendable, Equatable {
    /// What the view should do after a geometry change.
    public enum Action: Sendable, Equatable {
        case none
        /// Scroll to the bottom without animation, so growth reads as text pushing up.
        case follow
    }

    /// Which floating jump affordance the scroll view should show, if any.
    public enum FloatingControl: Sendable, Equatable {
        case none
        /// New text arrived below while the reader was scrolled up.
        case newReply
        /// No unseen text, but the reader is far up in finished history.
        case jumpToBottom
    }

    /// How close to the bottom, in points, still counts as at the bottom when returning downward.
    public let threshold: Double
    /// Whether the reader is pinned to the bottom.
    public private(set) var isPinned = true
    /// Whether text arrived below the visible area while the reader looked elsewhere.
    public private(set) var hasUnseen = false
    private var contentHeight: Double = 0
    private var viewportHeight: Double = 0
    private var scrollOffset: Double = 0
    private var lastDistanceFromBottom: Double = 0
    private var hasScrollMetrics = false

    /// Movement smaller than this, in points, is not a decision to leave the bottom.
    public static let slack = 4.0

    /// How far the newest text sits below the visible area, in points, as last reported.
    public var distanceFromBottom: Double { lastDistanceFromBottom }

    public init(threshold: Double) {
        self.threshold = max(threshold, 0)
    }

    /// The floating button state to show at the bottom of the viewport.
    public var floatingControl: FloatingControl {
        if hasUnseen { return .newReply }
        let jumpDistance = max(threshold * 3, 96)
        if !isPinned && lastDistanceFromBottom > jumpDistance { return .jumpToBottom }
        return .none
    }

    /// Reports content height, viewport height, and scroll offset from top for directional smart scrolling.
    public mutating func update(contentHeight: Double, viewportHeight: Double, scrollOffset: Double) -> Action {
        let previousHeight = self.contentHeight
        let previousViewport = self.viewportHeight
        let previousOffset = self.scrollOffset
        let hadMetrics = self.hasScrollMetrics
        let distanceFromBottom = contentHeight - viewportHeight - scrollOffset
        let grew = contentHeight > previousHeight + 0.5
        let shrank = previousHeight > 0 && contentHeight < previousHeight - 0.5
        let viewportShrank = hadMetrics && previousViewport > 0 && viewportHeight < previousViewport - 0.5
        let scrolledUp = hadMetrics && !shrank && scrollOffset < previousOffset - 1.0 && distanceFromBottom > 1.0

        self.contentHeight = contentHeight
        self.viewportHeight = viewportHeight
        self.scrollOffset = scrollOffset
        self.lastDistanceFromBottom = distanceFromBottom
        self.hasScrollMetrics = viewportHeight > 0

        if scrolledUp {
            isPinned = false
            if grew { hasUnseen = true }
            return .none
        }
        if viewportShrank && isPinned {
            hasUnseen = false
            return contentHeight > viewportHeight + 0.5 ? .follow : .none
        }
        if grew {
            if isPinned { return .follow }
            hasUnseen = true
            return .none
        }
        if shrank && isPinned && distanceFromBottom <= threshold {
            hasUnseen = false
            return .none
        }
        if !isPinned {
            if distanceFromBottom <= threshold {
                isPinned = true
                hasUnseen = false
            }
        } else if distanceFromBottom > threshold {
            isPinned = false
        } else {
            hasUnseen = false
        }
        return .none
    }

    /// Reports the content height and how far its bottom sits below the visible area.
    public mutating func update(contentHeight: Double, distanceFromBottom: Double) -> Action {
        let previousHeight = self.contentHeight
        let previousDistance = self.lastDistanceFromBottom
        let deltaHeight = max(0, contentHeight - previousHeight)
        let grew = contentHeight > previousHeight + 0.5
        self.contentHeight = contentHeight
        self.lastDistanceFromBottom = distanceFromBottom
        if grew {
            // If the user actively scrolled upward faster than content growth, unpin immediately
            // rather than yanking them back to the bottom.
            if isPinned && previousHeight > 0 && distanceFromBottom > previousDistance + deltaHeight + 1.5 {
                isPinned = false
                hasUnseen = true
                return .none
            }
            if isPinned { return .follow }
            hasUnseen = true
            return .none
        }
        isPinned = distanceFromBottom <= threshold
        if isPinned { hasUnseen = false }
        return .none
    }

    /// The reader asked for the newest text (or submitted a new prompt).
    public mutating func jump() {
        pin()
        if hasScrollMetrics {
            scrollOffset = max(0, contentHeight - viewportHeight)
        }
    }

    /// The reader moved the transcript. Moving up releases the pin. Moving down to the bottom restores it.
    public mutating func readerScrolled(movedUp: Bool, distanceFromBottom: Double) {
        lastDistanceFromBottom = max(0, distanceFromBottom)
        if movedUp {
            if lastDistanceFromBottom > Self.slack { isPinned = false }
        } else if lastDistanceFromBottom <= max(threshold, Self.slack) {
            pin()
        }
    }

    /// The content or the viewport changed size. A pinned reader always follows.
    public mutating func layoutChanged(grew: Bool, distanceFromBottom: Double) -> Action {
        if isPinned {
            lastDistanceFromBottom = 0
            return .follow
        }
        lastDistanceFromBottom = max(0, distanceFromBottom)
        if lastDistanceFromBottom <= Self.slack {
            // The content now fits, or shrank up to the reader: nothing is left below.
            pin()
            return .follow
        }
        if grew { hasUnseen = true }
        return .none
    }

    /// The view moved without the reader, for example when the system restored a position.
    public mutating func positionChanged(distanceFromBottom: Double) {
        if !isPinned { lastDistanceFromBottom = max(0, distanceFromBottom) }
    }

    /// The reader asked for an earlier turn.
    public mutating func release() {
        isPinned = false
    }

    /// The same reader position under another threshold.
    func withThreshold(_ threshold: Double) -> ScrollFollowState {
        var copy = ScrollFollowState(threshold: threshold)
        copy.isPinned = isPinned
        copy.hasUnseen = hasUnseen
        copy.contentHeight = contentHeight
        copy.viewportHeight = viewportHeight
        copy.scrollOffset = scrollOffset
        copy.lastDistanceFromBottom = lastDistanceFromBottom
        copy.hasScrollMetrics = hasScrollMetrics
        return copy
    }

    private mutating func pin() {
        isPinned = true
        hasUnseen = false
        lastDistanceFromBottom = 0
    }
}

/// Where a scroll view shows its document, measured from the top.
struct FollowScrollMetrics: Equatable {
    var contentHeight = 0.0
    var viewportHeight = 0.0
    var offset = 0.0

    var distanceFromBottom: Double { contentHeight - viewportHeight - offset }
    var bottomOffset: Double { max(0, contentHeight - viewportHeight) }
}

/// Binds a `ScrollFollowState` to the scroll view that shows the transcript.
///
/// It reads position and size from AppKit and counts a move as the reader's only while the reader is
/// scrolling: a live scroll, a wheel tick or a scroll key. A row that loads late, a burst of text or a
/// position the system restores cannot release the pin.
@MainActor @Observable
final class FollowScrollController: NSObject {
    /// The jump control the transcript shows now.
    private(set) var control = ScrollFollowState.FloatingControl.none
    @ObservationIgnored private(set) var state: ScrollFollowState
    @ObservationIgnored private(set) var isFollowing = true
    @ObservationIgnored private weak var scrollView: NSScrollView?
    @ObservationIgnored private var last = FollowScrollMetrics()
    @ObservationIgnored private var adjusting = false
    @ObservationIgnored private(set) var gliding = false
    @ObservationIgnored private var liveScrolling = false
    @ObservationIgnored private var lastInput: ContinuousClock.Instant?
    @ObservationIgnored private var monitor: Any?
    @ObservationIgnored private let now: () -> ContinuousClock.Instant

    /// How long after a wheel tick or scroll key a move still counts as the reader's.
    nonisolated static let inputWindow: Duration = .milliseconds(500)
    /// Page Up, Page Down, Home, End, Up and Down.
    nonisolated static let scrollKeys: Set<UInt16> = [115, 116, 119, 121, 125, 126]
    /// A size change smaller than this, in points, is rounding.
    nonisolated static let sizeTolerance = 0.5
    /// A move smaller than this, in points, is rounding.
    nonisolated static let moveTolerance = 0.01

    /// Whether an event is the reader scrolling this transcript.
    nonisolated static func isReaderInput(scrollWheel: Bool, keyCode: UInt16, inWindow: Bool, inside: Bool) -> Bool {
        guard inWindow else { return false }
        return scrollWheel ? inside : scrollKeys.contains(keyCode)
    }

    /// - Parameters:
    ///   - threshold: How close to the bottom, in points, counts as back at the bottom.
    ///   - now: The clock that times the reader's input. Tests replace it.
    init(threshold: Double = 0, now: @escaping () -> ContinuousClock.Instant = { .now }) {
        state = ScrollFollowState(threshold: threshold)
        self.now = now
    }

    private var readerActive: Bool {
        if liveScrolling { return true }
        guard let lastInput else { return false }
        return now() - lastInput < Self.inputWindow
    }

    /// The reader started a gesture or dragged the scroller.
    func readerBegan() {
        liveScrolling = true
        gliding = false
    }

    /// The gesture ended. Its last movement still counts.
    func readerEnded() {
        liveScrolling = false
        readerInput()
        reconcile()
    }

    /// A wheel tick or scroll key arrived.
    func readerInput() {
        lastInput = now()
        gliding = false
    }

    @objc private func liveScrollBegan(_ note: Notification) { readerBegan() }
    @objc private func liveScrollEnded(_ note: Notification) { readerEnded() }
    @objc private func geometryChanged(_ note: Notification) { reconcile() }

    /// Counts a wheel or key event as the reader's when it targets this transcript.
    func note(scrollWheel: Bool, keyCode: UInt16, windowNumber: Int, location: NSPoint) {
        guard let scrollView else { return }
        let inWindow = scrollView.window?.windowNumber == windowNumber
        let inside = scrollView.bounds.contains(scrollView.convert(location, from: nil))
        if Self.isReaderInput(scrollWheel: scrollWheel, keyCode: keyCode, inWindow: inWindow, inside: inside) {
            readerInput()
        }
    }

    /// Watches an event on its way to the window. It never consumes the event.
    func observe(_ event: NSEvent) -> NSEvent? {
        let wheel = event.type == .scrollWheel
        note(scrollWheel: wheel, keyCode: wheel ? 0 : event.keyCode, windowNumber: event.windowNumber,
             location: event.locationInWindow)
        return event
    }

    func setThreshold(_ threshold: Double) {
        guard threshold != state.threshold else { return }
        state = state.withThreshold(threshold)
        publish()
    }

    /// Starts observing `view`. A second call with the same view changes nothing.
    func attach(to view: NSScrollView?) {
        guard view !== scrollView else { return }
        let center = NotificationCenter.default
        if let old = scrollView {
            center.removeObserver(self, name: NSView.boundsDidChangeNotification, object: old.contentView)
            center.removeObserver(self, name: NSView.frameDidChangeNotification, object: old.documentView)
            center.removeObserver(self, name: NSView.frameDidChangeNotification, object: old.contentView)
            center.removeObserver(self, name: NSScrollView.willStartLiveScrollNotification, object: old)
            center.removeObserver(self, name: NSScrollView.didEndLiveScrollNotification, object: old)
        }
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        scrollView = view
        last = FollowScrollMetrics()
        liveScrolling = false
        gliding = false
        guard let view else { return }
        center.addObserver(self, selector: #selector(liveScrollBegan), name: NSScrollView.willStartLiveScrollNotification,
                           object: view)
        center.addObserver(self, selector: #selector(liveScrollEnded), name: NSScrollView.didEndLiveScrollNotification,
                           object: view)
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.scrollWheel, .keyDown]) { [weak self] event in
            self?.observe(event) ?? event
        }
        view.contentView.postsBoundsChangedNotifications = true
        view.contentView.postsFrameChangedNotifications = true
        view.documentView?.postsFrameChangedNotifications = true
        // Resizing the viewport, as a growing composer does, changes its frame without a bounds notice.
        center.addObserver(self, selector: #selector(geometryChanged), name: NSView.frameDidChangeNotification,
                           object: view.contentView)
        center.addObserver(self, selector: #selector(geometryChanged), name: NSView.boundsDidChangeNotification,
                           object: view.contentView)
        center.addObserver(self, selector: #selector(geometryChanged), name: NSView.frameDidChangeNotification,
                           object: view.documentView)
        reconcile()
    }

    /// False while the view shows something other than the transcript, which reads from the top.
    func setFollowing(_ following: Bool) {
        guard following != isFollowing else { return }
        isFollowing = following
        if following {
            jump(glide: nil)
        } else {
            publish()
            scroll(to: 0, glide: nil)
        }
    }

    /// Shows the newest text and follows it again. `glide` is the seconds to animate, or nil to move at once.
    func jump(glide: Double?) {
        guard isFollowing else { return }
        state.jump()
        publish()
        scroll(to: metrics()?.bottomOffset ?? 0, glide: glide)
    }

    /// Call before taking the reader to a chosen turn: they now read history.
    func release() {
        guard isFollowing else { return }
        gliding = false
        state.release()
        if let now = metrics() { state.positionChanged(distanceFromBottom: now.distanceFromBottom) }
        publish()
    }

    /// Compares the scroll view with its last known geometry and applies what changed.
    func reconcile() {
        guard !adjusting, let now = metrics() else { return }
        let resized = abs(now.contentHeight - last.contentHeight) > Self.sizeTolerance
            || abs(now.viewportHeight - last.viewportHeight) > Self.sizeTolerance
        let moved = abs(now.offset - last.offset) > Self.moveTolerance
        let previous = last
        last = now
        guard isFollowing else { return }
        let reading = readerActive
        if resized {
            if reading, now.offset < previous.offset - ScrollFollowState.slack {
                // The reader scrolled up in the same moment the text grew. The reader wins.
                state.readerScrolled(movedUp: true, distanceFromBottom: now.distanceFromBottom)
            }
            let grew = now.contentHeight > previous.contentHeight + Self.sizeTolerance
            if state.layoutChanged(grew: grew, distanceFromBottom: now.distanceFromBottom) == .follow {
                scroll(to: now.bottomOffset, glide: nil)
            }
        } else if moved, reading {
            state.readerScrolled(movedUp: now.offset < previous.offset, distanceFromBottom: now.distanceFromBottom)
        } else if moved, !gliding {
            // Nobody scrolled. Keep a pinned reader at the bottom and only measure a released one.
            state.positionChanged(distanceFromBottom: now.distanceFromBottom)
            if state.isPinned, now.distanceFromBottom > Self.sizeTolerance { scroll(to: now.bottomOffset, glide: nil) }
        }
        publish()
    }

    private func publish() {
        let next = isFollowing ? state.floatingControl : .none
        if next != control { control = next }
    }

    private func metrics() -> FollowScrollMetrics? {
        guard let scrollView, let document = scrollView.documentView else { return nil }
        let visible = scrollView.contentView.bounds
        let height = document.frame.height
        guard visible.height > 0 else { return nil }
        let offset = document.isFlipped ? visible.minY : height - visible.maxY
        return FollowScrollMetrics(contentHeight: height, viewportHeight: visible.height, offset: offset)
    }

    private func scroll(to offset: Double, glide: Double?) {
        guard let scrollView, let document = scrollView.documentView else { return }
        let clip = scrollView.contentView
        let height = document.frame.height
        let y = document.isFlipped ? offset : max(0, height - clip.bounds.height - offset)
        let target = NSPoint(x: clip.bounds.minX, y: y)
        guard abs(clip.bounds.minY - y) > Self.moveTolerance else { return }
        guard let glide else {
            adjusting = true
            clip.scroll(to: target)
            scrollView.reflectScrolledClipView(clip)
            adjusting = false
            if let now = metrics() { last = now }
            return
        }
        // The reader stays pinned while it glides: moving down never releases the pin.
        gliding = true
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = glide
            context.allowsImplicitAnimation = true
            clip.animator().setBoundsOrigin(target)
            scrollView.reflectScrolledClipView(clip)
        }, completionHandler: { [weak self] in
            MainActor.assumeIsolated { self?.glideEnded() }
        })
    }

    /// Rows that loaded during the glide moved the bottom. Land on the real one.
    private func glideEnded() {
        guard gliding else { return }
        gliding = false
        if isFollowing, state.isPinned, let now = metrics() { scroll(to: now.bottomOffset, glide: nil) }
        reconcile()
    }
}

/// Finds the scroll view that holds the transcript and hands it to the controller. It draws nothing.
struct FollowScrollProbe: InspectableComponent {
    let controller: FollowScrollController

    var componentDescriptor: ComponentDescriptor {
        ComponentDescriptor(
            id: "following-scroll-probe",
            name: "Following Scroll Probe",
            atomicLevel: .atom,
            kind: .service
        )
    }

    var componentBody: some View {
        Bridge(controller: controller).accessibilityHidden(true)
    }

    final class ProbeView: NSView {
        var controller: FollowScrollController?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            controller?.attach(to: window == nil ? nil : enclosingScrollView)
        }
    }

    private struct Bridge: NSViewRepresentable {
        let controller: FollowScrollController

        func makeNSView(context: Context) -> ProbeView {
            let view = ProbeView()
            view.controller = controller
            return view
        }

        func updateNSView(_ view: ProbeView, context: Context) {
            view.controller = controller
            if view.window != nil { controller.attach(to: view.enclosingScrollView) }
        }
    }
}

/// A vertical scroll view for a transcript. It follows new text while the reader is at the bottom, leaves the
/// reader alone once they scroll up, and offers one floating button to return to the newest text.
@available(macOS 14, *)
public struct FollowingScrollView<Content: View>: InspectableComponent {
    private let accessibilityName: String
    private let newReplyTitle: String
    private let jumpToBottomTitle: String
    private let isFollowingEnabled: Bool
    private let followTrigger: Int
    @Binding private var scrollTarget: String?
    private let content: Content
    @Environment(\.adeTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var controller = FollowScrollController()

    /// The id of the invisible view at the start of the content.
    public static var startID: String { "following-scroll-start" }
    /// The id of the invisible view at the end of the content.
    public static var endID: String { "following-scroll-end" }

    /// - Parameters:
    ///   - accessibilityName: The transcript's spoken name.
    ///   - newReplyTitle: The words on the button that jumps to unseen new text.
    ///   - scrollTarget: An item id to show; the view clears it once shown.
    ///   - jumpToBottomTitle: The words on the button that returns to the bottom of finished history.
    ///   - isFollowingEnabled: False while showing an overlay/inspector view that should stay top-aligned.
    ///   - followTrigger: Increment when the user submits a new message to pin and scroll to the latest turn.
    ///   - content: The transcript.
    public init(
        accessibilityName: String,
        newReplyTitle: String = "New reply",
        scrollTarget: Binding<String?> = .constant(nil),
        jumpToBottomTitle: String = "Latest",
        isFollowingEnabled: Bool = true,
        followTrigger: Int = 0,
        @ViewBuilder content: () -> Content
    ) {
        self.accessibilityName = accessibilityName
        self.newReplyTitle = newReplyTitle
        self.jumpToBottomTitle = jumpToBottomTitle
        self.isFollowingEnabled = isFollowingEnabled
        self.followTrigger = followTrigger
        _scrollTarget = scrollTarget
        self.content = content()
    }

    public var componentDescriptor: ComponentDescriptor {
        ComponentDescriptor(
            id: "following-scroll-view",
            name: "Following Scroll View",
            atomicLevel: .template,
            kind: .surface,
            properties: [
                ComponentProperty(name: "accessibilityName", value: accessibilityName),
                ComponentProperty(name: "isFollowingEnabled", value: isFollowingEnabled ? "true" : "false"),
            ]
        )
    }

    /// The seconds a jump to the newest text glides, or nil when the reader asked for less motion.
    private var glide: Double? { reduceMotion ? nil : theme.duration.base }

    public var componentBody: some View {
        let control = controller.control
        ScrollViewReader { proxy in
            ScrollView {
                VStack(spacing: 0) {
                    Color.clear.frame(height: Metrics.hairline).id(Self.startID)
                    content
                    Color.clear.frame(height: Metrics.hairline).id(Self.endID)
                }
                .background { FollowScrollProbe(controller: controller) }
            }
            .onChange(of: theme.space.s6, initial: true) { _, threshold in controller.setThreshold(threshold) }
            .onChange(of: isFollowingEnabled, initial: true) { _, enabled in controller.setFollowing(enabled) }
            .onChange(of: followTrigger) { _, _ in controller.jump(glide: glide) }
            .onChange(of: scrollTarget, initial: true) { _, target in
                guard let target else { return }
                if target == Self.endID {
                    controller.jump(glide: glide)
                } else {
                    controller.release()
                    proxy.scrollTo(target, anchor: .center)
                }
                scrollTarget = nil
            }
            .overlay(alignment: .bottom) {
                if control != .none {
                    NewReplyButton(
                        title: control == .newReply ? newReplyTitle : jumpToBottomTitle,
                        prominent: control == .newReply
                    ) {
                        controller.jump(glide: glide)
                    }
                    .padding(.bottom, theme.space.s3)
                    .transition(.opacity)
                }
            }
            .animation(Motion.animation(\.base, in: theme, reduceMotion: reduceMotion), value: control)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(accessibilityName)
    }
}

/// The floating "New reply ↓" / "Latest ↓" button. It floats, so it carries the one shadow a popover may have.
@available(macOS 14, *)
struct NewReplyButton: InspectableComponent {
    let title: String
    var prominent = false
    let action: () -> Void
    @Environment(\.adeTheme) private var theme

    var componentDescriptor: ComponentDescriptor {
        ComponentDescriptor(
            id: "new-reply-button",
            name: "New Reply Button",
            atomicLevel: .atom,
            kind: .control,
            properties: [
                ComponentProperty(name: "title", value: title),
                ComponentProperty(name: "prominent", value: prominent ? "true" : "false"),
            ]
        )
    }

    var componentBody: some View {
        Button(action: action) {
            HStack(spacing: theme.space.s1_5) {
                if prominent {
                    StatusLightMark(state: .live)
                }
                Text(title)
                Image(systemName: "arrow.down").accessibilityHidden(true)
            }
        }
        .buttonStyle(.helms(.default, size: .small))
        .background(theme.color(\.bg200))
        .shadow(color: theme.color(\.scrim).opacity(0.4), radius: theme.space.s2, y: theme.space.s0_5)
        .accessibilityLabel("\(title), show the newest text")
    }
}
