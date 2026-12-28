import Foundation
import SwiftUI
import UIBase
import WorkshopTheme
import WorkshopUI

/// Wire contract constants mirrored inside `WorkshopPanelsV4` for `@helms-ai/generative-surface@1`.
public enum GenerativeSurfaceChromeContract: Sendable {
    public static let contractID = "@helms-ai/generative-surface@1"
    public static let chromeTrailingSlotID = "assistant.generative-ui.chrome.trailing"
    public static let pinnedWorkbenchSlotID = "workbench.generative-ui.pinned"
}

/// Strictly typed surface descriptor carried by `GenerativeSurfaceChromeBar` promotion actions.
public struct GenerativeSurfacePayload: Identifiable, Equatable, Hashable, Sendable {
    public var id: String { surfaceID }
    public let surfaceID: String
    public let blockID: String
    public let title: String
    public let format: String
    public let source: String
    public let ownerPluginID: String
    public let isStreaming: Bool

    public init(
        surfaceID: String? = nil,
        blockID: String,
        title: String,
        format: String,
        source: String,
        ownerPluginID: String = "helms.assistant",
        isStreaming: Bool = false
    ) {
        let trimmedBlock = blockID.trimmingCharacters(in: .whitespacesAndNewlines)
        let resolvedID = surfaceID?.trimmingCharacters(in: .whitespacesAndNewlines)
        self.surfaceID = (resolvedID?.isEmpty == false) ? resolvedID! : trimmedBlock
        self.blockID = trimmedBlock
        let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        self.title = trimmedTitle.isEmpty ? "Interactive Surface" : trimmedTitle
        self.format = format.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        self.source = source
        let trimmedOwner = ownerPluginID.trimmingCharacters(in: .whitespacesAndNewlines)
        self.ownerPluginID = trimmedOwner.isEmpty ? "helms.assistant" : trimmedOwner
        self.isStreaming = isStreaming
    }
}

/// Host-supplied promotion callbacks injected via `@Environment(\.generativeSurfaceActions)`.
public struct GenerativeSurfacePromotionCallbacks: Sendable {
    public let isPinned: @MainActor @Sendable (String) -> Bool
    public let isPoppedOut: @MainActor @Sendable (String) -> Bool
    public let isDeveloperModeEnabled: @MainActor @Sendable () -> Bool
    public let onPopOut: @MainActor @Sendable (GenerativeSurfacePayload) -> Void
    public let onTogglePin: @MainActor @Sendable (GenerativeSurfacePayload) -> Void
    public let onRefresh: (@MainActor @Sendable (GenerativeSurfacePayload) -> Void)?
    public let onInspectSource: (@MainActor @Sendable (GenerativeSurfacePayload) -> Void)?

    public init(
        isPinned: @escaping @MainActor @Sendable (String) -> Bool = { _ in false },
        isPoppedOut: @escaping @MainActor @Sendable (String) -> Bool = { _ in false },
        isDeveloperModeEnabled: @escaping @MainActor @Sendable () -> Bool = { false },
        onPopOut: @escaping @MainActor @Sendable (GenerativeSurfacePayload) -> Void = { _ in },
        onTogglePin: @escaping @MainActor @Sendable (GenerativeSurfacePayload) -> Void = { _ in },
        onRefresh: (@MainActor @Sendable (GenerativeSurfacePayload) -> Void)? = nil,
        onInspectSource: (@MainActor @Sendable (GenerativeSurfacePayload) -> Void)? = nil
    ) {
        self.isPinned = isPinned
        self.isPoppedOut = isPoppedOut
        self.isDeveloperModeEnabled = isDeveloperModeEnabled
        self.onPopOut = onPopOut
        self.onTogglePin = onTogglePin
        self.onRefresh = onRefresh
        self.onInspectSource = onInspectSource
    }
}

public extension EnvironmentValues {
    /// Host callbacks enabling inline Generative UI blocks to pop out, pin to Workbench,
    /// refresh, or inspect source without coupling `WorkshopPanelsV4` to `mac/`.
    @Entry var generativeSurfaceActions: GenerativeSurfacePromotionCallbacks? = nil
}

