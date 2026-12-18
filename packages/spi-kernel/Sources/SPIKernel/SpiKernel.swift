import Foundation

public let spiVersion = "0.2"

// MARK: - Strictly-Typed Sendable JSON Value

public enum SpiJsonValue: Codable, Equatable, Sendable {
    case null
    case bool(Bool)
    case int(Int64)
    case double(Double)
    case string(String)
    case array([SpiJsonValue])
    case object([String: SpiJsonValue])

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if container.decodeNil() {
            self = .null
        } else if let b = try? container.decode(Bool.self) {
            self = .bool(b)
        } else if let i = try? container.decode(Int64.self) {
            self = .int(i)
        } else if let d = try? container.decode(Double.self) {
            self = .double(d)
        } else if let s = try? container.decode(String.self) {
            self = .string(s)
        } else if let a = try? container.decode([SpiJsonValue].self) {
            self = .array(a)
        } else if let o = try? container.decode([String: SpiJsonValue].self) {
            self = .object(o)
        } else {
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "Unsupported JSON value")
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .null: try container.encodeNil()
        case let .bool(b): try container.encode(b)
        case let .int(i): try container.encode(i)
        case let .double(d): try container.encode(d)
        case let .string(s): try container.encode(s)
        case let .array(a): try container.encode(a)
        case let .object(o): try container.encode(o)
        }
    }

    public var isNumber: Bool {
        switch self {
        case .int: return true
        case let .double(d): return d.isFinite
        default: return false
        }
    }

    public var isInteger: Bool {
        switch self {
        case .int: return true
        case let .double(d): return d.isFinite && d.rounded(.towardZero) == d
        default: return false
        }
    }

    public var objectValue: [String: SpiJsonValue]? {
        if case let .object(o) = self { return o }
        return nil
    }

    public static func fromEncodable<T: Encodable>(_ value: T) throws -> SpiJsonValue {
        let data = try JSONEncoder().encode(value)
        return try JSONDecoder().decode(SpiJsonValue.self, from: data)
    }

    public func decode<T: Decodable>(_ type: T.Type) throws -> T {
        let data = try JSONEncoder().encode(self)
        return try JSONDecoder().decode(type, from: data)
    }
}

// MARK: - Wire Envelopes & Errors

public struct SpiProviderError: Error, Codable, Equatable, Sendable, LocalizedError {
    public let code: String
    public let message: String
    public let retryable: Bool?

    public init(code: String, message: String, retryable: Bool? = nil) {
        self.code = code
        self.message = message
        self.retryable = retryable
    }

    public var errorDescription: String? {
        "[\(code)] \(message)"
    }
}

public struct SpiWireRequest: Codable, Equatable, Sendable {
    public let spi: String
    public let id: String
    public let contract: String?
    public let op: String
    public let params: [String: SpiJsonValue]?

    public init(spi: String = spiVersion, id: String, contract: String? = nil, op: String, params: [String: SpiJsonValue]? = nil) {
        self.spi = spi
        self.id = id
        self.contract = contract
        self.op = op
        self.params = params
    }
}

public struct SpiWireResponse: Codable, Equatable, Sendable {
    public let spi: String
    public let id: String
    public let ok: Bool
    public let provider: String?
    public let contractVersion: String?
    public let result: SpiJsonValue?
    public let error: SpiProviderError?

    public init(
        spi: String = spiVersion,
        id: String,
        ok: Bool,
        provider: String? = nil,
        contractVersion: String? = nil,
        result: SpiJsonValue? = nil,
        error: SpiProviderError? = nil
    ) {
        self.spi = spi
        self.id = id
        self.ok = ok
        self.provider = provider
        self.contractVersion = contractVersion
        self.result = result
        self.error = error
    }
}

// MARK: - Option C SemVer

public struct SpiParsedSemver: Equatable, Sendable {
    public let major: Int
    public let minor: Int
    public let patch: Int
    public let prerelease: [String]
    public let build: String
}

