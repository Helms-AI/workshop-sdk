import Foundation

/// Workshop accepts full SemVer releases and explicit comparator sets. Preserve the raw
/// version on the wire, including build metadata, even when precedence is identical.
public enum ReleaseVersion {
    public static func isExact(_ value: String) -> Bool {
        Version(value) != nil
    }

    public static func isRange(_ value: String) -> Bool {
        parse(value) != nil
    }

    public static func satisfies(_ value: String, range: String) -> Bool {
        guard let version = Version(value), let alternatives = parse(range) else { return false }
        return alternatives.contains { terms in
            terms.allSatisfy { $0.accepts(version) } &&
                (version.prerelease.isEmpty || terms.contains {
                    !$0.bound.prerelease.isEmpty && $0.bound.core == version.core
                })
        }
    }

    private static func parse(_ range: String) -> [[Term]]? {
        var alternatives: [[Term]] = []
        for clause in range.components(separatedBy: "||") {
            let tokens = clause.split(separator: " ")
            let terms = tokens.compactMap(Term.init)
            guard !terms.isEmpty, terms.count == tokens.count else { return nil }
            alternatives.append(terms)
        }
        return alternatives
    }

    private struct Term {
        let comparison: Substring
        let bound: Version

        init?(_ token: Substring) {
            let op = token.prefix { "<>=^~".contains($0) }
            guard ["", "=", ">", "<", ">=", "<=", "^", "~"].contains(op),
                let version = Version(String(token.dropFirst(op.count))) else { return nil }
            comparison = op
            bound = version
        }

        func accepts(_ value: Version) -> Bool {
            switch comparison {
            case ">": return value > bound
            case "<": return value < bound
            case ">=": return value >= bound
            case "<=": return value <= bound
            case "^", "~":
                let prefix = comparison == "~" ? 2 : min(3, bound.core.prefix { $0 == "0" }.count + 1)
                return value >= bound && value.core.prefix(prefix) == bound.core.prefix(prefix)
            default: return value == bound
            }
        }
    }
}

private struct Version: Comparable {
    // Numeric components are decimal strings to avoid overflow and silent rounding.
    let core: [Substring]
    let prerelease: [Substring]

    init?(_ value: String) {
        let syntax = /(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)(?:-([A-Za-z0-9-]+(?:\.[A-Za-z0-9-]+)*))?(?:\+[A-Za-z0-9-]+(?:\.[A-Za-z0-9-]+)*)?/
        guard let match = value.wholeMatch(of: syntax) else { return nil }
        core = [match.1, match.2, match.3]
        prerelease = match.4?.split(separator: ".") ?? []
        if prerelease.contains(where: { $0.first == "0" && $0.count > 1 && $0.allSatisfy(\.isNumber) }) {
            return nil
        }
    }

    var epoch: String {
        core[0] == "0" ? "0.\(core[1])" : String(core[0])
    }

    static func < (lhs: Self, rhs: Self) -> Bool {
        if lhs.core != rhs.core {
            return lhs.core.lexicographicallyPrecedes(rhs.core, by: precedes)
        }
        if lhs.prerelease.isEmpty || rhs.prerelease.isEmpty { return !lhs.prerelease.isEmpty }
        return lhs.prerelease.lexicographicallyPrecedes(rhs.prerelease, by: precedes)
    }

    private static func precedes(_ a: Substring, _ b: Substring) -> Bool {
        let numeric = a.allSatisfy(\.isNumber)
        if numeric != b.allSatisfy(\.isNumber) { return numeric }
        if numeric && a.count != b.count { return a.count < b.count }
        return a < b
    }
}

extension ReleaseVersion {
    public static func matches(contract: String, version: String) -> Bool {
        guard let parsed = Version(version) else { return false }
        return epoch(contract) == parsed.epoch
    }

    // SPI core, organization, DNS and local channel names share the same compatibility epoch.
    private static func epoch(_ contract: String) -> String? {
        let channel = /(?:(?:@[a-z0-9][a-z0-9-]{0,38}|local|[a-z0-9](?:[a-z0-9-]*[a-z0-9])?(?:\.[a-z0-9](?:[a-z0-9-]*[a-z0-9])?)+)\/)?[a-z][a-z0-9-]{1,62}@([1-9][0-9]*|0\.(?:0|[1-9][0-9]*))/
        guard let match = contract.wholeMatch(of: channel) else { return nil }
        return String(match.1)
    }

