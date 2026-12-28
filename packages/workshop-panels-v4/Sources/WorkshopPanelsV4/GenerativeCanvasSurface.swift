import AppKit
import Foundation
import SwiftUI
import UIBase
import WebKit
import WorkshopTheme
import WorkshopUI

/// Contract identifier and offline sandbox policy for Tier-2 `@helms-ai/generative-canvas@1` surfaces.
public enum GenerativeCanvasPolicy: Sendable {
    public static let contractID = "@helms-ai/generative-canvas@1"
    public static let maxHTMLBytes = 262_144
    public static let messageHandlerName = "workshopCanvas"
    public static let minHeight: CGFloat = 120
    public static let maxHeight: CGFloat = 720

    public static let strictOfflineCSP =
        "default-src 'none'; img-src data:; style-src 'unsafe-inline'; script-src 'unsafe-inline'; connect-src 'none'; frame-src 'none'; object-src 'none'; base-uri 'none'; form-action 'none';"

    public enum ValidationOutcome: Equatable, Sendable {
        case allowed
        case denied(reason: String)
    }

    private static let allowedXMLNamespaceDeclarations: [String] = [
        "xmlns=\"http://www.w3.org/2000/svg\"",
        "xmlns='http://www.w3.org/2000/svg'",
        "xmlns:xlink=\"http://www.w3.org/1999/xlink\"",
        "xmlns:xlink='http://www.w3.org/1999/xlink'",
        "xmlns=\"http://www.w3.org/1999/xhtml\"",
        "xmlns='http://www.w3.org/1999/xhtml'",
        // Exact quoted W3C namespace URI constants used by offline DOM scripting (e.g. createElementNS).
        "\"http://www.w3.org/2000/svg\"",
        "'http://www.w3.org/2000/svg'",
        "\"http://www.w3.org/1999/xlink\"",
        "'http://www.w3.org/1999/xlink'",
        "\"http://www.w3.org/1999/xhtml\"",
        "'http://www.w3.org/1999/xhtml'",
    ]

    private static let deniedAPIPatterns: [String] = [
        #"\bfetch\s*\("#,
        #"\[\s*['"]fetch['"]\s*\]"#,
        #"\bxmlhttprequest\b"#,
        #"\bnew\s+websocket\b"#,
        #"\bnew\s+eventsource\b"#,
        #"\bnavigator\s*\.\s*sendbeacon\b"#,
        #"http-equiv\s*=\s*['"]refresh['"]"#,
        #"\bimport\s*\("#,
    ]