public enum SpiSemver {
    private static func validIdentifier(_ value: Substring) -> Bool {
        !value.isEmpty && value.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-") }
    }

    public static func parse(_ raw: String) -> SpiParsedSemver? {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.hasPrefix("v") { s.removeFirst() }
        let buildParts = s.split(separator: "+", maxSplits: 1, omittingEmptySubsequences: false)
        let build = buildParts.count == 2 ? String(buildParts[1]) : ""
        if buildParts.count == 2 {
            guard build.split(separator: ".", omittingEmptySubsequences: false).allSatisfy(validIdentifier) else { return nil }
        }
        let mainAndPre = String(buildParts[0])
        let preParts = mainAndPre.split(separator: "-", maxSplits: 1, omittingEmptySubsequences: false)
        let coreParts = preParts[0].split(separator: ".", omittingEmptySubsequences: false)
        guard coreParts.count == 3 else { return nil }
        for part in coreParts {
            if part.isEmpty || (part.count > 1 && part.hasPrefix("0")) { return nil }
            if !part.allSatisfy(\.isASCII) || !part.allSatisfy(\.isNumber) { return nil }
        }
        guard let major = Int(coreParts[0]), let minor = Int(coreParts[1]), let patch = Int(coreParts[2]) else {
            return nil
        }
        var prerelease: [String] = []
        if preParts.count == 2 {
            let preStr = String(preParts[1])
            if preStr.isEmpty { return nil }
            let ids = preStr.split(separator: ".", omittingEmptySubsequences: false)
            for id in ids {
                guard validIdentifier(id) else { return nil }
                if id.allSatisfy(\.isNumber) && id.count > 1 && id.hasPrefix("0") { return nil }
                prerelease.append(String(id))
            }
        }
        return SpiParsedSemver(major: major, minor: minor, patch: patch, prerelease: prerelease, build: build)
    }

    public static func compare(_ a: String, _ b: String) -> Int {
        guard let pa = parse(a), let pb = parse(b) else {
            return a < b ? -1 : (a > b ? 1 : 0)
        }
        return compareParsed(pa, pb)
    }

    public static func epoch(_ version: String) -> String? {
        guard let p = parse(version) else { return nil }
        return p.major == 0 ? "0.\(p.minor)" : "\(p.major)"
    }

    public static func contractChannelEpoch(_ contractId: String) -> String? {
        guard let atIdx = contractId.lastIndex(of: "@") else { return nil }
        let chan = String(contractId[contractId.index(after: atIdx)...])
        if chan.isEmpty { return nil }
        let parts = chan.split(separator: ".", omittingEmptySubsequences: false)
        if parts.count == 1 {
            guard let m = Int(parts[0]), m >= 1, !parts[0].hasPrefix("0") else { return nil }
            return String(parts[0])
        }
        if parts.count == 2 && parts[0] == "0" {
            let minorStr = parts[1]
            guard !minorStr.isEmpty, minorStr.allSatisfy(\.isNumber),
                  !(minorStr.count > 1 && minorStr.hasPrefix("0")) else { return nil }
            return "0.\(minorStr)"
        }
        return nil
    }

    public static func contractVersionMatchesChannel(contractId: String, version: String) -> Bool {
        guard let expected = contractChannelEpoch(contractId), let actual = epoch(version) else {
            return false
        }
        return expected == actual
    }

    private struct Comparator {
        let op: String
        let target: SpiParsedSemver
    }

    private static func isWildcard(_ s: String?) -> Bool {
        guard let s, !s.isEmpty else { return true }
        return s == "*" || s == "x" || s == "X"
    }

    private static func parsePartial(_ raw: String) -> (major: Int?, minor: Int?, patch: Int?, pre: [String])? {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.hasPrefix("v") { s.removeFirst() }
        if let version = parse(s) {
            return (version.major, version.minor, version.patch, version.prerelease)
        }
        let parts = s.split(separator: ".", omittingEmptySubsequences: false)
        guard (1...3).contains(parts.count) else { return nil }
        var numbers: [Int] = []
        var wildcard = false
        for part in parts {
            guard !part.isEmpty else { return nil }
            if isWildcard(String(part)) {
                wildcard = true
            } else {
                guard !wildcard, part.allSatisfy({ $0.isASCII && $0.isNumber }),
                      part.count == 1 || part.first != "0", let value = Int(part) else { return nil }
                numbers.append(value)
            }
        }
        return (numbers.first, numbers.dropFirst().first, numbers.dropFirst(2).first, [])
    }

