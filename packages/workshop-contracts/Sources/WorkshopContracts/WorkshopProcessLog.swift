import Foundation

/// Origin category for a Workshop-managed background or interactive process run.
public enum WorkshopProcessOrigin: String, Codable, Equatable, Hashable, CaseIterable, Sendable {
    case shell
    case harness
    case build
    case test
    case plugin
    case sandbox
    case remote

    public var displayName: String {
        switch self {
        case .shell: "Shell"
        case .harness: "Harness"
        case .build: "Build"
        case .test: "Test"
        case .plugin: "Plugin"
        case .sandbox: "Sandbox"
        case .remote: "Remote"
        }
    }
}

/// Logical stream channel on a Workshop-managed process byte stream.
public enum WorkshopProcessChannel: String, Codable, Equatable, Hashable, CaseIterable, Sendable {
    case stdout
    case stderr
    case ptyCombined
    case control
}

/// A terminal run belongs to a single project and worktree. Its provider run ID is local to this scope.
public struct WorkshopProcessScope: Codable, Equatable, Hashable, Sendable {
    public let projectID: String
    public let worktreePath: String?

    public init(projectID: String, worktreePath: String? = nil) {
        self.projectID = projectID
        self.worktreePath = worktreePath
    }
}

/// Lifecycle state of one Workshop-managed process run.
public enum WorkshopProcessLifecycle: String, Codable, Equatable, Hashable, CaseIterable, Sendable {
    case starting
    case running
    case exited
    case cancelled
    case failed

    public var isFinished: Bool {
        switch self {
        case .starting, .running:
            return false
        case .exited, .cancelled, .failed:
            return true
        }
    }
}

/// Immutable descriptor for one run surfaced in Workshop's Processes registry.
public struct WorkshopProcessRunDescriptor: Identifiable, Codable, Equatable, Hashable, Sendable {
    public var id: String { runID }
    public let runID: String
    public let origin: WorkshopProcessOrigin
    public let initiatingSurface: String
    public let pluginID: String?
    public let revision: Int
    public let command: String
    public let lifecycle: WorkshopProcessLifecycle
    public let exitCode: Int?
    public let startedAt: String
    public let finishedAt: String?
    public let scope: WorkshopProcessScope?
    public let sourceRevision: String?

    public init(
        runID: String,
        origin: WorkshopProcessOrigin,
        initiatingSurface: String,
        pluginID: String? = nil,
        revision: Int,
        command: String,
        lifecycle: WorkshopProcessLifecycle,
        exitCode: Int? = nil,
        startedAt: String,
        finishedAt: String? = nil,
        scope: WorkshopProcessScope? = nil,
        sourceRevision: String? = nil
    ) {
        self.runID = runID
        self.origin = origin
        self.initiatingSurface = initiatingSurface
        self.pluginID = pluginID
        self.revision = revision
        self.command = command
        self.lifecycle = lifecycle
        self.exitCode = exitCode
        self.startedAt = startedAt
        self.finishedAt = finishedAt
        self.scope = scope
        self.sourceRevision = sourceRevision
    }
}

/// Single ordered byte frame belonging to a Workshop-managed process run.
public struct WorkshopProcessByteFrame: Identifiable, Codable, Equatable, Hashable, Sendable {
    public var id: String { "\(runID)#\(seq)" }
    public let runID: String
    public let seq: Int
    public let channel: WorkshopProcessChannel
    public let dataBase64: String
    public let timestamp: String

    public init(
        runID: String,
        seq: Int,
        channel: WorkshopProcessChannel,
        dataBase64: String,
        timestamp: String
    ) {
        self.runID = runID
        self.seq = seq
        self.channel = channel
        self.dataBase64 = dataBase64
        self.timestamp = timestamp
    }

    public var decodedData: Data? {
        Data(base64Encoded: dataBase64)
    }
}

/// Read-only replay slice of a Workshop process run after an exclusive sequence cursor.
public struct WorkshopProcessReplayBatch: Codable, Equatable, Sendable {
    public let run: WorkshopProcessRunDescriptor
    public let frames: [WorkshopProcessByteFrame]
    public let latestSeq: Int

    public init(run: WorkshopProcessRunDescriptor, frames: [WorkshopProcessByteFrame], latestSeq: Int) {
        self.run = run
        self.frames = frames
        self.latestSeq = latestSeq
    }
}

/// Trigger that initiated an automatic plugin maintenance sweep.
public enum WorkshopPluginMaintenanceTrigger: String, Codable, Equatable, Hashable, CaseIterable, Sendable {
    case startup
    case pluginDisable = "plugin_disable"
    case pluginUninstall = "plugin_uninstall"
}

/// Outcome recorded inside a structured plugin maintenance log entry.
public enum WorkshopPluginMaintenanceOutcome: String, Codable, Equatable, Hashable, CaseIterable, Sendable {
    case completed
    case completedWithWarnings = "completed_with_warnings"
    case simulated
    case failed
}

/// Structured NDJSON event emitted into the Processes byte stream by plugin lifecycle maintenance.
public struct WorkshopPluginMaintenanceRecord: Codable, Equatable, Hashable, Sendable {
    public let schemaVersion: Int
    public let trigger: WorkshopPluginMaintenanceTrigger
    public let action: String
    public let pluginID: String?
    public let outcome: WorkshopPluginMaintenanceOutcome
    public let removedConfigPluginIDs: [String]
    public let removedCachePluginIDs: [String]
    public let removedStateKeys: [String]
    public let removedSpiProviderIDs: [String]
    public let detail: String
    public let timestamp: String

    public init(
        schemaVersion: Int = 1,
        trigger: WorkshopPluginMaintenanceTrigger,
        action: String,
        pluginID: String? = nil,
        outcome: WorkshopPluginMaintenanceOutcome,
        removedConfigPluginIDs: [String] = [],
        removedCachePluginIDs: [String] = [],
        removedStateKeys: [String] = [],
        removedSpiProviderIDs: [String] = [],
        detail: String,
        timestamp: String
    ) {
        self.schemaVersion = schemaVersion
        self.trigger = trigger
        self.action = action
        self.pluginID = pluginID
        self.outcome = outcome
        self.removedConfigPluginIDs = removedConfigPluginIDs
        self.removedCachePluginIDs = removedCachePluginIDs
        self.removedStateKeys = removedStateKeys
        self.removedSpiProviderIDs = removedSpiProviderIDs
        self.detail = detail
        self.timestamp = timestamp
    }

    public func formattedSummary() -> String {
        let scope = pluginID ?? trigger.rawValue
        var summary = "[\(action)] \(scope) · \(outcome.rawValue)"
        if !detail.isEmpty {
            summary += " — \(detail)"
        }
        return summary
    }
}

/// One decoded output line derived from a process byte stream for formatted Processes display.
public struct WorkshopProcessDecodedLine: Identifiable, Equatable, Hashable, Sendable {
    public let number: Int
    public let channel: WorkshopProcessChannel
    public let text: String
    public let isStructuredRecord: Bool

    public var id: Int { number }

    public init(
        number: Int,
        channel: WorkshopProcessChannel,
        text: String,
        isStructuredRecord: Bool
    ) {
        self.number = number
        self.channel = channel
        self.text = text
        self.isStructuredRecord = isStructuredRecord
    }
}