    /// Fail-closed validation rejecting external origins, network APIs, or oversized payloads
    /// while permitting static W3C XML namespace URIs (e.g. `xmlns="http://www.w3.org/2000/svg"`).
    public static func validate(html: String) -> ValidationOutcome {
        let trimmed = html.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return .denied(reason: "Canvas HTML payload is empty.")
        }
        guard html.utf8.count <= maxHTMLBytes else {
            return .denied(reason: "Canvas HTML exceeds the 256 KiB sandbox ceiling.")
        }
        var scrubbed = trimmed.lowercased()
        for ns in allowedXMLNamespaceDeclarations {
            scrubbed = scrubbed.replacingOccurrences(of: ns, with: "")
        }
        for marker in ["http://", "https://", "ws://", "wss://", "src=\"//", "src='//", "href=\"//", "href='//"] {
            if scrubbed.contains(marker) {
                return .denied(reason: "External network resources are denied inside the offline canvas sandbox.")
            }
        }
        for pattern in deniedAPIPatterns {
            if scrubbed.range(of: pattern, options: .regularExpression) != nil {
                return .denied(reason: "Network APIs are denied inside the offline canvas sandbox.")
            }
        }
        return .allowed
    }

    /// Clamps a canvas height into the safe responsive bounds (`120...720pt`).
    public static func clampedHeight(_ rawHeight: CGFloat) -> CGFloat {
        min(maxHeight, max(minHeight, rawHeight))
    }

    /// Parses a `{ kind: "resize", height: <number> }` bridge payload and clamps to `120...720pt`.
    public static func parseResizeHeight(_ rawBody: Any) -> CGFloat? {
        parseRawResizeHeight(rawBody).map(clampedHeight)
    }

    /// The content height that a resize payload reports, before clamping. Above `maxHeight`, the canvas scrolls itself.
    public static func parseRawResizeHeight(_ rawBody: Any) -> CGFloat? {
        guard let dict = rawBody as? [String: Any],
              (dict["kind"] as? String) == "resize" else {
            return nil
        }
        let numericHeight: Double?
        if let d = dict["height"] as? Double {
            numericHeight = d
        } else if let i = dict["height"] as? Int {
            numericHeight = Double(i)
        } else if let n = dict["height"] as? NSNumber {
            numericHeight = n.doubleValue
        } else {
            numericHeight = nil
        }
        guard let height = numericHeight, height.isFinite, height > 0 else {
            return nil
        }
        return CGFloat(height)
    }

    /// Returns the CSS custom property map for a `ThemeTokens` palette.
    public static func themeTokensPayload(for theme: ThemeTokens) -> [String: String] {
        [
            "--bg-000": cssHex(theme.colors.bg000),
            "--bg-100": cssHex(theme.colors.bg100),
            "--bg-200": cssHex(theme.colors.bg200),
            "--text-100": cssHex(theme.colors.text100),
            "--text-200": cssHex(theme.colors.text200),
            "--text-300": cssHex(theme.colors.text300),
            "--accent": cssHex(theme.colors.accent),
            "--accent-text": cssHex(theme.colors.accentText),
            "--line-200": cssHex(theme.colors.line200),
            "--success": cssHex(theme.colors.success),
            "--warning": cssHex(theme.colors.warning),
            "--danger": cssHex(theme.colors.danger),
            "--radius-md": "\(Int(theme.radius.md))px",
        ]
    }

    /// Generates an idempotent JavaScript call updating active CSS variables in place without reloading DOM.
    public static func themeApplyScript(for theme: ThemeTokens) -> String {
        let entries = themeTokensPayload(for: theme)
            .sorted { $0.key < $1.key }
            .map { key, value in "\"\(key)\":\"\(value)\"" }
            .joined(separator: ",")
        return "window.__workshopApplyTheme && window.__workshopApplyTheme({\(entries)});"
    }

    /// Wraps validated HTML in a strict offline CSP document styled with active Workshop theme tokens,
    /// responsive SVG/image rules, debounced `ResizeObserver`, and live theme push support.
    public static func wrapDocument(html: String, theme: ThemeTokens) -> String {
        let cssVars = themeTokensPayload(for: theme)
            .sorted { $0.key < $1.key }
            .map { key, value in "      \(key): \(value);" }
            .joined(separator: "\n")

        return """
        <!DOCTYPE html>
        <html>
        <head>
          <meta charset="utf-8" />
          <meta http-equiv="Content-Security-Policy" content="\(strictOfflineCSP)" />
          <style>
            :root {
        \(cssVars)
            }
            * { box-sizing: border-box; }
            html {
              margin: 0;
              padding: 0;
              background: var(--bg-100);
            }
            body {
              margin: 0;
              padding: 0;
              background: var(--bg-100);
              color: var(--text-100);
              font-family: -apple-system, BlinkMacSystemFont, sans-serif;
              font-size: 13px;
              overflow-x: hidden;
              overflow-y: auto;
            }
            #__workshop_canvas_root {
              padding: 12px;
              width: 100%;
            }
            svg { max-width: 100%; height: auto; display: block; }
            img { max-width: 100%; height: auto; }
          </style>
          <script>
            window.__workshopApplyTheme = function(tokens) {
              if (!tokens || typeof tokens !== "object") return;
              var root = document.documentElement;
              for (var key in tokens) {
                if (Object.prototype.hasOwnProperty.call(tokens, key) && key.indexOf("--") === 0) {
                  root.style.setProperty(key, String(tokens[key]));
                }
              }
            };
            window.workshopDispatch = function(commandID, argumentsMap) {
              if (window.webkit && window.webkit.messageHandlers && window.webkit.messageHandlers.\(messageHandlerName)) {
                window.webkit.messageHandlers.\(messageHandlerName).postMessage({
                  kind: "command",
                  commandID: String(commandID || ""),
                  arguments: argumentsMap || {}
                });
              }
            };
            window.workshopReply = function(actionID, payload, label) {
              if (window.webkit && window.webkit.messageHandlers && window.webkit.messageHandlers.\(messageHandlerName)) {
                window.webkit.messageHandlers.\(messageHandlerName).postMessage({
                  kind: "reply",
                  actionID: String(actionID || ""),
                  label: label ? String(label) : "",
                  payload: (payload && typeof payload === "object" && !Array.isArray(payload)) ? payload : {}
                });
              }
            };
            window.workshopState = function(patch) {
              if (patch && typeof patch === "object" && !Array.isArray(patch) && window.webkit && window.webkit.messageHandlers && window.webkit.messageHandlers.\(messageHandlerName)) {
                window.webkit.messageHandlers.\(messageHandlerName).postMessage({
                  kind: "state",
                  patch: patch
                });
              }
            };
            (function() {
              var timer = null;
              var lastHeight = 0;
              function measureTarget() {
                return document.getElementById("__workshop_canvas_root") || document.body;
              }
              function postHeight() {
                var target = measureTarget();
                if (!target) return;
                var h = Math.ceil(Math.max(target.scrollHeight, target.getBoundingClientRect().height));
                if (h > 0 && Math.abs(h - lastHeight) >= 2) {
                  lastHeight = h;
                  if (window.webkit && window.webkit.messageHandlers && window.webkit.messageHandlers.\(messageHandlerName)) {
                    window.webkit.messageHandlers.\(messageHandlerName).postMessage({
                      kind: "resize",
                      height: h
                    });
                  }
                }
              }
              function schedulePostHeight() {
                if (timer) clearTimeout(timer);
                timer = setTimeout(postHeight, 48);
              }
              if (typeof ResizeObserver !== "undefined") {
                var ro = new ResizeObserver(schedulePostHeight);
                window.addEventListener("DOMContentLoaded", function() {
                  var target = measureTarget();
                  if (target) ro.observe(target);
                  schedulePostHeight();
                });
              }
              window.addEventListener("load", schedulePostHeight);
            })();
          </script>
        </head>
        <body><div id="__workshop_canvas_root">\(html)</div></body>
        </html>
        """
    }

    /// Extracts a sanitized `(trigger, arguments)` tuple from a canvas postMessage dictionary.
    /// `ownerPluginID` unconditionally overrides any client-supplied `pluginID`.
    public static func parseCommandPayload(
        _ rawBody: Any,
        pluginID: String,
        surfaceID: String,
        ownerPluginID: String? = nil,
        enforceConfirmForThirdParty: Bool = false
    ) -> (trigger: PanelCommandTrigger, arguments: [String: PolyglotJSONValue])? {
        guard let dict = rawBody as? [String: Any] else { return nil }
        if let kind = dict["kind"] as? String, kind != "command" {
            return nil
        }
        guard let commandID = dict["commandID"] as? String else {
            return nil
        }
        let trimmedCommandID = commandID.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedCommandID.isEmpty else { return nil }

        var typedArgs: [String: PolyglotJSONValue] = [:]
        if let rawArgs = dict["arguments"] as? [String: Any] {
            for (key, value) in rawArgs {
                if let converted = convertBridgeValue(value) {
                    typedArgs[key] = converted
                }
            }
        }
        let effectivePluginID = (ownerPluginID?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false)
            ? ownerPluginID!
            : pluginID
        let trigger = PanelCommandTrigger(
            commandID: trimmedCommandID,
            pluginID: effectivePluginID,
            surfaceID: surfaceID,
            safety: enforceConfirmForThirdParty ? .confirmRequired : .standard
        )
        return (trigger, typedArgs)
    }

    /// Parses a `{ kind: "reply", actionID, label?, payload? }` canvas postMessage into a `PanelStructuredReply`.
    public static func parseReplyPayload(
        _ rawBody: Any,
        surfaceID: String,
        blockID: String? = nil,
        sourceThreadID: String? = nil
    ) -> PanelStructuredReply? {
        guard let dict = rawBody as? [String: Any],
              (dict["kind"] as? String) == "reply",
              let rawActionID = dict["actionID"] as? String else {
            return nil
        }
        let actionID = rawActionID.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !actionID.isEmpty else { return nil }
        let rawLabel = (dict["label"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let label = rawLabel.isEmpty ? actionID : rawLabel
        var payload: [String: PolyglotJSONValue] = [:]
        if let rawPayload = dict["payload"] as? [String: Any] {
            for (key, value) in rawPayload {
                if let converted = convertBridgeValue(value) {
                    payload[key] = converted
                }
            }
        }
        let summary = (dict["summaryMarkdown"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? label
        return PanelStructuredReply(
            surfaceID: surfaceID,
            blockID: blockID ?? surfaceID,
            sourceThreadID: sourceThreadID,
            actionID: actionID,
            label: label,
            payload: payload,
            summaryMarkdown: summary.isEmpty ? label : summary
        )
    }

    /// Parses a `{ kind: "state", patch: { ... } }` canvas postMessage into a typed local `$state` patch dictionary.
    public static func parseStatePatchPayload(_ rawBody: Any) -> [String: PolyglotJSONValue]? {
        guard let dict = rawBody as? [String: Any],
              (dict["kind"] as? String) == "state",
              let rawPatch = dict["patch"] as? [String: Any] else {
            return nil
        }
        var typed: [String: PolyglotJSONValue] = [:]
        for (key, value) in rawPatch {
            let trimmedKey = key.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmedKey.isEmpty,
                  !PanelProjectionStore.isHostReadOnlyKey(trimmedKey),
                  let converted = convertBridgeValue(value) else {
                continue
            }
            typed[trimmedKey] = converted
        }
        return typed.isEmpty ? nil : typed
    }

    /// Dispatches a validated `window.workshopReply(actionID, payload)` bridge message through `@helms-ai/panel-reply@1`.
    @MainActor
    public static func handleReplyPayloadAsync(
        _ rawBody: Any,
        surfaceID: String,
        blockID: String? = nil,
        sourceThreadID: String? = nil,
        replyDispatcher: (any PanelReplyDispatching)?
    ) async -> PanelReplyDeliveryResult? {
        guard let replyDispatcher,
              let reply = parseReplyPayload(
                rawBody,
                surfaceID: surfaceID,
                blockID: blockID,
                sourceThreadID: sourceThreadID
              ) else {
            return nil
        }
        return await replyDispatcher.dispatchReply(reply)
    }

    /// Applies a validated `window.workshopState(patch)` bridge message strictly into the local `$state` overlay.
    @MainActor
    @discardableResult
    public static func handleStatePatchPayload(
        _ rawBody: Any,
        store: PanelProjectionStore?
    ) -> Bool {
        guard let store, let patch = parseStatePatchPayload(rawBody) else { return false }
        return store.updateLocalState(patch, key: "$state")
    }

    /// Synchronous canvas bridge handler preserving strict confirmation gating on direct sync calls.
    @MainActor
    public static func handleBridgePayload(
        _ rawBody: Any,
        pluginID: String,
        surfaceID: String,
        ownerPluginID: String? = nil,
        dispatcher: (any PanelCommandDispatching)?
    ) -> PanelCommandExecutionResult? {
        guard let dispatcher,
              let parsed = parseCommandPayload(
                rawBody,
                pluginID: pluginID,
                surfaceID: surfaceID,
                ownerPluginID: ownerPluginID,
                enforceConfirmForThirdParty: true
              ) else {
            return nil
        }
        return dispatcher.dispatch(
            trigger: parsed.trigger,
            arguments: parsed.arguments,
            approvedByUser: false
        )
    }

    /// Sole-authority asynchronous canvas bridge handler overwriting `pluginID` with `ownerPluginID`
    /// and routing through `PanelCommandDispatching.dispatchAsync`.
    @MainActor
    public static func handleBridgePayloadAsync(
        _ rawBody: Any,
        pluginID: String,
        surfaceID: String,
        ownerPluginID: String? = nil,
        enforceConfirmForThirdParty: Bool = false,
        confirmationToken: String? = nil,
        dispatcher: (any PanelCommandDispatching)?
    ) async -> PanelCommandExecutionResult? {
        guard let dispatcher,
              let parsed = parseCommandPayload(
                rawBody,
                pluginID: pluginID,
                surfaceID: surfaceID,
                ownerPluginID: ownerPluginID,
                enforceConfirmForThirdParty: enforceConfirmForThirdParty
              ) else {
            return nil
        }
        return await dispatcher.dispatchAsync(
            trigger: parsed.trigger,
            arguments: parsed.arguments,
            confirmationToken: confirmationToken
        )
    }

    private static func convertBridgeValue(_ raw: Any) -> PolyglotJSONValue? {
        if let s = raw as? String { return .string(s) }
        if let number = raw as? NSNumber {
            if CFGetTypeID(number) == CFBooleanGetTypeID() {
                return .bool(number.boolValue)
            }
            let doubleVal = number.doubleValue
            if doubleVal.rounded() == doubleVal, doubleVal >= Double(Int.min), doubleVal <= Double(Int.max) {
                return .int(number.intValue)
            }
            return .double(doubleVal)
        }
        if let arr = raw as? [Any] {
            return .array(arr.compactMap(convertBridgeValue))
        }
        if let dict = raw as? [String: Any] {
            var out: [String: PolyglotJSONValue] = [:]
            for (k, v) in dict {
                if let converted = convertBridgeValue(v) {
                    out[k] = converted
                }
            }
            return .object(out)
        }
        if raw is NSNull {
            return .null
        }
        return nil
    }

    private static func cssHex(_ color: ThemeColor) -> String {
        let r = max(0, min(255, Int((color.red * 255.0).rounded())))
        let g = max(0, min(255, Int((color.green * 255.0).rounded())))
        let b = max(0, min(255, Int((color.blue * 255.0).rounded())))
        return String(format: "#%02x%02x%02x", r, g, b)
    }
}

/// Who scrolls when the pointer is over a canvas in a scrolling transcript.
///
/// A canvas grows to its content, up to `GenerativeCanvasPolicy.maxHeight`. Until then it has nothing to
/// scroll, and a web view that kept the wheel would stop the transcript under the pointer. So it passes
/// vertical moves on, and keeps them only when its own content is taller than its frame, or the move is sideways.
public enum GenerativeCanvasWheelPolicy {
    public static func forwardsToTranscript(contentHeight: CGFloat, deltaX: CGFloat, deltaY: CGFloat) -> Bool {
        guard abs(deltaY) >= abs(deltaX) else { return false }
        return contentHeight <= GenerativeCanvasPolicy.maxHeight
    }
}

/// Tier-2 lazy viewport-mounted, network-denied `WKWebView` surface (`@helms-ai/generative-canvas@1`).
/// Renders a purposeful static poster when offscreen or blocked; mounts live WebKit only while visible,
/// resizes dynamically via `ResizeObserver`, and updates all 4 Workshop themes live without reloading DOM.
/// Deterministic height stabilization state for `GenerativeCanvasSurfaceView`.
/// Prevents transcript scroll-view yo-yo jumping by:
/// 1. Deferring `WKWebView` mounting while `isStreaming == true` so partial HTML/CSS/JS chunks never trigger repeated full reloads.
/// 2. Retaining the last measured height across `html` updates rather than collapsing back to `preferredHeight`.
/// 3. Suppressing sub-threshold (`< 4pt`) WebKit rounding oscillation.
public struct GenerativeCanvasHeightState: Equatable, Sendable {
    public static let resizeJitterThreshold: CGFloat = 4

    public let preferredHeight: CGFloat
    public private(set) var measuredHeight: CGFloat?

    public init(preferredHeight: CGFloat = 280, measuredHeight: CGFloat? = nil) {
        self.preferredHeight = GenerativeCanvasPolicy.clampedHeight(preferredHeight)
        self.measuredHeight = measuredHeight.map(GenerativeCanvasPolicy.clampedHeight)
    }

    public var activeHeight: CGFloat {
        GenerativeCanvasPolicy.clampedHeight(measuredHeight ?? preferredHeight)
    }

    public static func shouldMountWebView(isMountedInViewport: Bool, isStreaming: Bool) -> Bool {
        isMountedInViewport && !isStreaming
    }

    @discardableResult
    public mutating func applyMeasuredHeight(_ rawHeight: CGFloat) -> Bool {
        let clamped = GenerativeCanvasPolicy.clampedHeight(rawHeight)
        if let existing = measuredHeight, abs(clamped - existing) < Self.resizeJitterThreshold {
            return false
        }
        measuredHeight = clamped
        return true
    }

    public mutating func noteHTMLChanged() {
        // Keep the last settled height until the reloaded document reports its next ResizeObserver value.
    }
}

public struct GenerativeCanvasSurfaceView: InspectableComponent {
    @Environment(\.workshopTheme) private var theme
    @Environment(\.panelCommandDispatcher) private var envDispatcher
    @Environment(\.panelReplyDispatcher) private var envReplyDispatcher
    @Environment(\.panelProjectionStore) private var envProjectionStore
    @Environment(\.panelReplySourceThreadID) private var envSourceThreadID

    public let surfaceID: String
    public let title: String?
    public let html: String
    public let preferredHeight: CGFloat
    public let isStreaming: Bool
    public let pluginID: String
    public let ownerPluginID: String?
    public let enforceConfirmForThirdParty: Bool
    public let dispatcher: (any PanelCommandDispatching)?
    public let replyDispatcher: (any PanelReplyDispatching)?
    public let projectionStore: PanelProjectionStore?
    public let blockID: String?
    public let sourceThreadID: String?

    @State private var isMountedInViewport = false
    @State private var frozenSnapshot: NSImage?
    @State private var heightState: GenerativeCanvasHeightState
    @State private var lastCommandResult: PanelCommandExecutionResult?
    @State private var pendingConfirmation: PanelPendingConfirmationState?
    @State private var fallbackLocalStore = PanelProjectionStore()

    private var effectiveDispatcher: (any PanelCommandDispatching)? {
        dispatcher ?? envDispatcher
    }

    private var effectiveReplyDispatcher: (any PanelReplyDispatching)? {
        replyDispatcher ?? envReplyDispatcher
    }

    private var effectiveProjectionStore: PanelProjectionStore {
        projectionStore ?? envProjectionStore ?? fallbackLocalStore
    }

    private var effectiveSourceThreadID: String? {
        sourceThreadID ?? envSourceThreadID
    }

    private var activeHeight: CGFloat {
        heightState.activeHeight
    }

    public init(
        surfaceID: String,
        title: String? = nil,
        html: String,
        preferredHeight: CGFloat = 280,
        isStreaming: Bool = false,
        pluginID: String = "helms.assistant",
        ownerPluginID: String? = nil,
        enforceConfirmForThirdParty: Bool = false,
        dispatcher: (any PanelCommandDispatching)? = nil,
        replyDispatcher: (any PanelReplyDispatching)? = nil,
        projectionStore: PanelProjectionStore? = nil,
        blockID: String? = nil,
        sourceThreadID: String? = nil
    ) {
        self.surfaceID = surfaceID
        self.title = title
        self.html = html
        let clampedPreferred = GenerativeCanvasPolicy.clampedHeight(preferredHeight)
        self.preferredHeight = clampedPreferred
        self.isStreaming = isStreaming
        self.pluginID = pluginID
        self.ownerPluginID = ownerPluginID
        self.enforceConfirmForThirdParty = enforceConfirmForThirdParty
        self.dispatcher = dispatcher
        self.replyDispatcher = replyDispatcher
        self.projectionStore = projectionStore
        self.blockID = blockID
        self.sourceThreadID = sourceThreadID
        self._heightState = State(initialValue: GenerativeCanvasHeightState(preferredHeight: clampedPreferred))
    }

    internal init(
        surfaceID: String,
        title: String? = nil,
        html: String,
        preferredHeight: CGFloat = 280,
        isStreaming: Bool = false,
        pluginID: String = "helms.assistant",
        ownerPluginID: String? = nil,
        enforceConfirmForThirdParty: Bool = false,
        dispatcher: (any PanelCommandDispatching)? = nil,
        replyDispatcher: (any PanelReplyDispatching)? = nil,
        projectionStore: PanelProjectionStore? = nil,
        blockID: String? = nil,
        sourceThreadID: String? = nil,
        initialMountedInViewport: Bool,
        initialFrozenSnapshot: NSImage? = nil,
        initialCommandResult: PanelCommandExecutionResult? = nil,
        initialPendingConfirmation: PanelPendingConfirmationState? = nil
    ) {
        self.init(
            surfaceID: surfaceID,
            title: title,
            html: html,
            preferredHeight: preferredHeight,
            isStreaming: isStreaming,
            pluginID: pluginID,
            ownerPluginID: ownerPluginID,
            enforceConfirmForThirdParty: enforceConfirmForThirdParty,
            dispatcher: dispatcher,
            replyDispatcher: replyDispatcher,
            projectionStore: projectionStore,
            blockID: blockID,
            sourceThreadID: sourceThreadID
        )
        self._isMountedInViewport = State(initialValue: initialMountedInViewport)
        self._frozenSnapshot = State(initialValue: initialFrozenSnapshot)
        self._lastCommandResult = State(initialValue: initialCommandResult)
        self._pendingConfirmation = State(initialValue: initialPendingConfirmation)
    }

    public var componentDescriptor: ComponentDescriptor {
        ComponentDescriptor(
            id: "organism.generative-canvas.\(surfaceID)",
            name: title ?? "Sandboxed Canvas",
            atomicLevel: .organism,
            kind: .panel
        )
    }

    public var componentBody: some View {
        VStack(alignment: .leading, spacing: theme.space.s1_5) {
            HStack(spacing: theme.space.s2) {
                Text(verbatim: title ?? "Interactive Canvas")
                    .font(theme.font(\.small, weight: .semibold))
                    .foregroundStyle(theme.colors.text100.color)
                    .lineLimit(1)
                Spacer(minLength: 0)
                Tag("Offline sandbox", tone: .neutral, preserveCase: true)
            }

            if isStreaming {
                streamingPlaceholder()
                    .frame(height: activeHeight)
            } else {
                let outcome = GenerativeCanvasPolicy.validate(html: html)
                switch outcome {
                case .allowed:
                    if GenerativeCanvasHeightState.shouldMountWebView(
                        isMountedInViewport: isMountedInViewport,
                        isStreaming: isStreaming
                    ) {
                        SandboxedCanvasWebViewRepresentable(
                            rawHTML: html,
                            theme: theme,
                            surfaceID: surfaceID,
                            blockID: blockID,
                            sourceThreadID: effectiveSourceThreadID,
                            pluginID: pluginID,
                            ownerPluginID: ownerPluginID,
                            enforceConfirmForThirdParty: enforceConfirmForThirdParty,
                            dispatcher: effectiveDispatcher,
                            replyDispatcher: effectiveReplyDispatcher,
                            projectionStore: effectiveProjectionStore,
                            onSnapshotCaptured: { frozenSnapshot = $0 },
                            onResize: { newHeight in
                                _ = heightState.applyMeasuredHeight(newHeight)
                            },
                            onCommandResult: { result, trigger, args in
                                applyCommandResult(result, trigger: trigger, arguments: args)
                            },
                            onReplyResult: { replyResult, actionID in
                                let status: PanelCommandExecutionStatus = switch replyResult.status {
                                case .sent: .executed
                                case .queued: .queued
                                case .refused: .denied
                                case .unavailable: .failed
                                }
                                lastCommandResult = PanelCommandExecutionResult(
                                    correlationID: replyResult.correlationID,
                                    commandID: actionID,
                                    status: status,
                                    message: replyResult.message
                                )
                                pendingConfirmation = nil
                            }
                        )
                        .frame(height: activeHeight)
                        .clipShape(RoundedRectangle(cornerRadius: theme.radius.sm))
                    } else {
                        posterFallback(message: "Canvas paused while offscreen")
                            .frame(height: activeHeight)
                    }
                case .denied(let reason):
                    posterFallback(message: reason)
                }
            }

            if lastCommandResult != nil || pendingConfirmation != nil {
                PanelCommandFeedbackBar(
                    nodeID: surfaceID,
                    result: lastCommandResult,
                    pendingConfirmation: pendingConfirmation,
                    onConfirm: { confirmPending() },
                    onCancel: {
                        if let token = pendingConfirmation?.token {
                            effectiveDispatcher?.cancelConfirmation(token: token)
                        }
                        pendingConfirmation = nil
                        lastCommandResult = nil
                    }
                )
            }
        }
        .padding(theme.space.s2_5)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: theme.radius.md)
                .fill(theme.colors.bg100.color)
        )
        .overlay(
            RoundedRectangle(cornerRadius: theme.radius.md)
                .stroke(theme.colors.line200.color, lineWidth: 1)
        )
        .onAppear { isMountedInViewport = true }
        .onDisappear { isMountedInViewport = false }
        .onChange(of: html) { _, _ in heightState.noteHTMLChanged() }
    }

    private func streamingPlaceholder() -> some View {
        let byteCount = html.utf8.count
        let formattedSize: String = if byteCount >= 1024 {
            String(format: "%.1f KB", Double(byteCount) / 1024.0)
        } else {
            "\(byteCount) B"
        }
        return VStack(alignment: .leading, spacing: theme.space.s1_5) {
            HStack(spacing: theme.space.s2) {
                ProgressView().controlSize(.small)
                Text(verbatim: "Streaming interactive canvas…")
                    .font(theme.font(\.small, weight: .medium))
                    .foregroundStyle(theme.colors.text200.color)
                Spacer(minLength: 0)
                if byteCount > 0 {
                    Text(verbatim: formattedSize)
                        .font(theme.monospaced(\.caption))
                        .foregroundStyle(theme.colors.text300.color)
                }
            }
            Text(verbatim: "The sandboxed canvas mounts once the block finishes streaming to keep scrolling steady.")
                .font(theme.font(\.caption))
                .foregroundStyle(theme.colors.text300.color)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(theme.space.s3)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(
            RoundedRectangle(cornerRadius: theme.radius.sm)
                .fill(theme.colors.bg200.color)
        )
    }

    private func applyCommandResult(
        _ result: PanelCommandExecutionResult,
        trigger: PanelCommandTrigger,
        arguments: [String: PolyglotJSONValue]
    ) {
        lastCommandResult = result
        if result.status == .confirmationRequired {
            pendingConfirmation = PanelPendingConfirmationState(
                trigger: trigger,
                arguments: arguments,
                token: result.confirmationToken,
                prompt: result.message
            )
        } else {
            pendingConfirmation = nil
        }
    }

    private func confirmPending() {
        guard let pending = pendingConfirmation, let dispatcher = effectiveDispatcher else { return }
        pendingConfirmation = nil
        Task { @MainActor in
            let result = await dispatcher.dispatchAsync(
                trigger: pending.trigger,
                arguments: pending.arguments,
                confirmationToken: pending.token
            )
            applyCommandResult(result, trigger: pending.trigger, arguments: pending.arguments)
        }
    }

    @ViewBuilder
    private func posterFallback(message: String) -> some View {
        if let frozenSnapshot {
            Image(nsImage: frozenSnapshot)
                .resizable()
                .aspectRatio(contentMode: .fit)
                .frame(maxWidth: .infinity, maxHeight: activeHeight)
                .clipShape(RoundedRectangle(cornerRadius: theme.radius.sm))
        } else {
            VStack(alignment: .leading, spacing: theme.space.s1) {
                HStack(spacing: theme.space.s1_5) {
                    Image(systemName: "shield.lefthalf.filled")
                        .font(theme.font(\.caption))
                        .foregroundStyle(theme.colors.text300.color)
                    Text(verbatim: message)
                        .font(theme.font(\.caption))
                        .foregroundStyle(theme.colors.text200.color)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(theme.space.s3)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: theme.radius.sm)
                    .fill(theme.colors.bg200.color)
            )
        }
    }
}

/// A canvas web view that passes the wheel on while it has nothing of its own to scroll.
internal final class TranscriptCanvasWebView: WKWebView {
    weak var coordinator: SandboxedCanvasWebViewRepresentable.Coordinator?

    override func scrollWheel(with event: NSEvent) {
        let contentHeight = coordinator?.contentHeight ?? 0
        if GenerativeCanvasWheelPolicy.forwardsToTranscript(
            contentHeight: contentHeight, deltaX: event.scrollingDeltaX, deltaY: event.scrollingDeltaY
        ), let target = enclosingScrollView ?? nextResponder {
            target.scrollWheel(with: event)
        } else {
            super.scrollWheel(with: event)
        }
    }
}

internal struct SandboxedCanvasWebViewRepresentable: NSViewRepresentable {
    let rawHTML: String
    let theme: ThemeTokens
    let surfaceID: String
    let blockID: String?
    let sourceThreadID: String?
    let pluginID: String
    let ownerPluginID: String?
    let enforceConfirmForThirdParty: Bool
    let dispatcher: (any PanelCommandDispatching)?
    let replyDispatcher: (any PanelReplyDispatching)?
    let projectionStore: PanelProjectionStore
    let onSnapshotCaptured: (NSImage?) -> Void
    let onResize: (CGFloat) -> Void
    let onCommandResult: (PanelCommandExecutionResult, PanelCommandTrigger, [String: PolyglotJSONValue]) -> Void
    let onReplyResult: (PanelReplyDeliveryResult, String) -> Void

    final class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate, WKScriptMessageHandler {
        var lastLoadedRawHTML: String = ""
        var lastAppliedThemeID: String = ""
        var latestTheme: ThemeTokens
        var isNavigationFinished: Bool = false
        var surfaceID: String
        var blockID: String?
        var sourceThreadID: String?
        var pluginID: String
        var ownerPluginID: String?
        var enforceConfirmForThirdParty: Bool
        var dispatcher: (any PanelCommandDispatching)?
        var replyDispatcher: (any PanelReplyDispatching)?
        var projectionStore: PanelProjectionStore
        var onSnapshotCaptured: (NSImage?) -> Void
        var onResize: (CGFloat) -> Void
        /// The content height that the document last reported, before clamping.
        var contentHeight: CGFloat = 0
        var onCommandResult: (PanelCommandExecutionResult, PanelCommandTrigger, [String: PolyglotJSONValue]) -> Void
        var onReplyResult: (PanelReplyDeliveryResult, String) -> Void

        init(
            theme: ThemeTokens,
            surfaceID: String,
            blockID: String?,
            sourceThreadID: String?,
            pluginID: String,
            ownerPluginID: String?,
            enforceConfirmForThirdParty: Bool,
            dispatcher: (any PanelCommandDispatching)?,
            replyDispatcher: (any PanelReplyDispatching)?,
            projectionStore: PanelProjectionStore,
            onSnapshotCaptured: @escaping (NSImage?) -> Void,
            onResize: @escaping (CGFloat) -> Void,
            onCommandResult: @escaping (PanelCommandExecutionResult, PanelCommandTrigger, [String: PolyglotJSONValue]) -> Void,
            onReplyResult: @escaping (PanelReplyDeliveryResult, String) -> Void
        ) {
            self.latestTheme = theme
            self.surfaceID = surfaceID
            self.blockID = blockID
            self.sourceThreadID = sourceThreadID
            self.pluginID = pluginID
            self.ownerPluginID = ownerPluginID
            self.enforceConfirmForThirdParty = enforceConfirmForThirdParty
            self.dispatcher = dispatcher
            self.replyDispatcher = replyDispatcher
            self.projectionStore = projectionStore
            self.onSnapshotCaptured = onSnapshotCaptured
            self.onResize = onResize
            self.onCommandResult = onCommandResult
            self.onReplyResult = onReplyResult
        }

        func captureSnapshot(from webView: WKWebView) {
            guard webView.bounds.width > 0, webView.bounds.height > 0 else { return }
            let capture = onSnapshotCaptured
            webView.takeSnapshot(with: nil) { image, _ in
                if let image {
                    capture(image)
                }
            }
        }

        func applyThemeLive(_ theme: ThemeTokens, to webView: WKWebView) {
            lastAppliedThemeID = theme.id
            let script = GenerativeCanvasPolicy.themeApplyScript(for: theme)
            webView.evaluateJavaScript(script) { [weak self, weak webView] _, _ in
                guard let self, let webView else { return }
                Task { @MainActor in
                    self.captureSnapshot(from: webView)
                }
            }
        }

        func webView(
            _ webView: WKWebView,
            decidePolicyFor navigationAction: WKNavigationAction,
            decisionHandler: @escaping @MainActor @Sendable (WKNavigationActionPolicy) -> Void
        ) {
            let url = navigationAction.request.url
            if url == nil || url?.absoluteString == "about:blank" {
                decisionHandler(.allow)
            } else {
                decisionHandler(.cancel)
            }
        }

        func webView(
            _ webView: WKWebView,
            createWebViewWith configuration: WKWebViewConfiguration,
            for navigationAction: WKNavigationAction,
            windowFeatures: WKWindowFeatures
        ) -> WKWebView? {
            // Deny popups / window.open / target="_blank" escapes unconditionally.
            nil
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            isNavigationFinished = true
            if lastAppliedThemeID != latestTheme.id {
                applyThemeLive(latestTheme, to: webView)
            } else {
                captureSnapshot(from: webView)
            }
        }

        func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
            guard message.name == GenerativeCanvasPolicy.messageHandlerName else { return }
            if let rawHeight = GenerativeCanvasPolicy.parseRawResizeHeight(message.body) {
                contentHeight = rawHeight
                onResize(GenerativeCanvasPolicy.clampedHeight(rawHeight))
                return
            }
            if GenerativeCanvasPolicy.handleStatePatchPayload(message.body, store: projectionStore) {
                return
            }
            if let reply = GenerativeCanvasPolicy.parseReplyPayload(
                message.body,
                surfaceID: surfaceID,
                blockID: blockID,
                sourceThreadID: sourceThreadID
            ) {
                guard let replyDispatcher else { return }
                let reportReply = onReplyResult
                Task { @MainActor in
                    let result = await replyDispatcher.dispatchReply(reply)
                    reportReply(result, reply.actionID)
                }
                return
            }
            guard let dispatcher,
                  let parsed = GenerativeCanvasPolicy.parseCommandPayload(
                    message.body,
                    pluginID: pluginID,
                    surfaceID: surfaceID,
                    ownerPluginID: ownerPluginID,
                    enforceConfirmForThirdParty: enforceConfirmForThirdParty
                  ) else {
                return
            }
            let reportResult = onCommandResult
            Task { @MainActor in
                let result = await dispatcher.dispatchAsync(
                    trigger: parsed.trigger,
                    arguments: parsed.arguments,
                    confirmationToken: nil
                )
                reportResult(result, parsed.trigger, parsed.arguments)
            }
        }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(
            theme: theme,
            surfaceID: surfaceID,
            blockID: blockID,
            sourceThreadID: sourceThreadID,
            pluginID: pluginID,
            ownerPluginID: ownerPluginID,
            enforceConfirmForThirdParty: enforceConfirmForThirdParty,
            dispatcher: dispatcher,
            replyDispatcher: replyDispatcher,
            projectionStore: projectionStore,
            onSnapshotCaptured: onSnapshotCaptured,
            onResize: onResize,
            onCommandResult: onCommandResult,
            onReplyResult: onReplyResult
        )
    }

    func makeNSView(context: Context) -> WKWebView {
        let controller = WKUserContentController()
        controller.add(context.coordinator, name: GenerativeCanvasPolicy.messageHandlerName)
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .nonPersistent()
        config.userContentController = controller
        config.preferences.isElementFullscreenEnabled = false
        let webView = TranscriptCanvasWebView(frame: .zero, configuration: config)
        webView.coordinator = context.coordinator
        webView.navigationDelegate = context.coordinator
        webView.uiDelegate = context.coordinator
        webView.setValue(false, forKey: "drawsBackground")
        context.coordinator.isNavigationFinished = false
        context.coordinator.lastLoadedRawHTML = rawHTML
        context.coordinator.lastAppliedThemeID = theme.id
        context.coordinator.latestTheme = theme
        let wrapped = GenerativeCanvasPolicy.wrapDocument(html: rawHTML, theme: theme)
        webView.loadHTMLString(wrapped, baseURL: nil)
        return webView
    }

    func updateNSView(_ webView: WKWebView, context: Context) {
        context.coordinator.surfaceID = surfaceID
        context.coordinator.blockID = blockID
        context.coordinator.sourceThreadID = sourceThreadID
        context.coordinator.pluginID = pluginID
        context.coordinator.ownerPluginID = ownerPluginID
        context.coordinator.enforceConfirmForThirdParty = enforceConfirmForThirdParty
        context.coordinator.dispatcher = dispatcher
        context.coordinator.replyDispatcher = replyDispatcher
        context.coordinator.projectionStore = projectionStore
        context.coordinator.onSnapshotCaptured = onSnapshotCaptured
        context.coordinator.onResize = onResize
        context.coordinator.onCommandResult = onCommandResult
        context.coordinator.onReplyResult = onReplyResult
        context.coordinator.latestTheme = theme

        if context.coordinator.lastLoadedRawHTML != rawHTML {
            context.coordinator.isNavigationFinished = false
            context.coordinator.lastLoadedRawHTML = rawHTML
            context.coordinator.lastAppliedThemeID = theme.id
            let wrapped = GenerativeCanvasPolicy.wrapDocument(html: rawHTML, theme: theme)
            webView.loadHTMLString(wrapped, baseURL: nil)
        } else if context.coordinator.lastAppliedThemeID != theme.id,
                  context.coordinator.isNavigationFinished {
            context.coordinator.applyThemeLive(theme, to: webView)
        }
    }

    static func dismantleNSView(_ webView: WKWebView, coordinator: Coordinator) {
        webView.configuration.userContentController.removeScriptMessageHandler(
            forName: GenerativeCanvasPolicy.messageHandlerName
        )
        webView.stopLoading()
    }
}
