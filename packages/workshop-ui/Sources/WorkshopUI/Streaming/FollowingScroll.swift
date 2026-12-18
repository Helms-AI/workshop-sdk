import SwiftUI
import UIBase
import WorkshopTheme

/// Whether a transcript follows new text: it stays pinned at the bottom until the reader scrolls upward,
/// keeps the bottom visible when the composer shrinks the viewport, and surfaces contextual jump controls.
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
        isPinned = true
        hasUnseen = false
        lastDistanceFromBottom = 0
        if hasScrollMetrics {
            scrollOffset = max(0, contentHeight - viewportHeight)
        }
    }
}

/// The geometry a following scroll view measures: the content's height and its top/bottom edges in the viewport.
struct FollowGeometry: Equatable {
    var height: Double = 0
    var top: Double = 0
    var bottom: Double = 0
}

struct FollowGeometryKey: PreferenceKey {
    static let defaultValue = FollowGeometry()
    static func reduce(value: inout FollowGeometry, nextValue: () -> FollowGeometry) {
        value = nextValue()
    }
}

/// A vertical scroll view for a transcript. It stays at the bottom while the reader is there, unpins immediately on
/// upward scroll, keeps the bottom visible when the composer grows, and offers a floating jump button when scrolled up.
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
    @State private var follow: ScrollFollowState?
    @State private var viewport: Double = 0
    @State private var latestGeometry = FollowGeometry()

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

    private var activeControl: ScrollFollowState.FloatingControl {
        guard isFollowingEnabled else { return .none }
        return follow?.floatingControl ?? .none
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

    public var componentBody: some View {
        let space = "following-scroll-\(accessibilityName)"
        let control = activeControl
        ScrollViewReader { proxy in
            ScrollView {
                VStack(spacing: 0) {
                    Color.clear.frame(height: Metrics.hairline).id(Self.startID)
                    content
                    Color.clear.frame(height: Metrics.hairline).id(Self.endID)
                }
                .background {
                    GeometryReader { box in
                        let frame = box.frame(in: .named(space))
                        Color.clear.preference(
                            key: FollowGeometryKey.self,
                            value: FollowGeometry(height: frame.height, top: frame.minY, bottom: frame.maxY)
                        )
                    }
                }
            }
            .coordinateSpace(name: space)
            .background {
                GeometryReader { box in
                    Color.clear.onChange(of: box.size.height, initial: true) { _, height in
                        viewport = height
                        reconcile(geometry: latestGeometry, viewportHeight: height, proxy: proxy)
                    }
                }
            }
            .onPreferenceChange(FollowGeometryKey.self) { geometry in
                latestGeometry = geometry
                reconcile(geometry: geometry, viewportHeight: viewport, proxy: proxy)
            }
            .onChange(of: isFollowingEnabled) { _, enabled in
                if enabled {
                    if follow?.isPinned != false {
                        scrollWithoutAnimation(proxy, to: Self.endID, anchor: .bottom)
                    }
                } else {
                    scrollWithoutAnimation(proxy, to: Self.startID, anchor: .top)
                }
            }
            .onChange(of: followTrigger) { _, _ in
                guard isFollowingEnabled else { return }
                jump(proxy)
            }
            .onChange(of: scrollTarget, initial: true) { _, target in
                guard let target else { return }
                if target == Self.endID {
                    jump(proxy)
                } else {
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
                        jump(proxy)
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

    private func reconcile(geometry: FollowGeometry, viewportHeight: Double, proxy: ScrollViewProxy) {
        guard isFollowingEnabled, viewportHeight > 0, geometry.height > 0 else { return }
        var state = follow ?? ScrollFollowState(threshold: theme.space.s6)
        let scrollOffset = max(0, -geometry.top)
        let action = state.update(contentHeight: geometry.height, viewportHeight: viewportHeight, scrollOffset: scrollOffset)
        follow = state
        if action == .follow {
            scrollWithoutAnimation(proxy, to: Self.endID, anchor: .bottom)
        }
    }

    private func scrollWithoutAnimation(_ proxy: ScrollViewProxy, to id: String, anchor: UnitPoint) {
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            proxy.scrollTo(id, anchor: anchor)
        }
    }

    private func jump(_ proxy: ScrollViewProxy) {
        var state = follow ?? ScrollFollowState(threshold: theme.space.s6)
        state.jump()
        follow = state
        withAnimation(Motion.animation(\.base, in: theme, reduceMotion: reduceMotion)) {
            proxy.scrollTo(Self.endID, anchor: .bottom)
        }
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
