import Foundation

// MARK: - Normative Models (@helms-ai/terminal-wall-layout@1)

public enum TerminalSplitAxis: String, Codable, Equatable, Hashable, CaseIterable, Sendable {
    case horizontal
    case vertical
}

public enum TerminalGridPreset: String, Codable, Equatable, Hashable, CaseIterable, Sendable {
    case oneByOne
    case twoByOne
    case oneByTwo
    case twoByTwo
    case threeByTwo
}

public enum TerminalPaneLaunchKind: String, Codable, Equatable, Hashable, CaseIterable, Sendable {
    case shell
    case harness
    case command
}

public enum TerminalFocusDirection: String, Codable, Equatable, Hashable, CaseIterable, Sendable {
    case left
    case right
    case up
    case down
}

public struct TerminalPaneSpec: Identifiable, Codable, Equatable, Hashable, Sendable {
    public let id: String
    public let title: String
    public let launchKind: TerminalPaneLaunchKind
    public let harnessID: String?
    public let command: String?
    public let workingDirectory: String
    public let worktreePath: String?
    public let autoWakeEnabled: Bool?
    public let autoWakeMailbox: String?
    public let autoWakeMode: SessionWakeupMode?
    public let autoWakeMentionedOnly: Bool?

    public init(
        id: String,
        title: String,
        launchKind: TerminalPaneLaunchKind = .shell,
        harnessID: String? = nil,
        command: String? = nil,
        workingDirectory: String,
        worktreePath: String? = nil,
        autoWakeEnabled: Bool? = nil,
        autoWakeMailbox: String? = nil,
        autoWakeMode: SessionWakeupMode? = nil,
        autoWakeMentionedOnly: Bool? = nil
    ) {
        self.id = id
        self.title = title
        self.launchKind = launchKind
        self.harnessID = harnessID
        self.command = command
        self.workingDirectory = workingDirectory
        self.worktreePath = worktreePath
        self.autoWakeEnabled = autoWakeEnabled
        self.autoWakeMailbox = autoWakeMailbox
        self.autoWakeMode = autoWakeMode
        self.autoWakeMentionedOnly = autoWakeMentionedOnly
    }
}