    private static func expandToken(_ token: String) -> [Comparator]? {
        let trimmed = token.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty || trimmed == "*" || trimmed == "x" || trimmed == "X" { return [] }
        let ops = ["<=", ">=", "<", ">", "=", "^", "~"]
        var op = ""
        var body = trimmed
        for candidate in ops {
            if trimmed.hasPrefix(candidate) {
                op = candidate
                body = String(trimmed.dropFirst(candidate.count))
                break
            }
        }
        guard let part = parsePartial(body) else { return nil }
        let maj = part.major ?? 0
        let minV = part.minor ?? 0
        let pat = part.patch ?? 0
        // Reject ranges whose next exclusive boundary would overflow.
        guard maj < Int.max, minV < Int.max, pat < Int.max else { return nil }
        let lower = SpiParsedSemver(major: maj, minor: minV, patch: pat, prerelease: part.pre, build: "")

        if op == "^" {
            guard part.major != nil else { return [] }
            let upper: SpiParsedSemver
            if maj > 0 {
                upper = SpiParsedSemver(major: maj + 1, minor: 0, patch: 0, prerelease: [], build: "")
            } else if part.minor != nil && minV > 0 {
                upper = SpiParsedSemver(major: 0, minor: minV + 1, patch: 0, prerelease: [], build: "")
            } else if part.patch != nil {
                upper = SpiParsedSemver(major: 0, minor: 0, patch: pat + 1, prerelease: [], build: "")
            } else if part.minor != nil {
                upper = SpiParsedSemver(major: 0, minor: 1, patch: 0, prerelease: [], build: "")
            } else {
                upper = SpiParsedSemver(major: 1, minor: 0, patch: 0, prerelease: [], build: "")
            }
            return [Comparator(op: ">=", target: lower), Comparator(op: "<", target: upper)]
        }
        if op == "~" {
            guard part.major != nil else { return [] }
            let upper: SpiParsedSemver
            if part.minor == nil {
                upper = SpiParsedSemver(major: maj + 1, minor: 0, patch: 0, prerelease: [], build: "")
            } else {
                upper = SpiParsedSemver(major: maj, minor: minV + 1, patch: 0, prerelease: [], build: "")
            }
            return [Comparator(op: ">=", target: lower), Comparator(op: "<", target: upper)]
        }
        if op.isEmpty || op == "=" {
            if part.major == nil { return [] }
            if part.minor == nil {
                return [
                    Comparator(op: ">=", target: lower),
                    Comparator(op: "<", target: SpiParsedSemver(major: maj + 1, minor: 0, patch: 0, prerelease: [], build: "")),
                ]
            }
            if part.patch == nil {
                return [
                    Comparator(op: ">=", target: lower),
                    Comparator(op: "<", target: SpiParsedSemver(major: maj, minor: minV + 1, patch: 0, prerelease: [], build: "")),
                ]
            }
            return [Comparator(op: "=", target: lower)]
        }
        return [Comparator(op: op, target: lower)]
    }