    fileprivate static func admits(contract: String, range: String) -> Bool {
        guard let epoch = epoch(contract), let alternatives = parse(range) else { return false }
        return alternatives.allSatisfy { terms in
            terms.contains { term in
                term.comparison != "<" && term.comparison != "<=" && term.bound.epoch == epoch
            }
        }
    }
}

/// Typed SPI declarations, separate from tool installation and host-only legacy names.
public struct Discovery: Codable, Equatable, Sendable {
    public enum Issue: Error, Equatable, Sendable {
        case duplicate, invalidOffer, invalidConsumer, invalidTool, invalidLegacyID
        case unauthorized, digestMismatch, invalidDefinition, incompatible, ambiguous, unavailable
    }

    public enum Transport: String, Codable, Sendable {
        case `static`, state, exec, ipc, hybrid
    }

    public enum Cardinality: String, Codable, Sendable {
        case singleton, collection, pipeline
    }

    public enum Fallback: String, Codable, Sendable {
        case none, disabled
        case readOnly = "read-only"
    }

    public enum Failure: String, Codable, Sendable {
        case failOpen = "fail-open"
        case failClosed = "fail-closed"
    }

    public struct Offer: Codable, Equatable, Sendable {
        public let contract: String
        public let contractVersion: String
        public let schemaDigest: String
        public let id: String
        public let operations: [String]
        public let features: [String]
        public let transport: Transport
        public let entrypoint: String?

        public init(
            contract: String, contractVersion: String, schemaDigest: String, id: String, operations: [String],
            features: [String], transport: Transport, entrypoint: String? = nil
        ) {
            self.contract = contract
            self.contractVersion = contractVersion
            self.schemaDigest = schemaDigest
            self.id = id
            self.operations = operations
            self.features = features
            self.transport = transport
            self.entrypoint = entrypoint
        }
    }

    public struct Consumer: Codable, Equatable, Sendable {
        public let contract: String
        public let contractRange: String
        public let operations: [String]
        public let requiredFeatures: [String]
        public let cardinality: Cardinality
        public let required: Bool
        public let fallback: Fallback
        public let failure: Failure
        public let degradedHint: String?

        public init(
            contract: String, contractRange: String, operations: [String], requiredFeatures: [String],
            cardinality: Cardinality, required: Bool, fallback: Fallback, failure: Failure,
            degradedHint: String? = nil
        ) {
            self.contract = contract
            self.contractRange = contractRange
            self.operations = operations
            self.requiredFeatures = requiredFeatures
            self.cardinality = cardinality
            self.required = required
            self.fallback = fallback
            self.failure = failure
            self.degradedHint = degradedHint
        }
    }

    public struct Tool: Codable, Equatable, Sendable {
        public let id: String
        public let version: String

        public init(id: String, version: String) {
            self.id = id
            self.version = version
        }
    }

    public let offers: [Offer]
    public let consumers: [Consumer]
    public let tools: [Tool]
    public let legacyHostIDs: [String]

    public init(
        offers: [Offer] = [], consumers: [Consumer] = [], tools: [Tool] = [], legacyHostIDs: [String] = []
    ) {
        self.offers = offers
        self.consumers = consumers
        self.tools = tools
        self.legacyHostIDs = legacyHostIDs
    }

    /// Validate untrusted declarations without resolving providers or granting access.
    public func validate() throws(Issue) {
        guard unique(offers.map(\.id)), unique(consumers.map(\.contract)), unique(tools.map(\.id)),
            unique(legacyHostIDs) else { throw .duplicate }
        for offer in offers {
            guard ReleaseVersion.matches(contract: offer.contract, version: offer.contractVersion),
                offer.schemaDigest.wholeMatch(of: /[a-f0-9]{64}/) != nil, identifier(offer.id),
                !offer.operations.isEmpty, names(offer.operations), names(offer.features),
                offer.entrypoint.map(DeclarationRules.isSafePath) ?? true else { throw .invalidOffer }
        }
        for consumer in consumers {
            guard ReleaseVersion.admits(contract: consumer.contract, range: consumer.contractRange),
                !consumer.operations.isEmpty, names(consumer.operations), names(consumer.requiredFeatures),
                !consumer.required || (consumer.fallback == .none && consumer.failure == .failClosed)
            else { throw .invalidConsumer }
            if let hint = consumer.degradedHint,
                hint.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
                    hint.rangeOfCharacter(from: .controlCharacters) != nil {
                throw .invalidConsumer
            }
        }
        for tool in tools {
            guard identifier(tool.id), ReleaseVersion.isExact(tool.version) else { throw .invalidTool }
        }
        for name in legacyHostIDs {
            guard name.wholeMatch(of: /ade\/[a-z][a-z0-9-]*@[0-9]+(?:\.[0-9]+)?/) != nil else {
                throw .invalidLegacyID
            }
        }
    }
}

