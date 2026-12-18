/// Namespace the subject by product. A match never carries authorization.
public struct TagSubject: Codable, Equatable, Hashable, Sendable {
    public let kind, id: String
    public init(kind: String, id: String) { self.kind = kind; self.id = id }
}

public struct TagSnapshot: Codable, Equatable, Sendable {
    public let subject: TagSubject
    public let revision: Int
    public let selected, options: [String]
    public init(subject: TagSubject, revision: Int, selected: [String], options: [String]) {
        self.subject = subject; self.revision = revision; self.selected = selected; self.options = options
    }
}

public struct TagChange: Codable, Equatable, Sendable {
    public let subject: TagSubject
    public let revision: Int
    public let tags: [String]
    public init(subject: TagSubject, revision: Int, tags: [String]) {
        self.subject = subject; self.revision = revision; self.tags = tags
    }
}

public protocol TagsSPI: Sendable {
    var descriptor: ProviderDescriptor { get }
    func normalize(_ input: String) -> String?
    func effective(_ snapshot: TagSnapshot) -> [String]
    func shared(_ left: TagSnapshot, _ right: TagSnapshot) -> [String]
    func propose(_ request: Request<TagChange>, current: TagSnapshot) throws -> TagChange
}

extension TagsSPI {
    public func effective(_ snapshot: TagSnapshot) -> [String] {
        let roots = snapshot.selected.compactMap(TagPath.init)
        let rootSegments = Set(roots.map(\.segments))
        let paths = Set(snapshot.options.compactMap(TagPath.init)).union(roots)
        return paths.filter { path in
            for count in 1...path.segments.count {
                if rootSegments.contains(Array(path.segments.prefix(count))) { return true }
            }
            return false
        }.sorted().map(\.id)
    }
}