    private static func compareParsed(_ a: SpiParsedSemver, _ b: SpiParsedSemver) -> Int {
        if a.major != b.major { return a.major < b.major ? -1 : 1 }
        if a.minor != b.minor { return a.minor < b.minor ? -1 : 1 }
        if a.patch != b.patch { return a.patch < b.patch ? -1 : 1 }
        if a.prerelease.isEmpty && b.prerelease.isEmpty { return 0 }
        if a.prerelease.isEmpty { return 1 }
        if b.prerelease.isEmpty { return -1 }
        let count = max(a.prerelease.count, b.prerelease.count)
        for i in 0..<count {
            if i >= a.prerelease.count { return -1 }
            if i >= b.prerelease.count { return 1 }
            let ia = a.prerelease[i]
            let ib = b.prerelease[i]
            if ia == ib { continue }
            let aNum = !ia.isEmpty && ia.allSatisfy(\.isNumber)
            let bNum = !ib.isEmpty && ib.allSatisfy(\.isNumber)
            if aNum && bNum {
                if ia.count != ib.count { return ia.count < ib.count ? -1 : 1 }
                return ia < ib ? -1 : 1
            } else if aNum {
                return -1
            } else if bNum {
                return 1
            } else {
                return ia < ib ? -1 : 1
            }
        }
        return 0
    }

    private static func evalComparator(_ v: SpiParsedSemver, _ c: Comparator) -> Bool {
        let cmp = compareParsed(v, c.target)
        switch c.op {
        case "=": return cmp == 0
        case ">": return cmp > 0
        case ">=": return cmp >= 0
        case "<": return cmp < 0
        case "<=": return cmp <= 0
        default: return false
        }
    }

    public static func satisfies(_ version: String, range: String, includePrerelease: Bool = false) -> Bool {
        guard let v = parse(version) else { return false }
        let trimmed = range.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty || trimmed == "*" {
            return includePrerelease || v.prerelease.isEmpty
        }
        let orSets = trimmed.components(separatedBy: "||")
        var matched = false
        for orSet in orSets {
            let tokens = orSet.split(whereSeparator: \.isWhitespace).map(String.init)
            var comparators: [Comparator] = []
            guard !tokens.isEmpty else { return false }
            for tok in tokens {
                guard let expanded = expandToken(tok) else {
                    return false
                }
                comparators.append(contentsOf: expanded)
            }
            var allMatch = true
            for comp in comparators {
                if !evalComparator(v, comp) {
                    allMatch = false
                    break
                }
            }
            if !allMatch { continue }
            if !v.prerelease.isEmpty && !includePrerelease {
                let hasSameTuplePre = comparators.contains { c in
                    !c.target.prerelease.isEmpty
                        && c.target.major == v.major
                        && c.target.minor == v.minor
                        && c.target.patch == v.patch
                }
                if !hasSameTuplePre { continue }
            }
            matched = true
        }
        return matched
    }
}

// MARK: - Descriptors and bindings

public struct SpiExecConfig: Codable, Equatable, Sendable {
    public let command: String
    public let args: [String]?
    public let timeoutMs: Int?

    public init(command: String, args: [String]? = nil, timeoutMs: Int? = nil) {
        self.command = command
        self.args = args
        self.timeoutMs = timeoutMs
    }
}

public struct SpiStateConfig: Codable, Equatable, Sendable {
    public let path: String?
    public let registryFile: String?

    public init(path: String? = nil, registryFile: String? = nil) {
        self.path = path
        self.registryFile = registryFile
    }

    public var effectivePath: String? {
        if let path, !path.isEmpty { return path }
        if let registryFile, !registryFile.isEmpty { return registryFile }
        return nil
    }
}

public struct SpiHybridTransports: Codable, Equatable, Sendable {
    public let state: SpiStateConfig?
    public let exec: SpiExecConfig?

    public init(state: SpiStateConfig? = nil, exec: SpiExecConfig? = nil) {
        self.state = state
        self.exec = exec
    }
}

public struct SpiHealthConfig: Codable, Equatable, Sendable {
    public let mode: String
    public let path: String?

    public init(mode: String, path: String? = nil) {
        self.mode = mode
        self.path = path
    }
}

public struct SpiProviderDescriptor: Codable, Equatable, Sendable {
    public let spiVersion: String?
    public let contract: String
    public let contractVersion: String
    public let id: String
    public let enabled: Bool?
    public let priority: Int?
    public let features: [String]?
    public let transport: String
    public let staticPayload: SpiJsonValue?
    public let state: SpiStateConfig?
    public let exec: SpiExecConfig?
    public let transports: SpiHybridTransports?
    public let opRouting: [String: [String]]?
    public let health: SpiHealthConfig?