private func unique(_ items: [String]) -> Bool {
    Set(items).count == items.count
}

private func identifier(_ value: String) -> Bool {
    value.wholeMatch(of: /[a-z0-9][a-z0-9._-]{0,63}/) != nil && !value.contains("..")
}

private func names(_ items: [String]) -> Bool {
    unique(items) && items.allSatisfy {
        $0.wholeMatch(of: /[a-zA-Z0-9][a-zA-Z0-9._-]*/) != nil && !$0.contains("..")
    }
}

extension Discovery {
    public enum Visibility: String, Codable, Sendable, CaseIterable {
        case `public`, federated, `private`
    }

    /// Exact bytes supplied by an offline catalog adapter.
    public struct Catalog: Codable, Equatable, Sendable {
        public let id: String
        public let visibility: Visibility
        public let definitions: [Data]

        public init(id: String, visibility: Visibility, definitions: [Data]) {
            self.id = id
            self.visibility = visibility
            self.definitions = definitions
        }
    }

    /// Host policy authorizes a specific snapshot, independently of the plugin manifest.
    public struct Pin: Codable, Equatable, Sendable {
        public let catalogID: String
        public let visibility: Visibility
        public let contract: String
        public let contractVersion: String
        public let schemaDigest: String

        public init(
            catalogID: String, visibility: Visibility, contract: String, contractVersion: String,
            schemaDigest: String
        ) {
            self.catalogID = catalogID
            self.visibility = visibility
            self.contract = contract
            self.contractVersion = contractVersion
            self.schemaDigest = schemaDigest
        }
    }

    /// A selection is data only. It confers no installation or invocation authority.
    public struct Binding: Codable, Equatable, Sendable {
        public let contract: String
        public let providers: [Offer]
        public let fallback: Fallback
        public let failure: Failure

        public init(
            contract: String, providers: [Offer], fallback: Fallback, failure: Failure
        ) {
            self.contract = contract
            self.providers = providers
            self.fallback = fallback
            self.failure = failure
        }
    }

    /// Validate each offer against a pinned definition, then bind compatible providers
    /// in the supplied host order. The caller must select among competing singletons.
    public func resolve(providers: [Offer], catalogs: [Catalog], authorized: [Pin]) throws(Issue) -> [Binding] {
        try validate()
        let candidates = providers.filter { provider in consumers.contains { $0.contract == provider.contract } }
        try Discovery(offers: candidates).validate()
        let index = try Definitions(discovery: self, catalogs: catalogs, authorized: authorized)
        for offer in offers {
            try index.verify(offer)
        }
        var result: [Binding] = []
        for consumer in consumers {
            try index.verify(consumer)
            var selected: [Offer] = []
            for candidate in candidates where consumer.requests(candidate.contract, candidate.contractVersion) {
                let definition = try index.verify(candidate)
                if definition.supports(consumer),
                    Set(consumer.operations).isSubset(of: candidate.operations),
                    Set(consumer.requiredFeatures).isSubset(of: candidate.features) {
                    selected.append(candidate)
                }
            }
            if selected.isEmpty && consumer.required { throw .unavailable }
            if consumer.cardinality == .singleton && selected.count > 1 { throw .ambiguous }
            result.append(Binding(
                contract: consumer.contract, providers: selected,
                fallback: selected.isEmpty ? consumer.fallback : .none, failure: consumer.failure))
        }
        return result
    }
}

private extension Discovery.Consumer {
    func requests(_ channel: String, _ version: String) -> Bool {
        contract == channel && ReleaseVersion.satisfies(version, range: contractRange)
    }
}

private struct Definitions {
    struct Identity: Hashable {
        let contract: String
        let version: String
    }

    private struct Verified {
        let definition: Definition
        let digest: String
    }

    private let records: [Identity: Verified]

