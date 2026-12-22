import Foundation

/// The host program that connects a terminal to a workload. The host runs it through `@helms-ai/terminal-process@1`.
public struct SandboxTerminalLaunch: Codable, Equatable, Hashable, Sendable {
    public let command: String
    public let args: [String]
    public let workingDirectory: String

    public init(command: String, args: [String], workingDirectory: String) {
        self.command = command
        self.args = args
        self.workingDirectory = workingDirectory
    }

    public func spawnRequest(for machine: SandboxMachine, paneID: String, cols: Int, rows: Int) -> TerminalRunSpawnRequest {
        TerminalRunSpawnRequest(
            projectID: machine.scope.projectID, paneID: paneID, worktreePath: machine.scope.worktreePath,
            revision: machine.scope.revision, command: command, args: args, workingDirectory: workingDirectory,
            cols: cols, rows: rows
        )
    }
}

public struct SandboxLogLine: Codable, Equatable, Hashable, Sendable {
    public let sequence: Int
    public let workloadID: String
    public let channel: TerminalProcessChannel
    public let text: String

    public init(sequence: Int, workloadID: String, channel: TerminalProcessChannel, text: String) {
        self.sequence = sequence
        self.workloadID = workloadID
        self.channel = channel
        self.text = text
    }
}

public struct SandboxLogBatch: Codable, Equatable, Sendable {
    public let lines: [SandboxLogLine]
    /// Lines before this sequence are gone. Show the gap.
    public let droppedBefore: Int?

    public init(lines: [SandboxLogLine], droppedBefore: Int? = nil) {
        self.lines = lines
        self.droppedBefore = droppedBefore
    }
}

/// Fail-closed port over `@helms-ai/sandbox-attach@1`. Requests go to the provider that started the sandbox.
public struct SandboxAttachPort: Sendable {
    public static let contract = "@helms-ai/sandbox-attach@1"
    public static let defaultRange = "^1.0.0"

    private struct TerminalWire: Encodable { let context: SandboxRequestContext; let machineID: String; let generation: Int; let workloadID: String }
    private struct LogsWire: Encodable { let context: SandboxRequestContext; let machineID: String; let generation: Int; let after: Int }

    private let client: SandboxProviderClient

    public init(
        container: SpiContainer, injectedProviders: [SpiProviderDescriptor]? = nil, explicitProvider: String? = nil,
        range: String = SandboxAttachPort.defaultRange
    ) {
        client = SandboxProviderClient(
            contract: Self.contract, container: container, injectedProviders: injectedProviders,
            explicitProvider: explicitProvider, range: range
        )
    }

    public func terminal(
        for machine: SandboxMachine, workloadID: String, _ context: SandboxRequestContext
    ) throws -> SandboxTerminalLaunch {
        let provider = try client.requireInstalled(machine.providerID)
        guard machine.state.isRunning, let workload = machine.workloads.first(where: { $0.id == workloadID }),
              workload.state.isRunning, workload.interfaces.contains(.terminal) else {
            throw SpiProviderError(code: "UNSUPPORTED", message: "This part of the sandbox has no terminal now.")
        }
        let launch: SandboxTerminalLaunch = try client.invoke(
            "terminal", on: provider, context,
            TerminalWire(context: context, machineID: machine.id, generation: machine.generation, workloadID: workloadID)
        )
        // A bare name would be looked up on PATH and could run another program.
        guard launch.command.hasPrefix("/"), launch.workingDirectory.hasPrefix("/") else {
            throw client.invalidResponse("terminal")
        }
        return launch
    }

    public func logs(for machine: SandboxMachine, after sequence: Int, _ context: SandboxRequestContext) throws -> SandboxLogBatch {
        let provider = try client.requireInstalled(machine.providerID)
        let batch: SandboxLogBatch = try client.invoke(
            "logs", on: provider, context,
            LogsWire(context: context, machineID: machine.id, generation: machine.generation, after: sequence)
        )
        var last = sequence
        for line in batch.lines {
            guard line.sequence > last else { throw client.invalidResponse("logs") }
            last = line.sequence
        }
        return batch
    }
}
