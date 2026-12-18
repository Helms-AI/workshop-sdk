import WorkshopContracts
import Foundation

/// Model output declares text and, only for a text tool, a bounded list of pure transformations.
public struct PanelDraft: Sendable {
    private struct Content: Codable {
        let name, summary: String
        let sections: [Section]
    }

    private struct Tool: Codable {
        let name, summary: String
        let operations: [TextRecipe.Operation]
    }

    private struct Section: Codable {
        let heading, text: String
    }

    private struct Catalog: Encodable {
        static let projectName = "Workshop project"
        static let initialVersion = "1.0.0"

        struct Listing: Encodable {
            let id, name, summary: String
            let sections: [Section]
            let version, author, license, interface: String

            init(id: String, name: String, summary: String, sections: [Section]) {
                self.id = id
                self.name = name
                self.summary = summary
                self.sections = sections
                version = Catalog.initialVersion
                author = Catalog.projectName
                license = "Private"
                interface = PluginPanel.contractID
            }
        }
        let contract, id, name, version: String
        let plugins: [Listing]

        init(id: String, listing: Listing) {
            contract = Marketplace.contractID
            self.id = id
            name = Self.projectName
            version = Self.initialVersion
            plugins = [listing]
        }
    }

    public let marketplace: Marketplace

    /// Rebuild imports from their declared content. An external file cannot choose
    /// another catalog shape, implementation, author, identifier or version.
    public init(catalog data: Data) throws {
        let catalog = try Marketplace.read(data)
        guard catalog.id.hasPrefix("draft-"), catalog.plugins.count == 1,
              let revision = UUID(uuidString: String(catalog.id.dropFirst(6))),
              let listing = catalog.plugins.first else { throw Marketplace.Issue.invalid }
        switch listing.id {
        case "panel":
            guard listing.sections.count <= 6 else { throw Marketplace.Issue.format }
            let sections = listing.sections.map { Section(heading: $0.heading, text: $0.text) }
            try self.init(listing: Catalog.Listing(id: "panel", name: listing.name, summary: listing.summary,
                                                   sections: sections), revision: revision)
        case TextRecipe.pluginID:
            guard let recipe = TextRecipe(listing: listing) else { throw Marketplace.Issue.invalid }
            let sections = recipe.operations.map { Section(heading: $0.rawValue, text: $0.label) }
            try self.init(listing: Catalog.Listing(id: TextRecipe.pluginID, name: listing.name, summary: listing.summary,
                                                   sections: sections), revision: revision)
        default: throw Marketplace.Issue.invalid
        }
        guard catalog == marketplace else { throw Marketplace.Issue.invalid }
    }

    public init(output: Data, revision: UUID) throws {
        let content: Content = try Self.decode(output)
        guard content.sections.count <= 6 else { throw Marketplace.Issue.format }
        try self.init(listing: Catalog.Listing(id: "panel", name: content.name, summary: content.summary,
                                               sections: content.sections), revision: revision)
    }

    public init(textTool output: Data, revision: UUID) throws {
        let tool: Tool = try Self.decode(output)
        let recipe = try TextRecipe(operations: tool.operations)
        let sections = recipe.operations.map { Section(heading: $0.rawValue, text: $0.label) }
        try self.init(listing: Catalog.Listing(id: TextRecipe.pluginID, name: tool.name, summary: tool.summary,
                                               sections: sections), revision: revision)
    }

    private init(listing: Catalog.Listing, revision: UUID) throws {
        let catalog = Catalog(id: "draft-" + revision.uuidString.lowercased(), listing: listing)
        marketplace = try Marketplace.read(JSONEncoder().encode(catalog))
    }

    private static func decode<Value: Codable>(_ output: Data) throws -> Value {
        guard output.count <= Marketplace.byteLimit else { throw Marketplace.Issue.size }
        let content = try JSONDecoder().decode(Value.self, from: output)
        guard let original = try JSONSerialization.jsonObject(with: output) as? NSDictionary,
              let projected = try JSONSerialization.jsonObject(with: JSONEncoder().encode(content)) as? NSDictionary,
              original == projected else { throw Marketplace.Issue.format }
        return content
    }
}