    init(discovery: Discovery, catalogs: [Discovery.Catalog], authorized: [Discovery.Pin]) throws(Discovery.Issue) {
        var verified: [Identity: Verified] = [:]
        let channels = Set(discovery.offers.map(\.contract) + discovery.consumers.map(\.contract))
        for pin in authorized where channels.contains(pin.contract) {
            guard ReleaseVersion.matches(contract: pin.contract, version: pin.contractVersion) else {
                throw .unauthorized
            }
            let advertised = discovery.offers.contains {
                $0.contract == pin.contract && $0.contractVersion == pin.contractVersion
            }
            guard advertised || discovery.consumers.contains(where: { $0.requests(pin.contract, pin.contractVersion) })
            else { continue }
            let key = Identity(contract: pin.contract, version: pin.contractVersion)
            guard verified[key] == nil else { throw .ambiguous }
            let sources = catalogs.filter { $0.id == pin.catalogID && $0.visibility == pin.visibility }
            guard identifier(pin.catalogID), let source = sources.first else { throw .unauthorized }
            guard sources.count == 1 else { throw .ambiguous }
            let bytes = source.definitions.first { ReleaseBundle.digest($0) == pin.schemaDigest }
            guard let bytes else { throw .digestMismatch }
            let definition: Definition
            do {
                try ManifestJSON.inspect(bytes)
                definition = try JSONDecoder().decode(Definition.self, from: bytes)
            } catch {
                throw .invalidDefinition
            }
            guard definition.id == pin.contract, definition.version == pin.contractVersion,
                definition.isValid else { throw .invalidDefinition }
            verified[key] = Verified(definition: definition, digest: pin.schemaDigest)
        }
        records = verified
    }

    func verify(_ consumer: Discovery.Consumer) throws(Discovery.Issue) {
        let matching = records.values.map(\.definition).filter { consumer.requests($0.id, $0.version) }
        if !matching.isEmpty && !matching.contains(where: { $0.supports(consumer) }) {
            throw .incompatible
        }
    }

    @discardableResult
    func verify(_ offer: Discovery.Offer) throws(Discovery.Issue) -> Definition {
        let key = Identity(contract: offer.contract, version: offer.contractVersion)
        guard let record = records[key] else { throw .unauthorized }
        guard offer.schemaDigest == record.digest else { throw .digestMismatch }
        guard record.definition.supports(offer) else { throw .incompatible }
        return record.definition
    }
}

/// Project only resolution fields from the exact SPI bytes. Other fields such as the JSON
/// input and output schemas remain covered by the host's immutable digest.
private struct Definition: Decodable {
    struct Features: Decodable {
        let required: [String]?
        let optional: [String]?
    }

    struct Operation: Decodable {
        let required: Bool?
        let feature: String?
    }

    /// A definition file may key its operations by name or list them with a `name` in each entry.
    struct Operations: Decodable {
        private struct Listed: Decodable {
            let name: String
            let required: Bool?
            let feature: String?
        }

        let byName: [String: Operation]

        init(from decoder: any Decoder) throws {
            let container = try decoder.singleValueContainer()
            if let keyed = try? container.decode([String: Operation].self) {
                byName = keyed
                return
            }
            var listed: [String: Operation] = [:]
            for entry in try container.decode([Listed].self) {
                let operation = Operation(required: entry.required, feature: entry.feature)
                guard listed.updateValue(operation, forKey: entry.name) == nil else {
                    throw DecodingError.dataCorruptedError(
                        in: container, debugDescription: "The operation \(entry.name) is listed twice.")
                }
            }
            byName = listed
        }
    }

    let id: String
    let version: String
    let cardinality: Discovery.Cardinality
    let failMode: Discovery.Failure
    let supportedTransports: [String]
    let features: Features?
    let operations: Operations

    private var allFeatures: [String] {
        (features?.required ?? []) + (features?.optional ?? [])
    }

    var isValid: Bool {
        ReleaseVersion.matches(contract: id, version: version) && !operations.byName.isEmpty &&
            names(Array(operations.byName.keys)) && names(allFeatures) &&
            operations.byName.values.compactMap(\.feature).allSatisfy { allFeatures.contains($0) }
    }

    func supports(_ consumer: Discovery.Consumer) -> Bool {
        consumer.cardinality == cardinality && (consumer.failure == .failClosed || failMode == .failOpen)
            && Set(consumer.operations).isSubset(of: operations.byName.keys)
            && Set(consumer.requiredFeatures).isSubset(of: allFeatures)
    }

    func supports(_ offer: Discovery.Offer) -> Bool {
        let advertised = Set(offer.operations)
        let enabled = Set(offer.features)
        guard supportedTransports.contains(offer.transport.rawValue), enabled.isSubset(of: allFeatures),
            enabled.isSuperset(of: features?.required ?? []), advertised.isSubset(of: operations.byName.keys)
        else { return false }
        for (name, operation) in operations.byName {
            if operation.required == true && !advertised.contains(name) { return false }
            if let feature = operation.feature, enabled.contains(feature) != advertised.contains(name) { return false }
        }
        return true
    }
}