    public init(
        spiVersion: String? = nil,
        contract: String,
        contractVersion: String,
        id: String,
        enabled: Bool? = nil,
        priority: Int? = nil,
        features: [String]? = nil,
        transport: String,
        staticPayload: SpiJsonValue? = nil,
        state: SpiStateConfig? = nil,
        exec: SpiExecConfig? = nil,
        transports: SpiHybridTransports? = nil,
        opRouting: [String: [String]]? = nil,
        health: SpiHealthConfig? = nil
    ) {
        self.spiVersion = spiVersion
        self.contract = contract
        self.contractVersion = contractVersion
        self.id = id
        self.enabled = enabled
        self.priority = priority
        self.features = features
        self.transport = transport
        self.staticPayload = staticPayload
        self.state = state
        self.exec = exec
        self.transports = transports
        self.opRouting = opRouting
        self.health = health
    }

    public enum CodingKeys: String, CodingKey {
        case spiVersion, contract, contractVersion, id, enabled, priority, features, transport
        case staticPayload = "static"
        case state, exec, transports, opRouting, health
    }

    public var isEnabled: Bool { enabled ?? true }
    public var effectivePriority: Int { priority ?? 100 }
    public var effectiveFeatures: [String] { features ?? [] }
}

public struct SpiBindingEntry: Codable, Equatable, Sendable {
    public let provider: String?
    public let preferred: [String]?
    public let contractRange: String?
    public let order: [String]?
    public let disabled: [String]?
}

public struct SpiWorkspaceBindingsFile: Codable, Equatable, Sendable {
    public let spiVersion: String?
    public let bindings: [String: SpiBindingEntry]?
}

public struct SpiUserBindingsFile: Codable, Equatable, Sendable {
    public let spiVersion: String?
    public let contracts: [String: SpiBindingEntry]?
}

public struct SpiSelectionPlan: Equatable, Sendable {
    public let contract: String
    public let cardinality: String
    public let tier: String
    public let directive: String
    public let selected: [SpiProviderDescriptor]
}

// MARK: - Injectable Transport Layer

public protocol SpiTransport: Sendable {
    func invoke(descriptor: SpiProviderDescriptor, op: String, params: [String: SpiJsonValue]) throws -> SpiWireResponse
}

/// In-process values only. Executable and state metadata are inert wire fields.
public struct SpiDefaultTransport: SpiTransport {
    public init() {}

    public func invoke(descriptor: SpiProviderDescriptor, op: String, params: [String: SpiJsonValue]) throws -> SpiWireResponse {
        guard descriptor.transport == "static", let payload = descriptor.staticPayload else {
            throw SpiProviderError(code: "UNAVAILABLE", message: "No injected transport for \(descriptor.id)")
        }
        return SpiWireResponse(
            spi: spiVersion, id: UUID().uuidString, ok: true, provider: descriptor.id,
            contractVersion: descriptor.contractVersion, result: payload
        )
    }
}

/// Immutable, caller-supplied provider catalog. Pins map contract IDs to provider IDs.
public struct SpiContainer: Sendable {
    let providers: [SpiProviderDescriptor]
    let pins: [String: String]
    public let transport: any SpiTransport

    public init(
        providers: [SpiProviderDescriptor] = [],
        pins: [String: String] = [:],
        transport: any SpiTransport = SpiDefaultTransport()
    ) {
        self.providers = providers
        self.pins = pins
        self.transport = transport
    }

    public static func contractToEnvVar(_ contract: String) -> String {
        let upper = contract.uppercased()
        var out = ""
        var prevUnderscore = false
        for ch in upper {
            if ch.isASCII && (ch.isLetter || ch.isNumber) {
                out.append(ch)
                prevUnderscore = false
            } else if !prevUnderscore {
                out.append("_")
                prevUnderscore = true
            }
        }
        let trimmed = out.trimmingCharacters(in: CharacterSet(charactersIn: "_"))
        return "HARNESS_SPI_\(trimmed)_PROVIDER"
    }

