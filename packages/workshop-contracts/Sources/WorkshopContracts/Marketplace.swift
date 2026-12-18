import Foundation

/// A portable data-only catalog. A source cannot declare its own trust tier.
public struct Marketplace: Codable, Equatable, Sendable, Identifiable {
    public static let contractID = "ade/marketplace@1"
    public static let byteLimit = 131072
    public enum Issue: String, Error, Sendable {
        case format = "Choose a valid marketplace JSON file with only the supported fields."
        case contract = "Workshop requires ade/marketplace@1."
        case size = "A marketplace must fit in 128 KiB."
        case invalid = "Check the IDs, names and versions. Each plugin ID must be unique."
    }
    public struct Section: Codable, Equatable, Sendable {
        public let heading, text: String
    }
    public struct Listing: Codable, Equatable, Sendable, Identifiable {
        public let id, name, version, author, summary, license, interface: String
        public let sections: [Section]
        public var compatible: Bool { interface == PluginPanel.contractID }
        public var valid: Bool {
            key(id) && release(version) && label(name,80) && label(author,80) &&
            label(license,48) && label(summary,240) && label(interface,64) &&
            interface.contains("@") && (1...12).contains(sections.count) &&
            sections.allSatisfy { label($0.heading,80) && label($0.text,240) }
        }
    }
    public let contract, id, name, version: String
    public let plugins: [Listing]

    private static func key(_ value: String) -> Bool {
        AssistantCommands.identifier(value) && value.utf8.count <= 48
    }
    private static func label(_ value: String, _ limit: Int) -> Bool {
        !value.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty && value.utf8.count <= limit &&
        !value.unicodeScalars.contains { $0.properties.isBidiControl || CharacterSet.controlCharacters.contains($0) }
    }
    /// Stable SemVer core only. Compare components numerically, never by display order.
    public static func release(_ value: String) -> Bool {
        let parts = value.split(separator:".",omittingEmptySubsequences:false)
        return parts.count == 3 && parts.allSatisfy { part in
            if let n = UInt32(part) { return String(n) == part }
            return false
        }
    }
    public static func newer(_ candidate: String, than old: String) -> Bool {
        guard release(candidate), release(old) else { return false }
        func parts(_ value: String) -> [UInt32] { value.split(separator:".").compactMap { UInt32($0) } }
        return parts(old).lexicographicallyPrecedes(parts(candidate))
    }
    public var valid: Bool {
        contract == Self.contractID && Self.key(id) && id != "helms" && !id.hasPrefix("helms-") &&
        Self.label(name,80) && Self.release(version) && (1...32).contains(plugins.count) &&
        plugins.allSatisfy(\.valid) && Set(plugins.map(\.id)).count == plugins.count
    }
    public static func read(_ data: Data) throws -> Self {
        guard data.count <= byteLimit else { throw Issue.size }
        struct Header: Decodable { let contract: String }
        let decoder = JSONDecoder()
        let source: Self
        if let decoded = try? decoder.decode(Self.self, from: data) {
            guard decoded.contract == contractID else { throw Issue.contract }
            source = decoded
        } else {
            guard let header = try? decoder.decode(Header.self, from: data) else { throw Issue.format }
            guard header.contract == contractID else { throw Issue.contract }
            throw Issue.format
        }
        guard source.valid else { throw Issue.invalid }
        // Reject undeclared fields at every depth, including executable or grant requests.
        guard let original = try? JSONSerialization.jsonObject(with:data) as? NSDictionary,
              let projected = try? JSONSerialization.jsonObject(with:source.encoded()) as? NSDictionary,
              original == projected else { throw Issue.format }
        return source
    }
    public func encoded() throws -> Data {
        guard valid else { throw Issue.invalid }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys,.withoutEscapingSlashes]
        let data = try encoder.encode(self)
        guard data.count <= Self.byteLimit else { throw Issue.size }
        return data
    }
}
