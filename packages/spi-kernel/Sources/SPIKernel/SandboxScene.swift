import Foundation

/// `@helms-ai/sandbox-scene@1`: what any view of the sandboxes draws. It names no color, position or framework.
///
/// Equal scenes need no new frame. Measurements and time left travel separately because they change every second.
public struct SandboxScene: Codable, Equatable, Hashable, Sendable {
    public static let contract = "@helms-ai/sandbox-scene@1"

    /// Two providers can use the same machine ID.
    public struct Key: Codable, Equatable, Hashable, Sendable {
        public let providerID: String
        public let machineID: String

        public init(providerID: String, machineID: String) {
            self.providerID = providerID
            self.machineID = machineID
        }
    }

    public struct Part: Codable, Equatable, Hashable, Identifiable, Sendable {
        public let id: String
        public let name: String
        public let state: SandboxState
        public let hasLocalLink: Bool

        public init(id: String, name: String, state: SandboxState, hasLocalLink: Bool) {
            self.id = id
            self.name = name
            self.state = state
            self.hasLocalLink = hasLocalLink
        }
    }

    public struct Link: Codable, Equatable, Hashable, Sendable {
        public let from: String
        public let to: String

        public init(from: String, to: String) {
            self.from = from
            self.to = to
        }
    }

    public struct Machine: Codable, Equatable, Hashable, Identifiable, Sendable {
        public let key: Key
        public let name: String
        public let branch: String?
        public let state: SandboxState
        public let confinement: SandboxConfinement
        public let parts: [Part]
        public let links: [Link]
        public let issue: SandboxIssue?
        public var id: Key { key }

        public init(
            key: Key, name: String, branch: String? = nil, state: SandboxState, confinement: SandboxConfinement, parts: [Part],
            links: [Link], issue: SandboxIssue? = nil
        ) {
            self.key = key
            self.name = name
            self.branch = branch
            self.state = state
            self.confinement = confinement
            self.parts = parts
            self.links = links
            self.issue = issue
        }
    }

    public struct Group: Codable, Equatable, Hashable, Identifiable, Sendable {
        public let projectID: String
        /// What people call the project.
        public let name: String
        public let machines: [Machine]
        public var id: String { projectID }

        public init(projectID: String, name: String, machines: [Machine]) {
            self.projectID = projectID
            self.name = name
            self.machines = machines
        }
    }

    public let groups: [Group]

    public init(groups: [Group]) {
        self.groups = groups
    }

    /// Orders by ID, so a machine keeps its place when its state or its neighbors change.
    ///
    /// The host knows what a project is called. Without a name, its ID is shown.
    public init(machines: [SandboxMachine], projectNames: [String: String] = [:]) {
        groups = Dictionary(grouping: machines, by: \.scope.projectID).sorted { $0.key < $1.key }.map { projectID, members in
            Group(projectID: projectID, name: projectNames[projectID] ?? projectID, machines: members.map(Machine.init).sorted {
                ($0.key.machineID, $0.key.providerID) < ($1.key.machineID, $1.key.providerID)
            })
        }
    }
}

extension SandboxMachine {
    public var sceneKey: SandboxScene.Key { SandboxScene.Key(providerID: providerID, machineID: id) }
}

extension SandboxScene.Machine {
    public init(_ machine: SandboxMachine) {
        let known = Set(machine.workloads.map(\.id))
        let links = machine.workloads.flatMap { workload in
            Set(workload.connectsTo).intersection(known).subtracting([workload.id]).sorted()
                .map { SandboxScene.Link(from: workload.id, to: $0) }
        }
        self.init(
            key: machine.sceneKey, name: machine.name, branch: machine.branch, state: machine.state, confinement: machine.confinement,
            parts: machine.workloads.map { workload in
                SandboxScene.Part(
                    id: workload.id, name: workload.name, state: workload.state,
                    hasLocalLink: workload.endpoints.contains { $0.localURL != nil }
                )
            },
            links: links,
            issue: machine.issue
        )
    }
}