    public static func contractDirName(_ contract: String) -> String {
        contract.replacingOccurrences(of: "/", with: "__")
    }

    public func resolve(
        contract: String,
        cardinality: String = "singleton",
        contractRange: String? = nil,
        requiredFeatures: [String] = []
    ) -> SpiSelectionPlan {
        SpiContractPlanHelper.resolve(
            contract: contract, cardinality: cardinality, range: contractRange ?? "*",
            requiredFeatures: requiredFeatures, container: self, injectedProviders: nil,
            explicitProvider: nil
        )
    }

    public func invokeSingleton(
        contract: String,
        op: String,
        params: [String: SpiJsonValue] = [:],
        contractRange: String? = nil,
        requiredFeatures: [String] = []
    ) throws -> SpiWireResponse {
        let plan = resolve(contract: contract, cardinality: "singleton", contractRange: contractRange, requiredFeatures: requiredFeatures)
        guard let provider = plan.selected.first else {
            throw SpiProviderError(code: "UNAVAILABLE", message: "No eligible provider for \(contract)")
        }
        return try transport.invoke(descriptor: provider, op: op, params: params)
    }
}

// MARK: - NDJSON Framing

public enum SpiNdjson {
    public static func parseResponses(_ rawChunk: String) throws -> [SpiWireResponse] {
        let decoder = JSONDecoder()
        var out: [SpiWireResponse] = []
        for line in rawChunk.split(whereSeparator: \.isNewline) {
            let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.isEmpty { continue }
            let resp = try decoder.decode(SpiWireResponse.self, from: Data(trimmed.utf8))
            out.append(resp)
        }
        return out
    }
}

// MARK: - Pipeline & Collection Strategies

public struct SpiPipelineStage: Codable, Equatable, Sendable {
    public let id: String
    public let ok: Bool
    public let decision: String?
    public let reason: String?
    public let ruleId: String?
    public let errorCode: String?
    public let errorMessage: String?
}

public struct SpiPipelineResult: Equatable, Sendable {
    public let shortCircuited: Bool
    public let decision: String
    public let executedCount: Int
    public let failClosed: Bool
}

public enum SpiPipeline {
    public static func executeFailFastDeny(stages: [SpiPipelineStage], failMode: String = "fail-closed") -> SpiPipelineResult {
        var decision = "allow"
        var executed = 0
        for stage in stages {
            executed += 1
            if !stage.ok {
                if failMode == "fail-closed" {
                    return SpiPipelineResult(shortCircuited: true, decision: "deny", executedCount: executed, failClosed: true)
                }
                continue
            }
            if stage.decision == "deny" {
                return SpiPipelineResult(shortCircuited: true, decision: "deny", executedCount: executed, failClosed: false)
            }
            if stage.decision == "ask" && decision == "allow" {
                decision = "ask"
            }
        }
        return SpiPipelineResult(shortCircuited: false, decision: decision, executedCount: executed, failClosed: false)
    }
}

public struct SpiCollectionContributor: Codable, Equatable, Sendable {
    public let id: String
    public let ok: Bool
    public let items: [String]?
    public let errorCode: String?
}

public struct SpiCollectionResult: Equatable, Sendable {
    public let ok: Bool
    public let successIds: [String]
    public let errorIds: [String]
}

public enum SpiCollection {
    public static func executeIsolated(contributors: [SpiCollectionContributor]) -> SpiCollectionResult {
        var successIds: [String] = []
        var errorIds: [String] = []
        for c in contributors {
            if c.ok {
                successIds.append(c.id)
            } else {
                errorIds.append(c.id)
            }
        }
        return SpiCollectionResult(ok: !successIds.isEmpty || errorIds.isEmpty, successIds: successIds, errorIds: errorIds)
    }
}

public typealias SpiOpHandler = @Sendable ([String: SpiJsonValue]) throws -> SpiJsonValue