/// Compact, Anti-AI-Slop header strip (`@helms-ai/generative-surface@1`) mounted above inline
/// Generative UI surfaces with `Pop out`, `Pin to Workspace`, `Refresh`, Developer-Mode-gated
/// `Inspect Source`, and a trailing OpenSlot container (`assistant.generative-ui.chrome.trailing`).
public struct GenerativeSurfaceChromeBar<TrailingSlot: View>: InspectableComponent {
    @Environment(\.workshopTheme) private var theme
    @Environment(\.generativeSurfaceActions) private var envActions

    public let payload: GenerativeSurfacePayload
    public let actions: GenerativeSurfacePromotionCallbacks?
    public let showsSourceInspector: Bool
    public let onLocalRefresh: (() -> Void)?
    public let onToggleSourceInspector: (() -> Void)?
    private let trailingSlot: TrailingSlot

    public init(
        payload: GenerativeSurfacePayload,
        actions: GenerativeSurfacePromotionCallbacks? = nil,
        showsSourceInspector: Bool = false,
        onLocalRefresh: (() -> Void)? = nil,
        onToggleSourceInspector: (() -> Void)? = nil,
        @ViewBuilder trailingSlot: () -> TrailingSlot
    ) {
        self.payload = payload
        self.actions = actions
        self.showsSourceInspector = showsSourceInspector
        self.onLocalRefresh = onLocalRefresh
        self.onToggleSourceInspector = onToggleSourceInspector
        self.trailingSlot = trailingSlot()
    }

    public var componentDescriptor: ComponentDescriptor {
        ComponentDescriptor(
            id: "molecule.generative-surface-chrome.\(payload.surfaceID)",
            name: "Generative Surface Chrome",
            atomicLevel: .molecule,
            kind: .panel
        )
    }

    private var effectiveActions: GenerativeSurfacePromotionCallbacks? {
        actions ?? envActions
    }

    private var developerModeEnabled: Bool {
        effectiveActions?.isDeveloperModeEnabled() ?? false
    }

    private var canPromote: Bool {
        !payload.isStreaming && effectiveActions != nil
    }

    public var componentBody: some View {
        HStack(alignment: .center, spacing: theme.space.s1_5) {
            Text(verbatim: payload.title)
                .font(theme.font(\.caption, weight: .semibold))
                .foregroundStyle(theme.colors.text100.color)
                .lineLimit(1)
                .truncationMode(.tail)
                .layoutPriority(1)

            Spacer(minLength: theme.space.s2)

            HStack(spacing: theme.space.s1) {
                if let activeActions = effectiveActions {
                    let poppedOut = activeActions.isPoppedOut(payload.surfaceID)
                    let pinned = activeActions.isPinned(payload.surfaceID)

                    Button {
                        activeActions.onPopOut(payload)
                    } label: {
                        Label(poppedOut ? "Window" : "Pop out", systemImage: "macwindow.on.rectangle")
                    }
                    .buttonStyle(.workshop(.quiet, size: .small))
                    .disabled(!canPromote)
                    .help(payload.isStreaming ? "Wait for surface rendering to finish" : (poppedOut ? "Focus popped-out window" : "Pop out into a separate window"))
                    .accessibilityLabel(poppedOut ? "Focus popped-out window" : "Pop out")

                    Button {
                        activeActions.onTogglePin(payload)
                    } label: {
                        Label(pinned ? "Pinned" : "Pin", systemImage: pinned ? "pin.fill" : "pin")
                    }
                    .buttonStyle(.workshop(.quiet, size: .small))
                    .disabled(!canPromote)
                    .help(payload.isStreaming ? "Wait for surface rendering to finish" : (pinned ? "Unpin from Workspace" : "Pin to Workspace"))
                    .accessibilityLabel(pinned ? "Unpin from Workspace" : "Pin to Workspace")
                }

                Button {
                    onLocalRefresh?()
                    effectiveActions?.onRefresh?(payload)
                } label: {
                    Label("Refresh", systemImage: "arrow.clockwise")
                }
                .buttonStyle(.workshop(.quiet, size: .small))
                .disabled(payload.isStreaming)
                .help(payload.isStreaming ? "Wait for surface rendering to finish" : "Refresh surface")
                .accessibilityLabel("Refresh")

                if developerModeEnabled {
                    Button {
                        onToggleSourceInspector?()
                        effectiveActions?.onInspectSource?(payload)
                    } label: {
                        Label(
                            showsSourceInspector ? "Hide Source" : "Inspect Source",
                            systemImage: "chevron.left.forwardslash.chevron.right"
                        )
                    }
                    .buttonStyle(.workshop(.quiet, size: .small))
                    .help("Inspect raw \(payload.format) source")
                    .accessibilityLabel("Inspect Source")
                }

                trailingSlot
            }
            .fixedSize(horizontal: true, vertical: false)
        }
        .padding(.horizontal, theme.space.s2)
        .padding(.vertical, theme.space.s1)
        .background(theme.colors.bg100.color)
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(theme.colors.line100.color)
                .frame(height: 1)
        }
    }
}

