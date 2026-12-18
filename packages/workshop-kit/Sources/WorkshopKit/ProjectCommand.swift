import Foundation

/// A data-only proposal for the Workshop workbench. Runtime permission and publication belong to the host.
public struct ProjectCommand: Identifiable, Codable, Equatable, Sendable {
    public enum Step: String, Codable, CaseIterable, Sendable {
        case source, split, debug, shell, tools, plugins, theme, kit, diff, room, sessions
        public var title: String {
            switch self {
            case .source: "Open editor"
            case .split: "Split source and tests"
            case .debug: "Show debugger"
            case .shell: "Show terminal"
            case .tools: "Show CLI harnesses"
            case .plugins: "Open plugins"
            case .theme: "Open Theme Studio"
            case .kit: "Show components"
            case .diff: "Preview diff"
            case .room: "Show project room"
            case .sessions: "Show remote sessions"
            }
        }
    }
    public enum Issue: Error, Equatable { case invalidName, invalidSteps, incompatible }
    public static let schema = "ade.project-command@0.1"
    public let contract: String
    public let title: String
    public let steps: [Step]
    public var id: String { "project." + title.lowercased().split(separator:" ").joined(separator:"-") }

    public init(title: String, steps: [Step]) throws {
        let name = title.split(separator:" ").joined(separator:" ")
        guard name.count >= 2, name.count <= 40, name.utf8.allSatisfy({ byte in
            (65...90).contains(byte) || (97...122).contains(byte) || (48...57).contains(byte) || byte == 32 || byte == 45
        }) else { throw Issue.invalidName }
        guard (1...6).contains(steps.count), Set(steps).count == steps.count else { throw Issue.invalidSteps }
        contract = Self.schema
        self.title = name
        self.steps = steps
    }

    public init(from decoder: any Decoder) throws {
        let fields = try decoder.container(keyedBy:CodingKeys.self)
        guard try fields.decode(String.self,forKey:.contract) == Self.schema else { throw Issue.incompatible }
        try self.init(title:fields.decode(String.self,forKey:.title),steps:fields.decode([Step].self,forKey:.steps))
    }
}