public indirect enum TerminalSplitNode: Codable, Equatable, Hashable, Sendable, Identifiable {
    case pane(TerminalPaneSpec)
    case split(id: String, axis: TerminalSplitAxis, ratio: Double, first: TerminalSplitNode, second: TerminalSplitNode)

    public var id: String {
        switch self {
        case .pane(let spec): spec.id
        case .split(let splitID, _, _, _, _): splitID
        }
    }

    private enum Kind: String, Codable {
        case pane
        case split
    }

    private enum CodingKeys: String, CodingKey {
        case kind, pane, id, axis, ratio, first, second
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let kind = try container.decode(Kind.self, forKey: .kind)
        switch kind {
        case .pane:
            let spec = try container.decode(TerminalPaneSpec.self, forKey: .pane)
            self = .pane(spec)
        case .split:
            let id = try container.decode(String.self, forKey: .id)
            let axis = try container.decode(TerminalSplitAxis.self, forKey: .axis)
            let ratio = try container.decode(Double.self, forKey: .ratio)
            let first = try container.decode(TerminalSplitNode.self, forKey: .first)
            let second = try container.decode(TerminalSplitNode.self, forKey: .second)
            self = .split(id: id, axis: axis, ratio: ratio, first: first, second: second)
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        switch self {
        case .pane(let spec):
            try container.encode(Kind.pane, forKey: .kind)
            try container.encode(spec, forKey: .pane)
        case .split(let id, let axis, let ratio, let first, let second):
            try container.encode(Kind.split, forKey: .kind)
            try container.encode(id, forKey: .id)
            try container.encode(axis, forKey: .axis)
            try container.encode(ratio, forKey: .ratio)
            try container.encode(first, forKey: .first)
            try container.encode(second, forKey: .second)
        }
    }
}

public struct TerminalWallTab: Identifiable, Codable, Equatable, Hashable, Sendable {
    public let id: String
    public let title: String
    public let root: TerminalSplitNode
    public let focusedPaneID: String?
    public let zoomedPaneID: String?

    public init(
        id: String,
        title: String,
        root: TerminalSplitNode,
        focusedPaneID: String? = nil,
        zoomedPaneID: String? = nil
    ) {
        self.id = id
        self.title = title
        self.root = root
        self.focusedPaneID = focusedPaneID
        self.zoomedPaneID = zoomedPaneID
    }
}

/// Persisted multi-tab Terminal Wall workspace layout for a project, with backward-compatible
/// computed single-tree accessors and transparent decoding of legacy v2 single-tree payloads.
public struct TerminalWallActiveLayout: Codable, Equatable, Hashable, Sendable {
    public let projectID: String?
    public let tabs: [TerminalWallTab]
    public let activeTabID: String?
    public let updatedAt: String

    private var resolvedActiveTab: TerminalWallTab? {
        if let activeTabID, let matched = tabs.first(where: { $0.id == activeTabID }) {
            return matched
        }
        return tabs.first
    }

    public var root: TerminalSplitNode {
        resolvedActiveTab?.root ?? TerminalWallTreeOps.buildGrid(.oneByOne, workingDirectory: "~")
    }

    public var focusedPaneID: String? {
        resolvedActiveTab?.focusedPaneID
    }

    public var zoomedPaneID: String? {
        resolvedActiveTab?.zoomedPaneID
    }

    public init(
        projectID: String? = nil,
        tabs: [TerminalWallTab],
        activeTabID: String?,
        updatedAt: String = Date().ISO8601Format()
    ) {
        self.projectID = projectID
        self.tabs = tabs
        self.activeTabID = activeTabID
        self.updatedAt = updatedAt
    }

    public init(
        projectID: String? = nil,
        root: TerminalSplitNode,
        focusedPaneID: String? = nil,
        zoomedPaneID: String? = nil,
        updatedAt: String = Date().ISO8601Format()
    ) {
        let defaultTab = TerminalWallTab(
            id: "tab-1",
            title: "Wall 1",
            root: root,
            focusedPaneID: focusedPaneID,
            zoomedPaneID: zoomedPaneID
        )
        self.projectID = projectID
        self.tabs = [defaultTab]
        self.activeTabID = defaultTab.id
        self.updatedAt = updatedAt
    }

    private enum CodingKeys: String, CodingKey {
        case projectID
        case tabs
        case activeTabID
        case updatedAt
        case root
        case focusedPaneID
        case zoomedPaneID
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let projectID = try container.decodeIfPresent(String.self, forKey: .projectID)
        let updatedAt = try container.decode(String.self, forKey: .updatedAt)

        if let tabs = try container.decodeIfPresent([TerminalWallTab].self, forKey: .tabs),
           !tabs.isEmpty || !container.contains(.root) {
            let activeTabID = try container.decodeIfPresent(String.self, forKey: .activeTabID)
            self.init(
                projectID: projectID,
                tabs: tabs,
                activeTabID: activeTabID,
                updatedAt: updatedAt
            )
        } else {
            let root = try container.decode(TerminalSplitNode.self, forKey: .root)
            let focusedPaneID = try container.decodeIfPresent(String.self, forKey: .focusedPaneID)
            let zoomedPaneID = try container.decodeIfPresent(String.self, forKey: .zoomedPaneID)
            self.init(
                projectID: projectID,
                root: root,
                focusedPaneID: focusedPaneID,
                zoomedPaneID: zoomedPaneID,
                updatedAt: updatedAt
            )
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encodeIfPresent(projectID, forKey: .projectID)
        try container.encode(tabs, forKey: .tabs)
        try container.encodeIfPresent(activeTabID, forKey: .activeTabID)
        try container.encode(updatedAt, forKey: .updatedAt)
    }
}

public struct TerminalWallPreset: Identifiable, Codable, Equatable, Hashable, Sendable {
    public let id: String
    public let name: String
    public let projectID: String?
    public let gridPreset: TerminalGridPreset?
    public let root: TerminalSplitNode

    public init(
        id: String,
        name: String,
        projectID: String? = nil,
        gridPreset: TerminalGridPreset? = nil,
        root: TerminalSplitNode
    ) {
        self.id = id
        self.name = name
        self.projectID = projectID
        self.gridPreset = gridPreset
        self.root = root
    }
}

public struct TerminalWallViewportSize: Codable, Equatable, Hashable, Sendable {
    public let width: Double
    public let height: Double
    public let dividerThickness: Double
    public let cellWidth: Double
    public let cellHeight: Double
    public let chromeHeight: Double
    public let minCols: Int
    public let maxCols: Int
    public let minRows: Int
    public let maxRows: Int

    public init(
        width: Double,
        height: Double,
        dividerThickness: Double = 5.0,
        cellWidth: Double = 8.0,
        cellHeight: Double = 16.0,
        chromeHeight: Double = 28.0,
        minCols: Int = 20,
        maxCols: Int = 400,
        minRows: Int = 6,
        maxRows: Int = 160
    ) {
        self.width = max(0, width.isFinite ? width : 0)
        self.height = max(0, height.isFinite ? height : 0)
        self.dividerThickness = max(0, dividerThickness.isFinite ? dividerThickness : 0)
        self.cellWidth = (cellWidth.isFinite && cellWidth > 0) ? cellWidth : 8.0
        self.cellHeight = (cellHeight.isFinite && cellHeight > 0) ? cellHeight : 16.0
        self.chromeHeight = max(0, chromeHeight.isFinite ? chromeHeight : 0)
        let safeMinCols = max(1, minCols)
        let safeMaxCols = max(safeMinCols, maxCols)
        let safeMinRows = max(1, minRows)
        let safeMaxRows = max(safeMinRows, maxRows)
        self.minCols = safeMinCols
        self.maxCols = safeMaxCols
        self.minRows = safeMinRows
        self.maxRows = safeMaxRows
    }

    private enum CodingKeys: String, CodingKey {
        case width
        case height
        case dividerThickness
        case cellWidth
        case cellHeight
        case chromeHeight
        case minCols
        case maxCols
        case minRows
        case maxRows
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let width = try container.decode(Double.self, forKey: .width)
        let height = try container.decode(Double.self, forKey: .height)
        let dividerThickness = try container.decodeIfPresent(Double.self, forKey: .dividerThickness) ?? 5.0
        let cellWidth = try container.decodeIfPresent(Double.self, forKey: .cellWidth) ?? 8.0
        let cellHeight = try container.decodeIfPresent(Double.self, forKey: .cellHeight) ?? 16.0
        let chromeHeight = try container.decodeIfPresent(Double.self, forKey: .chromeHeight) ?? 28.0
        let minCols = try container.decodeIfPresent(Int.self, forKey: .minCols) ?? 20
        let maxCols = try container.decodeIfPresent(Int.self, forKey: .maxCols) ?? 400
        let minRows = try container.decodeIfPresent(Int.self, forKey: .minRows) ?? 6
        let maxRows = try container.decodeIfPresent(Int.self, forKey: .maxRows) ?? 160
        self.init(
            width: width,
            height: height,
            dividerThickness: dividerThickness,
            cellWidth: cellWidth,
            cellHeight: cellHeight,
            chromeHeight: chromeHeight,
            minCols: minCols,
            maxCols: maxCols,
            minRows: minRows,
            maxRows: maxRows
        )
    }
}

public struct TerminalPaneGeometry: Identifiable, Codable, Equatable, Hashable, Sendable {
    public var id: String { paneID }
    public let paneID: String
    public let x: Double
    public let y: Double
    public let width: Double
    public let height: Double
    public let cols: Int
    public let rows: Int

    public init(
        paneID: String,
        x: Double,
        y: Double,
        width: Double,
        height: Double,
        cols: Int,
        rows: Int
    ) {
        self.paneID = paneID
        self.x = x
        self.y = y
        self.width = width
        self.height = height
        self.cols = cols
        self.rows = rows
    }
}

public struct TerminalPaneAttachmentSnapshot: Identifiable, Codable, Equatable, Hashable, Sendable {
    public var id: String { paneID }
    public let paneID: String
    public let runID: String?
    public let lastDeliveredSeq: Int
    public let lastCols: Int?
    public let lastRows: Int?

    public init(
        paneID: String,
        runID: String? = nil,
        lastDeliveredSeq: Int = 0,
        lastCols: Int? = nil,
        lastRows: Int? = nil
    ) {
        self.paneID = paneID
        self.runID = runID
        self.lastDeliveredSeq = max(0, lastDeliveredSeq)
        self.lastCols = lastCols
        self.lastRows = lastRows
    }

    private enum CodingKeys: String, CodingKey {
        case paneID
        case runID
        case lastDeliveredSeq
        case lastCols
        case lastRows
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let paneID = try container.decode(String.self, forKey: .paneID)
        let runID = try container.decodeIfPresent(String.self, forKey: .runID)
        let lastDeliveredSeq = try container.decodeIfPresent(Int.self, forKey: .lastDeliveredSeq) ?? 0
        let lastCols = try container.decodeIfPresent(Int.self, forKey: .lastCols)
        let lastRows = try container.decodeIfPresent(Int.self, forKey: .lastRows)
        self.init(
            paneID: paneID,
            runID: runID,
            lastDeliveredSeq: lastDeliveredSeq,
            lastCols: lastCols,
            lastRows: lastRows
        )
    }
}

public struct TerminalWallPresetSnapshot: Identifiable, Codable, Equatable, Hashable, Sendable {
    public var id: String { preset.id }
    public let preset: TerminalWallPreset
    public let savedViewport: TerminalWallViewportSize
    public let focusedPaneID: String?
    public let zoomedPaneID: String?
    public let attachments: [TerminalPaneAttachmentSnapshot]
    public let capturedAt: String?

    public init(
        preset: TerminalWallPreset,
        savedViewport: TerminalWallViewportSize,
        focusedPaneID: String? = nil,
        zoomedPaneID: String? = nil,
        attachments: [TerminalPaneAttachmentSnapshot] = [],
        capturedAt: String? = nil
    ) {
        self.preset = preset
        self.savedViewport = savedViewport
        self.focusedPaneID = focusedPaneID
        self.zoomedPaneID = zoomedPaneID
        self.attachments = attachments
        self.capturedAt = capturedAt
    }

    private enum CodingKeys: String, CodingKey {
        case preset
        case savedViewport
        case focusedPaneID
        case zoomedPaneID
        case attachments
        case capturedAt
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let preset = try container.decode(TerminalWallPreset.self, forKey: .preset)
        let savedViewport = try container.decode(TerminalWallViewportSize.self, forKey: .savedViewport)
        let focusedPaneID = try container.decodeIfPresent(String.self, forKey: .focusedPaneID)
        let zoomedPaneID = try container.decodeIfPresent(String.self, forKey: .zoomedPaneID)
        let attachments = try container.decodeIfPresent([TerminalPaneAttachmentSnapshot].self, forKey: .attachments) ?? []
        let capturedAt = try container.decodeIfPresent(String.self, forKey: .capturedAt)
        self.init(
            preset: preset,
            savedViewport: savedViewport,
            focusedPaneID: focusedPaneID,
            zoomedPaneID: zoomedPaneID,
            attachments: attachments,
            capturedAt: capturedAt
        )
    }
}

public struct TerminalWallResizeDelta: Identifiable, Codable, Equatable, Hashable, Sendable {
    public var id: String { paneID }
    public let paneID: String
    public let runID: String?
    public let previousCols: Int?
    public let previousRows: Int?
    public let targetCols: Int
    public let targetRows: Int

    public init(
        paneID: String,
        runID: String? = nil,
        previousCols: Int? = nil,
        previousRows: Int? = nil,
        targetCols: Int,
        targetRows: Int
    ) {
        self.paneID = paneID
        self.runID = runID
        self.previousCols = previousCols
        self.previousRows = previousRows
        self.targetCols = targetCols
        self.targetRows = targetRows
    }

    public var didChange: Bool {
        previousCols != targetCols || previousRows != targetRows
    }

    public var resizeRequest: TerminalResizeRequest? {
        guard let runID else {
            return nil
        }
        return TerminalResizeRequest(runID: runID, cols: targetCols, rows: targetRows)
    }
}

public struct TerminalWallRestorePlan: Codable, Equatable, Hashable, Sendable {
    public let presetID: String
    public let normalizedRoot: TerminalSplitNode
    public let viewport: TerminalWallViewportSize
    public let focusedPaneID: String?
    public let zoomedPaneID: String?
    public let geometries: [TerminalPaneGeometry]
    public let attachments: [TerminalPaneAttachmentSnapshot]
    public let resizeDeltas: [TerminalWallResizeDelta]
    public let replayRequests: [TerminalReplayRequest]

    public init(
        presetID: String,
        normalizedRoot: TerminalSplitNode,
        viewport: TerminalWallViewportSize,
        focusedPaneID: String? = nil,
        zoomedPaneID: String? = nil,
        geometries: [TerminalPaneGeometry],
        attachments: [TerminalPaneAttachmentSnapshot],
        resizeDeltas: [TerminalWallResizeDelta],
        replayRequests: [TerminalReplayRequest]
    ) {
        self.presetID = presetID
        self.normalizedRoot = normalizedRoot
        self.viewport = viewport
        self.focusedPaneID = focusedPaneID
        self.zoomedPaneID = zoomedPaneID
        self.geometries = geometries
        self.attachments = attachments
        self.resizeDeltas = resizeDeltas
        self.replayRequests = replayRequests
    }
}

// MARK: - GoF Composite Split Tree Operations

/// Pure immutable operations on recursive `TerminalSplitNode` layouts.
public enum TerminalWallTreeOps {
    public static let minRatio: Double = 0.15
    public static let maxRatio: Double = 0.85

    public static func allPanes(in node: TerminalSplitNode) -> [TerminalPaneSpec] {
        switch node {
        case .pane(let spec):
            return [spec]
        case .split(_, _, _, let first, let second):
            return allPanes(in: first) + allPanes(in: second)
        }
    }

    public static func split(
        node: TerminalSplitNode,
        paneID: String,
        axis: TerminalSplitAxis,
        newPane: TerminalPaneSpec,
        splitID: String = UUID().uuidString
    ) -> TerminalSplitNode {
        switch node {
        case .pane(let spec):
            guard spec.id == paneID else { return node }
            return .split(id: splitID, axis: axis, ratio: 0.5, first: .pane(spec), second: .pane(newPane))
        case .split(let id, let nodeAxis, let ratio, let first, let second):
            return .split(
                id: id,
                axis: nodeAxis,
                ratio: ratio,
                first: split(node: first, paneID: paneID, axis: axis, newPane: newPane, splitID: splitID),
                second: split(node: second, paneID: paneID, axis: axis, newPane: newPane, splitID: splitID)
            )
        }
    }

    public static func close(node: TerminalSplitNode, paneID: String) -> TerminalSplitNode? {
        switch node {
        case .pane(let spec):
            return spec.id == paneID ? nil : node
        case .split(let id, let axis, let ratio, let first, let second):
            let updatedFirst = close(node: first, paneID: paneID)
            let updatedSecond = close(node: second, paneID: paneID)
            switch (updatedFirst, updatedSecond) {
            case (.none, .none):
                return nil
            case (.some(let survivor), .none), (.none, .some(let survivor)):
                return survivor
            case (.some(let f), .some(let s)):
                return .split(id: id, axis: axis, ratio: ratio, first: f, second: s)
            }
        }
    }

    public static func resize(node: TerminalSplitNode, splitID: String, ratio: Double) -> TerminalSplitNode {
        let clamped = min(maxRatio, max(minRatio, ratio))
        switch node {
        case .pane:
            return node
        case .split(let id, let axis, let currentRatio, let first, let second):
            return .split(
                id: id,
                axis: axis,
                ratio: id == splitID ? clamped : currentRatio,
                first: resize(node: first, splitID: splitID, ratio: ratio),
                second: resize(node: second, splitID: splitID, ratio: ratio)
            )
        }
    }

    public static func renamePane(
        in root: TerminalSplitNode,
        paneID: String,
        title: String
    ) -> TerminalSplitNode {
        switch root {
        case .pane(let spec):
            guard spec.id == paneID else { return root }
            return .pane(
                TerminalPaneSpec(
                    id: spec.id,
                    title: title,
                    launchKind: spec.launchKind,
                    harnessID: spec.harnessID,
                    command: spec.command,
                    workingDirectory: spec.workingDirectory,
                    worktreePath: spec.worktreePath,
                    autoWakeEnabled: spec.autoWakeEnabled,
                    autoWakeMailbox: spec.autoWakeMailbox,
                    autoWakeMode: spec.autoWakeMode,
                    autoWakeMentionedOnly: spec.autoWakeMentionedOnly
                )
            )
        case .split(let id, let axis, let ratio, let first, let second):
            return .split(
                id: id,
                axis: axis,
                ratio: ratio,
                first: renamePane(in: first, paneID: paneID, title: title),
                second: renamePane(in: second, paneID: paneID, title: title)
            )
        }
    }

    public static func swapPanes(
        in root: TerminalSplitNode,
        firstPaneID: String,
        secondPaneID: String
    ) -> TerminalSplitNode {
        guard firstPaneID != secondPaneID else { return root }
        let panes = allPanes(in: root)
        guard let firstSpec = panes.first(where: { $0.id == firstPaneID }),
              let secondSpec = panes.first(where: { $0.id == secondPaneID }) else {
            return root
        }

        func replace(_ node: TerminalSplitNode) -> TerminalSplitNode {
            switch node {
            case .pane(let spec):
                if spec.id == firstPaneID {
                    return .pane(secondSpec)
                }
                if spec.id == secondPaneID {
                    return .pane(firstSpec)
                }
                return node
            case .split(let id, let axis, let ratio, let first, let second):
                return .split(
                    id: id,
                    axis: axis,
                    ratio: ratio,
                    first: replace(first),
                    second: replace(second)
                )
            }
        }

        return replace(root)
    }

    public static func detectGridPreset(in root: TerminalSplitNode) -> TerminalGridPreset? {
        func isSinglePane(_ node: TerminalSplitNode) -> Bool {
            if case .pane = node { return true }
            return false
        }

        func isTwoPaneSplit(_ node: TerminalSplitNode, axis expectedAxis: TerminalSplitAxis) -> Bool {
            guard case .split(_, let axis, _, let first, let second) = node else { return false }
            return axis == expectedAxis && isSinglePane(first) && isSinglePane(second)
        }

        func isThreePaneRow(_ node: TerminalSplitNode, axis expectedAxis: TerminalSplitAxis) -> Bool {
            guard case .split(_, let axis, _, let first, let second) = node, axis == expectedAxis else {
                return false
            }
            let leftThenPair = isSinglePane(first) && isTwoPaneSplit(second, axis: expectedAxis)
            let pairThenRight = isTwoPaneSplit(first, axis: expectedAxis) && isSinglePane(second)
            return leftThenPair || pairThenRight
        }

        switch root {
        case .pane:
            return .oneByOne
        case .split(_, let axis, _, let first, let second):
            if isSinglePane(first) && isSinglePane(second) {
                return axis == .horizontal ? .twoByOne : .oneByTwo
            }
            if axis == .vertical {
                if isTwoPaneSplit(first, axis: .horizontal) && isTwoPaneSplit(second, axis: .horizontal) {
                    return .twoByTwo
                }
                if isThreePaneRow(first, axis: .horizontal) && isThreePaneRow(second, axis: .horizontal) {
                    return .threeByTwo
                }
            } else {
                if isTwoPaneSplit(first, axis: .vertical) && isTwoPaneSplit(second, axis: .vertical) {
                    return .twoByTwo
                }
                if (isTwoPaneSplit(first, axis: .vertical) && isTwoPaneColumns(second))
                    || (isTwoPaneColumns(first) && isTwoPaneSplit(second, axis: .vertical)) {
                    return .threeByTwo
                }
            }
            return nil
        }
    }

    private static func isTwoPaneColumns(_ node: TerminalSplitNode) -> Bool {
        guard case .split(_, let axis, _, let first, let second) = node, axis == .horizontal else {
            return false
        }
        guard case .split(_, .vertical, _, .pane, .pane) = first,
              case .split(_, .vertical, _, .pane, .pane) = second else {
            return false
        }
        return true
    }

    public static func focusNeighbor(
        from focusedPaneID: String,
        direction: TerminalFocusDirection,
        geometries: [TerminalPaneGeometry]
    ) -> String? {
        guard let source = geometries.first(where: { $0.paneID == focusedPaneID }) else {
            return nil
        }

        struct ScoredCandidate {
            let paneID: String
            let hasPerpendicularOverlap: Bool
            let primaryDistance: Double
            let overlapSpan: Double
            let perpendicularGap: Double
            let perpendicularCenterOffset: Double
            let minY: Double
            let minX: Double
        }

        let sourceMinX = source.x
        let sourceMaxX = source.x + source.width
        let sourceMidX = source.x + source.width * 0.5
        let sourceMinY = source.y
        let sourceMaxY = source.y + source.height
        let sourceMidY = source.y + source.height * 0.5
        let edgeTolerance = 0.5
        let overlapEpsilon = 1e-4
        let distanceTolerance = 1e-3

        var candidates: [ScoredCandidate] = []

        for candidate in geometries where candidate.paneID != focusedPaneID {
            let candMinX = candidate.x
            let candMaxX = candidate.x + candidate.width
            let candMidX = candidate.x + candidate.width * 0.5
            let candMinY = candidate.y
            let candMaxY = candidate.y + candidate.height
            let candMidY = candidate.y + candidate.height * 0.5

            let primaryDistance: Double
            let overlapSpan: Double
            let perpendicularGap: Double
            let perpendicularCenterOffset: Double

            switch direction {
            case .left:
                guard candMaxX <= sourceMinX + edgeTolerance && candMidX < sourceMidX else { continue }
                primaryDistance = max(0, sourceMinX - candMaxX)
                overlapSpan = max(0, min(sourceMaxY, candMaxY) - max(sourceMinY, candMinY))
                perpendicularGap = max(0, max(sourceMinY, candMinY) - min(sourceMaxY, candMaxY))
                perpendicularCenterOffset = abs(sourceMidY - candMidY)

            case .right:
                guard candMinX >= sourceMaxX - edgeTolerance && candMidX > sourceMidX else { continue }
                primaryDistance = max(0, candMinX - sourceMaxX)
                overlapSpan = max(0, min(sourceMaxY, candMaxY) - max(sourceMinY, candMinY))
                perpendicularGap = max(0, max(sourceMinY, candMinY) - min(sourceMaxY, candMaxY))
                perpendicularCenterOffset = abs(sourceMidY - candMidY)

            case .up:
                guard candMaxY <= sourceMinY + edgeTolerance && candMidY < sourceMidY else { continue }
                primaryDistance = max(0, sourceMinY - candMaxY)
                overlapSpan = max(0, min(sourceMaxX, candMaxX) - max(sourceMinX, candMinX))
                perpendicularGap = max(0, max(sourceMinX, candMinX) - min(sourceMaxX, candMaxX))
                perpendicularCenterOffset = abs(sourceMidX - candMidX)

            case .down:
                guard candMinY >= sourceMaxY - edgeTolerance && candMidY > sourceMidY else { continue }
                primaryDistance = max(0, candMinY - sourceMaxY)
                overlapSpan = max(0, min(sourceMaxX, candMaxX) - max(sourceMinX, candMinX))
                perpendicularGap = max(0, max(sourceMinX, candMinX) - min(sourceMaxX, candMaxX))
                perpendicularCenterOffset = abs(sourceMidX - candMidX)
            }

            candidates.append(
                ScoredCandidate(
                    paneID: candidate.paneID,
                    hasPerpendicularOverlap: overlapSpan > overlapEpsilon,
                    primaryDistance: primaryDistance,
                    overlapSpan: overlapSpan,
                    perpendicularGap: perpendicularGap,
                    perpendicularCenterOffset: perpendicularCenterOffset,
                    minY: candMinY,
                    minX: candMinX
                )
            )
        }

        let best = candidates.min { a, b in
            if a.hasPerpendicularOverlap != b.hasPerpendicularOverlap {
                return a.hasPerpendicularOverlap && !b.hasPerpendicularOverlap
            }
            if abs(a.primaryDistance - b.primaryDistance) > distanceTolerance {
                return a.primaryDistance < b.primaryDistance
            }
            if a.hasPerpendicularOverlap {
                if abs(a.overlapSpan - b.overlapSpan) > distanceTolerance {
                    return a.overlapSpan > b.overlapSpan
                }
                if abs(a.perpendicularCenterOffset - b.perpendicularCenterOffset) > distanceTolerance {
                    return a.perpendicularCenterOffset < b.perpendicularCenterOffset
                }
            } else {
                if abs(a.perpendicularGap - b.perpendicularGap) > distanceTolerance {
                    return a.perpendicularGap < b.perpendicularGap
                }
                if abs(a.perpendicularCenterOffset - b.perpendicularCenterOffset) > distanceTolerance {
                    return a.perpendicularCenterOffset < b.perpendicularCenterOffset
                }
            }
            if abs(a.minY - b.minY) > distanceTolerance {
                return a.minY < b.minY
            }
            return a.minX < b.minX
        }

        return best?.paneID
    }

    public static func buildGrid(
        _ preset: TerminalGridPreset,
        workingDirectory: String,
        worktreePath: String? = nil
    ) -> TerminalSplitNode {
        func pane(_ index: Int) -> TerminalSplitNode {
            .pane(TerminalPaneSpec(
                id: "pane-\(index)",
                title: "Shell \(index)",
                launchKind: .shell,
                workingDirectory: workingDirectory,
                worktreePath: worktreePath
            ))
        }

        switch preset {
        case .oneByOne:
            return pane(1)
        case .twoByOne:
            return .split(id: "grid-h-1", axis: .horizontal, ratio: 0.5, first: pane(1), second: pane(2))
        case .oneByTwo:
            return .split(id: "grid-v-1", axis: .vertical, ratio: 0.5, first: pane(1), second: pane(2))
        case .twoByTwo:
            let topRow = TerminalSplitNode.split(id: "grid-top", axis: .horizontal, ratio: 0.5, first: pane(1), second: pane(2))
            let bottomRow = TerminalSplitNode.split(id: "grid-bottom", axis: .horizontal, ratio: 0.5, first: pane(3), second: pane(4))
            return .split(id: "grid-2x2", axis: .vertical, ratio: 0.5, first: topRow, second: bottomRow)
        case .threeByTwo:
            let topRight = TerminalSplitNode.split(id: "grid-top-r", axis: .horizontal, ratio: 0.5, first: pane(2), second: pane(3))
            let topRow = TerminalSplitNode.split(id: "grid-top", axis: .horizontal, ratio: 0.333, first: pane(1), second: topRight)
            let bottomRight = TerminalSplitNode.split(id: "grid-bot-r", axis: .horizontal, ratio: 0.5, first: pane(5), second: pane(6))
            let bottomRow = TerminalSplitNode.split(id: "grid-bottom", axis: .horizontal, ratio: 0.333, first: pane(4), second: bottomRight)
            return .split(id: "grid-3x2", axis: .vertical, ratio: 0.5, first: topRow, second: bottomRow)
        }
    }

    public static func normalizeRatios(in node: TerminalSplitNode) -> TerminalSplitNode {
        switch node {
        case .pane:
            return node
        case .split(let id, let axis, let ratio, let first, let second):
            let safeRatio = ratio.isFinite ? min(maxRatio, max(minRatio, ratio)) : 0.5
            return .split(
                id: id,
                axis: axis,
                ratio: safeRatio,
                first: normalizeRatios(in: first),
                second: normalizeRatios(in: second)
            )
        }
    }

    public static func computeLayout(
        node: TerminalSplitNode,
        viewport: TerminalWallViewportSize
    ) -> [TerminalPaneGeometry] {
        computeLayoutRecursive(
            node: node,
            x: 0,
            y: 0,
            width: viewport.width,
            height: viewport.height,
            viewport: viewport
        )
    }

    private static func computeLayoutRecursive(
        node: TerminalSplitNode,
        x: Double,
        y: Double,
        width: Double,
        height: Double,
        viewport: TerminalWallViewportSize
    ) -> [TerminalPaneGeometry] {
        switch node {
        case .pane(let spec):
            let safeWidth = max(0, width)
            let safeHeight = max(0, height)
            let contentHeight = max(0, safeHeight - viewport.chromeHeight)

            let rawCols = (safeWidth / viewport.cellWidth).rounded(.down)
            let clampedColsDouble = rawCols.isFinite
                ? min(Double(viewport.maxCols), max(Double(viewport.minCols), rawCols))
                : Double(viewport.maxCols)

            let rawRows = (contentHeight / viewport.cellHeight).rounded(.down)
            let clampedRowsDouble = rawRows.isFinite
                ? min(Double(viewport.maxRows), max(Double(viewport.minRows), rawRows))
                : Double(viewport.maxRows)

            return [
                TerminalPaneGeometry(
                    paneID: spec.id,
                    x: x,
                    y: y,
                    width: safeWidth,
                    height: safeHeight,
                    cols: Int(clampedColsDouble),
                    rows: Int(clampedRowsDouble)
                )
            ]

        case .split(_, let axis, let ratio, let first, let second):
            let safeRatio = ratio.isFinite ? min(maxRatio, max(minRatio, ratio)) : 0.5
            switch axis {
            case .horizontal:
                let effectiveDivider = min(viewport.dividerThickness, max(0, width))
                let usableWidth = max(0, width - effectiveDivider)
                let firstWidth = usableWidth * safeRatio
                let secondWidth = max(0, usableWidth - firstWidth)
                return computeLayoutRecursive(
                    node: first,
                    x: x,
                    y: y,
                    width: firstWidth,
                    height: height,
                    viewport: viewport
                ) + computeLayoutRecursive(
                    node: second,
                    x: x + firstWidth + effectiveDivider,
                    y: y,
                    width: secondWidth,
                    height: height,
                    viewport: viewport
                )

            case .vertical:
                let effectiveDivider = min(viewport.dividerThickness, max(0, height))
                let usableHeight = max(0, height - effectiveDivider)
                let firstHeight = usableHeight * safeRatio
                let secondHeight = max(0, usableHeight - firstHeight)
                return computeLayoutRecursive(
                    node: first,
                    x: x,
                    y: y,
                    width: width,
                    height: firstHeight,
                    viewport: viewport
                ) + computeLayoutRecursive(
                    node: second,
                    x: x,
                    y: y + firstHeight + effectiveDivider,
                    width: width,
                    height: secondHeight,
                    viewport: viewport
                )
            }
        }
    }

    public static func planRestore(
        snapshot: TerminalWallPresetSnapshot,
        into viewport: TerminalWallViewportSize
    ) -> TerminalWallRestorePlan {
        let normalizedRoot = normalizeRatios(in: snapshot.preset.root)
        let geometries = computeLayout(node: normalizedRoot, viewport: viewport)
        let savedGeometries = computeLayout(node: normalizedRoot, viewport: snapshot.savedViewport)
        var savedGeometryByPaneID: [String: TerminalPaneGeometry] = [:]
        for savedGeo in savedGeometries {
            savedGeometryByPaneID[savedGeo.paneID] = savedGeo
        }

        let validPaneIDs = Set(geometries.map(\.paneID))
        let resolvedFocusedPaneID: String?
        if let focused = snapshot.focusedPaneID, validPaneIDs.contains(focused) {
            resolvedFocusedPaneID = focused
        } else {
            resolvedFocusedPaneID = geometries.first?.paneID
        }

        let resolvedZoomedPaneID: String?
        if let zoomed = snapshot.zoomedPaneID, validPaneIDs.contains(zoomed) {
            resolvedZoomedPaneID = zoomed
        } else {
            resolvedZoomedPaneID = nil
        }

        var attachmentByPaneID: [String: TerminalPaneAttachmentSnapshot] = [:]
        for attachment in snapshot.attachments where validPaneIDs.contains(attachment.paneID) {
            attachmentByPaneID[attachment.paneID] = attachment
        }

        var resolvedAttachments: [TerminalPaneAttachmentSnapshot] = []
        var resizeDeltas: [TerminalWallResizeDelta] = []
        var replayRequests: [TerminalReplayRequest] = []

        for geometry in geometries {
            let attachment = attachmentByPaneID[geometry.paneID]
            if let attachment {
                resolvedAttachments.append(attachment)
            }

            let previousCols = attachment?.lastCols ?? savedGeometryByPaneID[geometry.paneID]?.cols
            let previousRows = attachment?.lastRows ?? savedGeometryByPaneID[geometry.paneID]?.rows
            if previousCols != geometry.cols || previousRows != geometry.rows {
                resizeDeltas.append(
                    TerminalWallResizeDelta(
                        paneID: geometry.paneID,
                        runID: attachment?.runID,
                        previousCols: previousCols,
                        previousRows: previousRows,
                        targetCols: geometry.cols,
                        targetRows: geometry.rows
                    )
                )
            }

            if let runID = attachment?.runID {
                replayRequests.append(
                    TerminalReplayRequest(
                        runID: runID,
                        afterSeq: attachment?.lastDeliveredSeq ?? 0
                    )
                )
            }
        }

        return TerminalWallRestorePlan(
            presetID: snapshot.preset.id,
            normalizedRoot: normalizedRoot,
            viewport: viewport,
            focusedPaneID: resolvedFocusedPaneID,
            zoomedPaneID: resolvedZoomedPaneID,
            geometries: geometries,
            attachments: resolvedAttachments,
            resizeDeltas: resizeDeltas,
            replayRequests: replayRequests
        )
    }
}

// MARK: - Fail-Open Singleton Port (@helms-ai/terminal-wall-layout@1)

/// Fail-open singleton port over `@helms-ai/terminal-wall-layout@1`.
public struct TerminalWallLayoutPort: Sendable {
    public static let contract = "@helms-ai/terminal-wall-layout@1"
    public static let defaultRange = "^1.0.0"

    private struct PresetsWire: Decodable {
        let presets: [TerminalWallPreset]
    }

    private struct DeleteResultWire: Decodable {
        let deleted: Bool
        let id: String
    }

    private struct CloseResultWire: Decodable {
        let remaining: TerminalSplitNode
    }

    private struct ActiveLayoutLoadWire: Decodable {
        let layout: TerminalWallActiveLayout?

        private enum CodingKeys: String, CodingKey {
            case layout
        }

        init(from decoder: Decoder) throws {
            if let single = try? decoder.singleValueContainer(), single.decodeNil() {
                self.layout = nil
                return
            }
            let container = try decoder.container(keyedBy: CodingKeys.self)
            if container.contains(.layout) {
                self.layout = try container.decodeIfPresent(TerminalWallActiveLayout.self, forKey: .layout)
            } else {
                self.layout = try TerminalWallActiveLayout(from: decoder)
            }
        }
    }

    private struct ClearActiveLayoutWire: Decodable {
        let cleared: Bool
    }

    private let container: SpiContainer
    private let injectedProviders: [SpiProviderDescriptor]?
    private let explicitProvider: String?
    private let range: String

    public init(
        container: SpiContainer,
        injectedProviders: [SpiProviderDescriptor]? = nil,
        explicitProvider: String? = nil,
        range: String = TerminalWallLayoutPort.defaultRange
    ) {
        self.container = container
        self.injectedProviders = injectedProviders
        self.explicitProvider = explicitProvider
        self.range = range
    }

    public func activePlan(requiredFeatures: [String] = []) -> SpiSelectionPlan {
        SpiContractPlanHelper.resolve(
            contract: Self.contract,
            cardinality: "singleton",
            range: range,
            requiredFeatures: requiredFeatures,
            container: container,
            injectedProviders: injectedProviders,
            explicitProvider: explicitProvider
        )
    }

    /// Resolve a role once so a higher priority provider with partial features cannot
    /// read a catalog or layout whose writes belong to a different installation.
    public func pinned(requiring features: [String]) -> TerminalWallLayoutPort? {
        guard !features.isEmpty,
              let provider = activePlan(requiredFeatures: features).selected.first else { return nil }
        return TerminalWallLayoutPort(
            container: container, injectedProviders: [provider], explicitProvider: provider.id, range: range
        )
    }

    public func listPresets(projectID: String? = nil) -> [TerminalWallPreset] {
        let plan = activePlan(requiredFeatures: ["listPresets"])
        var params: [String: SpiJsonValue] = [:]
        if let projectID { params["projectID"] = .string(projectID) }
        if let result: PresetsWire = try? SpiContractPlanHelper.invokeSingleton(
            plan: plan,
            container: container,
            op: "listPresets",
            params: params
        ) {
            return result.presets
        }
        return [
            TerminalWallPreset(
                id: "builtin-single",
                name: "Single Shell (1x1)",
                projectID: projectID,
                gridPreset: .oneByOne,
                root: TerminalWallTreeOps.buildGrid(.oneByOne, workingDirectory: "~")
            )
        ]
    }

    public func savePreset(_ preset: TerminalWallPreset) throws -> TerminalWallPreset {
        let plan = activePlan(requiredFeatures: ["savePreset"])
        let params = try SpiContractPlanHelper.encodeParams(preset)
        guard let result: TerminalWallPreset = try SpiContractPlanHelper.invokeSingleton(
            plan: plan,
            container: container,
            op: "savePreset",
            params: params
        ) else {
            throw SpiProviderError(code: "UNAVAILABLE", message: "Preset storage is unavailable.")
        }
        return result
    }

    public func deletePreset(id: String) throws -> Bool {
        let plan = activePlan(requiredFeatures: ["deletePreset"])
        guard let result: DeleteResultWire = try SpiContractPlanHelper.invokeSingleton(
            plan: plan,
            container: container,
            op: "deletePreset",
            params: ["id": .string(id)]
        ) else {
            return false
        }
        return result.deleted
    }

    public func applyGridPreset(
        _ preset: TerminalGridPreset,
        workingDirectory: String,
        worktreePath: String? = nil
    ) -> TerminalSplitNode {
        proposeApplyGridPreset(preset, workingDirectory: workingDirectory, worktreePath: worktreePath)
            ?? TerminalWallTreeOps.buildGrid(preset, workingDirectory: workingDirectory, worktreePath: worktreePath)
    }

    /// Use for host-authorized mutations. An unavailable provider has no implicit local substitute.
    public func proposeApplyGridPreset(
        _ preset: TerminalGridPreset,
        workingDirectory: String,
        worktreePath: String? = nil
    ) -> TerminalSplitNode? {
        let plan = activePlan(requiredFeatures: ["applyGridPreset"])
        var params: [String: SpiJsonValue] = [
            "gridPreset": .string(preset.rawValue),
            "workingDirectory": .string(workingDirectory)
        ]
        if let worktreePath {
            params["worktreePath"] = .string(worktreePath)
        }
        if let result: TerminalSplitNode = try? SpiContractPlanHelper.invokeSingleton(
            plan: plan,
            container: container,
            op: "applyGridPreset",
            params: params
        ) {
            return result
        }
        return nil
    }

    public func splitPane(
        in root: TerminalSplitNode,
        paneID: String,
        axis: TerminalSplitAxis,
        newPane: TerminalPaneSpec,
        splitID: String = UUID().uuidString
    ) -> TerminalSplitNode {
        proposeSplitPane(in: root, paneID: paneID, axis: axis, newPane: newPane, splitID: splitID)
            ?? TerminalWallTreeOps.split(node: root, paneID: paneID, axis: axis, newPane: newPane, splitID: splitID)
    }

    /// Use for host-authorized mutations. An unavailable provider has no implicit local substitute.
    public func proposeSplitPane(
        in root: TerminalSplitNode,
        paneID: String,
        axis: TerminalSplitAxis,
        newPane: TerminalPaneSpec,
        splitID: String = UUID().uuidString
    ) -> TerminalSplitNode? {
        let plan = activePlan(requiredFeatures: ["splitPane"])
        if let rootJSON = try? SpiJsonValue.fromEncodable(root),
           let paneJSON = try? SpiJsonValue.fromEncodable(newPane),
           let result: TerminalSplitNode = try? SpiContractPlanHelper.invokeSingleton(
            plan: plan,
            container: container,
            op: "splitPane",
            params: [
                "root": rootJSON,
                "paneID": .string(paneID),
                "axis": .string(axis.rawValue),
                "newPane": paneJSON,
                "splitID": .string(splitID)
            ]
           ) {
            return result
        }
        return nil
    }

    public func closePane(in root: TerminalSplitNode, paneID: String) -> TerminalSplitNode? {
        let plan = activePlan(requiredFeatures: ["closePane"])
        if let rootJSON = try? SpiJsonValue.fromEncodable(root),
           let result: CloseResultWire = try? SpiContractPlanHelper.invokeSingleton(
            plan: plan,
            container: container,
            op: "closePane",
            params: ["root": rootJSON, "paneID": .string(paneID)]
           ) {
            return result.remaining
        }
        guard plan.selected.isEmpty, explicitProvider == nil, plan.directive != "none" else { return nil }
        return TerminalWallTreeOps.close(node: root, paneID: paneID)
    }

    public func loadActiveLayout(projectID: String) -> TerminalWallActiveLayout? {
        let plan = activePlan(requiredFeatures: ["loadActiveLayout"])
        if let result: ActiveLayoutLoadWire = try? SpiContractPlanHelper.invokeSingleton(
            plan: plan,
            container: container,
            op: "loadActiveLayout",
            params: ["projectID": .string(projectID)]
        ) {
            return result.layout
        }
        return nil
    }

    public func saveActiveLayout(
        _ layout: TerminalWallActiveLayout,
        projectID: String
    ) throws -> TerminalWallActiveLayout {
        let plan = activePlan(requiredFeatures: ["saveActiveLayout"])
        let normalized = TerminalWallActiveLayout(
            projectID: projectID,
            tabs: layout.tabs,
            activeTabID: layout.activeTabID,
            updatedAt: layout.updatedAt
        )
        var params = try SpiContractPlanHelper.encodeParams(normalized)
        params["projectID"] = .string(projectID)
        guard let result: TerminalWallActiveLayout = try SpiContractPlanHelper.invokeSingleton(
            plan: plan,
            container: container,
            op: "saveActiveLayout",
            params: params
        ) else {
            throw SpiProviderError(code: "UNAVAILABLE", message: "Active layout storage is unavailable.")
        }
        return result
    }

    public func clearActiveLayout(projectID: String) throws -> Bool {
        let plan = activePlan(requiredFeatures: ["clearActiveLayout"])
        guard let result: ClearActiveLayoutWire = try SpiContractPlanHelper.invokeSingleton(
            plan: plan,
            container: container,
            op: "clearActiveLayout",
            params: ["projectID": .string(projectID)]
        ) else {
            return false
        }
        return result.cleared
    }
}
