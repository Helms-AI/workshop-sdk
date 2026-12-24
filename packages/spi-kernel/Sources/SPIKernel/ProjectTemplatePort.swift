import Foundation

// MARK: - Normative Models (@helms-ai/project-template@1)

public struct ProjectTemplate: Codable, Equatable, Hashable, Identifiable, Sendable {
    public let id: String
    public let name: String
    public let summary: String
    public let iconSystemName: String?

    public init(id: String, name: String, summary: String, iconSystemName: String? = nil) {
        self.id = id
        self.name = name
        self.summary = summary
        self.iconSystemName = iconSystemName
    }
}

/// A template and the provider that listed it. Template IDs are unique only within a provider.
public struct ProjectTemplateListing: Equatable, Hashable, Sendable {
    public let providerID: String
    public let template: ProjectTemplate

    public init(providerID: String, template: ProjectTemplate) {
        self.providerID = providerID
        self.template = template
    }
}

public struct ProjectTemplateFile: Codable, Equatable, Hashable, Sendable {
    public enum Encoding: String, Codable, CaseIterable, Sendable {
        case utf8, base64
    }

    /// Relative to the project folder.
    public let path: String
    public let content: String
    public let encoding: Encoding
    public let executable: Bool?

    public init(path: String, content: String, encoding: Encoding = .utf8, executable: Bool? = nil) {
        self.path = path
        self.content = content
        self.encoding = encoding
        self.executable = executable
    }

    public var isExecutable: Bool { executable == true }

    /// The bytes to write, or nil when `content` does not match its encoding.
    public var data: Data? {
        switch encoding {
        case .utf8: Data(content.utf8)
        case .base64: Data(base64Encoded: content)
        }
    }
}

// MARK: - Collection Port (@helms-ai/project-template@1)

/// Port over `@helms-ai/project-template@1`. A template is data: rendering writes nothing and runs nothing.
///
/// Rendered paths are checked here. The host must still check for links in the folder when it writes the files.
public struct ProjectTemplatePort: Sendable {
    public static let contract = "@helms-ai/project-template@1"
    public static let defaultRange = "^1.0.0"
    public static let maximumFiles = 500
    public static let maximumContentLength = 1_048_576

    /// Offered when no provider lists a template. It adds no files.
    public static let empty = ProjectTemplateListing(
        providerID: "builtin",
        template: ProjectTemplate(id: "empty", name: "Empty", summary: "Start with an empty folder and a Git repository.")
    )

    private struct TemplatesWire: Decodable { let templates: [ProjectTemplate] }
    private struct FilesWire: Decodable { let templateID: String; let files: [ProjectTemplateFile] }

    private let client: ProjectProviderClient

    public init(
        container: SpiContainer, injectedProviders: [SpiProviderDescriptor]? = nil, explicitProvider: String? = nil,
        range: String = ProjectTemplatePort.defaultRange
    ) {
        client = ProjectProviderClient(
            contract: Self.contract, container: container, injectedProviders: injectedProviders,
            explicitProvider: explicitProvider, range: range
        )
    }

    public func activePlan(requiredFeatures: [String] = []) -> SpiSelectionPlan {
        client.plan(requiredFeatures: requiredFeatures)
    }

    /// Leaves out a provider that fails, so one broken plugin never hides the others.
    public func templates() -> [ProjectTemplateListing] {
        let listings = activePlan().selected.flatMap { provider -> [ProjectTemplateListing] in
            guard let reply: TemplatesWire = try? client.invoke("list", on: provider.id) else { return [] }
            return reply.templates.map { ProjectTemplateListing(providerID: provider.id, template: $0) }
        }
        return listings.isEmpty ? [Self.empty] : listings
    }

    public func render(_ listing: ProjectTemplateListing, projectName: String) throws -> [ProjectTemplateFile] {
        guard !projectName.isBlank, projectName.count <= 120 else {
            throw ProjectProviderClient.invalidRequest("Use a project name of 1 to 120 characters.")
        }
        if listing == Self.empty { return [] }
        let reply: FilesWire = try client.invoke("render", on: listing.providerID, [
            "templateID": .string(listing.template.id), "projectName": .string(projectName)
        ])
        guard reply.templateID == listing.template.id, reply.files.count <= Self.maximumFiles else {
            throw client.invalidReply("The provider \(listing.providerID) returned another template or too many files.")
        }
        var files: Set<String> = [], folders: Set<String> = []
        for file in reply.files {
            guard Self.isSafe(file.path), file.content.unicodeScalars.count <= Self.maximumContentLength, file.data != nil else {
                throw client.invalidReply("The template \(listing.template.name) has a file that can't be written: \(file.path)")
            }
            // macOS treats names that differ only by case or accent form as one file.
            let parts = file.path.precomposedStringWithCanonicalMapping.lowercased().split(separator: "/")
            let parents = (1..<parts.count).map { parts[..<$0].joined(separator: "/") }
            files.insert(parts.joined(separator: "/"))
            folders.formUnion(parents)
        }
        guard files.count == reply.files.count, files.isDisjoint(with: folders) else {
            throw client.invalidReply("The template \(listing.template.name) uses the same path twice.")
        }
        return reply.files
    }

    /// A path that stays inside the project and outside any `.git` folder.
    private static func isSafe(_ path: String) -> Bool {
        guard path.unicodeScalars.count <= 1024, !path.hasPrefix("~"),
              path.unicodeScalars.allSatisfy({ $0.value > 0x1f && $0 != "\\" }) else { return false }
        return path.split(separator: "/", omittingEmptySubsequences: false).allSatisfy {
            !["", ".", "..", ".git"].contains($0.lowercased())
        }
    }
}
