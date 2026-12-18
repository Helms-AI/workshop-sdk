import WorkshopContracts
import Foundation

/// Persist the reviewed operation order in the digest-covered local catalog.
public struct TextRecipe: Equatable, Sendable {
    static let pluginID = "text-tool-v1"
    public enum Operation: String, Codable, Sendable {
        case trim, removeEmpty, deduplicate, sort, uppercase, lowercase

        public var label: String {
            switch self {
            case .trim: "Trim each line"
            case .removeEmpty: "Remove blank lines"
            case .deduplicate: "Keep the first occurrence of each line"
            case .sort: "Sort lines"
            case .uppercase: "Convert to uppercase"
            case .lowercase: "Convert to lowercase"
            }
        }

        func apply(_ lines: [String]) -> [String] {
            switch self {
            case .trim: return lines.map { $0.trimmingCharacters(in: .whitespaces) }
            case .removeEmpty: return lines.filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
            case .deduplicate:
                var seen = Set<String>()
                return lines.filter { seen.insert($0).inserted }
            case .sort: return lines.sorted()
            case .uppercase: return lines.map { $0.uppercased() }
            case .lowercase: return lines.map { $0.lowercased() }
            }
        }
    }

    public let operations: [Operation]

    public init(operations: [Operation]) throws {
        guard (1...6).contains(operations.count), Set(operations).count == operations.count else {
            throw Marketplace.Issue.invalid
        }
        self.operations = operations
    }

    public init?(listing: Marketplace.Listing) {
        guard listing.id == Self.pluginID, listing.compatible, listing.valid else { return nil }
        let steps = listing.sections.compactMap { item -> Operation? in
            guard let operation = Operation(rawValue: item.heading), operation.label == item.text else { return nil }
            return operation
        }
        guard steps.count == listing.sections.count, let recipe = try? Self(operations: steps) else { return nil }
        self = recipe
    }

    public func transform(_ input: String) throws -> String {
        guard input.utf8.count <= Marketplace.byteLimit else { throw Marketplace.Issue.size }
        let lines = input.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline).map(String.init)
        return operations.reduce(lines) { $1.apply($0) }.joined(separator: "\n")
    }
}