public extension GenerativeSurfaceChromeBar where TrailingSlot == EmptyView {
    init(
        payload: GenerativeSurfacePayload,
        actions: GenerativeSurfacePromotionCallbacks? = nil,
        showsSourceInspector: Bool = false,
        onLocalRefresh: (() -> Void)? = nil,
        onToggleSourceInspector: (() -> Void)? = nil
    ) {
        self.init(
            payload: payload,
            actions: actions,
            showsSourceInspector: showsSourceInspector,
            onLocalRefresh: onLocalRefresh,
            onToggleSourceInspector: onToggleSourceInspector,
            trailingSlot: { EmptyView() }
        )
    }
}

/// Developer-Mode collapsible monospaced source viewer paired with `GenerativeSurfaceChromeBar`.
public struct GenerativeSurfaceSourceDrawer: InspectableComponent {
    @Environment(\.workshopTheme) private var theme

    public let surfaceID: String
    public let format: String
    public let source: String
    public let clipboard: any ClipboardWriting
    public let copyToClipboard: (@MainActor (String) -> Void)?
    @State private var copied = false

    public init(
        surfaceID: String,
        format: String,
        source: String,
        clipboard: any ClipboardWriting = SystemClipboard(),
        copyToClipboard: (@MainActor (String) -> Void)? = nil
    ) {
        self.surfaceID = surfaceID
        self.format = format
        self.source = source
        self.clipboard = clipboard
        self.copyToClipboard = copyToClipboard
    }

    public var componentDescriptor: ComponentDescriptor {
        ComponentDescriptor(
            id: "molecule.generative-surface-source.\(surfaceID)",
            name: "Generative Surface Source Inspector",
            atomicLevel: .molecule,
            kind: .surface
        )
    }

    private var canCopy: Bool {
        copyToClipboard != nil || clipboard.isAvailable
    }

    public var componentBody: some View {
        VStack(alignment: .leading, spacing: theme.space.s1_5) {
            HStack(spacing: theme.space.s2) {
                Text(verbatim: format)
                    .font(theme.monospaced(\.caption, weight: .medium))
                    .foregroundStyle(theme.colors.text300.color)
                Spacer(minLength: theme.space.s2)
                Button(copied ? "Copied" : "Copy Source") {
                    if let copyToClipboard {
                        copyToClipboard(source)
                    } else if clipboard.isAvailable {
                        clipboard.write(source)
                    }
                    copied = true
                }
                .buttonStyle(.workshop(.quiet, size: .small))
                .disabled(!canCopy)
                .help(canCopy ? "Copy surface source" : "Clipboard unavailable")
            }

            ScrollView(.vertical) {
                Text(verbatim: source)
                    .font(theme.monospaced(\.caption))
                    .foregroundStyle(theme.colors.text200.color)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(maxHeight: 200)
        }
        .padding(theme.space.s2)
        .background(theme.colors.bg000.color)
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(theme.colors.line100.color)
                .frame(height: 1)
        }
    }
}
