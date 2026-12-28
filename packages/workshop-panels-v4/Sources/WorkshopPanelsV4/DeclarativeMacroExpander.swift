import Foundation

// MARK: - Tier A OpenUI Template AST (`workshop-openui-template@1`)

/// Hard expansion ceilings enforced across every Tier A declarative macro invocation.
public struct OpenUITemplateLimits: Sendable, Equatable, Codable {
    public static let hardMaxDepth = 16
    public static let hardMaxExpandedNodes = 256
    public static let hardMaxRepeatItems = 64
    public static let hardMaxStringBytes = 4096

    public let maxDepth: Int
    public let maxExpandedNodes: Int
    public let maxRepeatItems: Int
    public let maxStringBytes: Int

    public init(
        maxDepth: Int = hardMaxDepth,
        maxExpandedNodes: Int = hardMaxExpandedNodes,
        maxRepeatItems: Int = hardMaxRepeatItems,
        maxStringBytes: Int = hardMaxStringBytes
    ) {
        self.maxDepth = maxDepth
        self.maxExpandedNodes = maxExpandedNodes
        self.maxRepeatItems = maxRepeatItems
        self.maxStringBytes = maxStringBytes
    }

    private enum CodingKeys: String, CodingKey {
        case maxDepth, maxExpandedNodes, maxRepeatItems, maxStringBytes
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.maxDepth = try container.decodeIfPresent(Int.self, forKey: .maxDepth) ?? Self.hardMaxDepth
        self.maxExpandedNodes = try container.decodeIfPresent(Int.self, forKey: .maxExpandedNodes) ?? Self.hardMaxExpandedNodes
        self.maxRepeatItems = try container.decodeIfPresent(Int.self, forKey: .maxRepeatItems) ?? Self.hardMaxRepeatItems
        self.maxStringBytes = try container.decodeIfPresent(Int.self, forKey: .maxStringBytes) ?? Self.hardMaxStringBytes
    }

    /// Clamps declared limits strictly within global Workshop hard ceilings.
    public var clamped: OpenUITemplateLimits {
        OpenUITemplateLimits(
            maxDepth: max(1, min(maxDepth, Self.hardMaxDepth)),
            maxExpandedNodes: max(1, min(maxExpandedNodes, Self.hardMaxExpandedNodes)),
            maxRepeatItems: max(1, min(maxRepeatItems, Self.hardMaxRepeatItems)),
            maxStringBytes: max(1, min(maxStringBytes, Self.hardMaxStringBytes))
        )
    }
}

/// Closed prop types supported in Tier A `propsSchema`.
public enum OpenUIPropType: String, Sendable, Equatable, Hashable, Codable, CaseIterable {
    case string
    case int
    case double
    case bool
    case tone
    case array
    case object
}

/// Typed schema declaration for a single template input property.
public struct OpenUIPropFieldSpec: Sendable, Equatable, Codable {
    public let type: OpenUIPropType
    public let required: Bool
    public let defaultValue: PolyglotJSONValue?
    public let enumValues: [PolyglotJSONValue]?
    public let maxLength: Int?
    public let maxItems: Int?
    public let summary: String?

    public init(
        type: OpenUIPropType,
        required: Bool = false,
        defaultValue: PolyglotJSONValue? = nil,
        enumValues: [PolyglotJSONValue]? = nil,
        maxLength: Int? = nil,
        maxItems: Int? = nil,
        summary: String? = nil
    ) {
        self.type = type
        self.required = required
        self.defaultValue = defaultValue
        self.enumValues = enumValues
        self.maxLength = maxLength
        self.maxItems = maxItems
        self.summary = summary
    }

    private enum CodingKeys: String, CodingKey {
        case type
        case required
        case defaultValue = "default"
        case enumValues
        case maxLength
        case maxItems
        case summary
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.type = try container.decode(OpenUIPropType.self, forKey: .type)
        self.required = try container.decodeIfPresent(Bool.self, forKey: .required) ?? false
        self.defaultValue = try container.decodeIfPresent(PolyglotJSONValue.self, forKey: .defaultValue)
        self.enumValues = try container.decodeIfPresent([PolyglotJSONValue].self, forKey: .enumValues)
        self.maxLength = try container.decodeIfPresent(Int.self, forKey: .maxLength)
        self.maxItems = try container.decodeIfPresent(Int.self, forKey: .maxItems)
        self.summary = try container.decodeIfPresent(String.self, forKey: .summary)
    }
}

/// Named child-slot constraint specification inside `OpenUITemplateDocument.slots`.
public struct OpenUISlotSpec: Sendable, Equatable, Codable {
    public static let hardMaxChildren = 64

    public let maxChildren: Int
    public let allowedKinds: [String]?

    public init(maxChildren: Int = 8, allowedKinds: [String]? = nil) {
        self.maxChildren = max(1, min(maxChildren, Self.hardMaxChildren))
        self.allowedKinds = allowedKinds
    }

    private enum CodingKeys: String, CodingKey {
        case maxChildren, allowedKinds
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let rawMax = try container.decodeIfPresent(Int.self, forKey: .maxChildren) ?? 8
        self.maxChildren = max(1, min(rawMax, Self.hardMaxChildren))
        self.allowedKinds = try container.decodeIfPresent([String].self, forKey: .allowedKinds)
    }
}

/// Helper dynamic coding key for closed AST decoding.
internal struct DynamicASTKey: CodingKey {
    var stringValue: String
    var intValue: Int? { nil }

    init?(stringValue: String) {
        self.stringValue = stringValue
    }

    init?(intValue: Int) {
        return nil
    }
}

/// Closed Predicate AST shared by `$when` and `$cond`.
public indirect enum OpenUIPredicate: Sendable, Equatable, Codable {
    case exists(String)
    case nonEmpty(String)
    case equals(ref: String, value: PolyglotJSONValue)
    case inSet(ref: String, values: [PolyglotJSONValue])
    case gt(ref: String, number: Double)
    case gte(ref: String, number: Double)
    case lt(ref: String, number: Double)
    case lte(ref: String, number: Double)
    case not(OpenUIPredicate)
    case all([OpenUIPredicate])
    case any([OpenUIPredicate])

    private static let maxCompositeClauses = 32

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: DynamicASTKey.self)
        let keys = container.allKeys.map(\.stringValue)
        guard keys.count == 1, let keyName = keys.first, let key = DynamicASTKey(stringValue: keyName) else {
            throw DecodingError.dataCorrupted(
                DecodingError.Context(
                    codingPath: decoder.codingPath,
                    debugDescription: "OpenUIPredicate must contain exactly one closed operator key; found \(keys)."
                )
            )
        }
        switch keyName {
        case "exists":
            self = .exists(try container.decode(String.self, forKey: key))
        case "nonEmpty":
            self = .nonEmpty(try container.decode(String.self, forKey: key))
        case "equals":
            let (ref, value) = try Self.decodeRefAndValue(from: container, key: key)
            self = .equals(ref: ref, value: value)
        case "in":
            let (ref, values) = try Self.decodeRefAndValues(from: container, key: key)
            self = .inSet(ref: ref, values: values)
        case "gt":
            let (ref, num) = try Self.decodeRefAndNumber(from: container, key: key)
            self = .gt(ref: ref, number: num)
        case "gte":
            let (ref, num) = try Self.decodeRefAndNumber(from: container, key: key)
            self = .gte(ref: ref, number: num)
        case "lt":
            let (ref, num) = try Self.decodeRefAndNumber(from: container, key: key)
            self = .lt(ref: ref, number: num)
        case "lte":
            let (ref, num) = try Self.decodeRefAndNumber(from: container, key: key)
            self = .lte(ref: ref, number: num)
        case "not":
            self = .not(try container.decode(OpenUIPredicate.self, forKey: key))
        case "all":
            let list = try container.decode([OpenUIPredicate].self, forKey: key)
            guard list.count <= Self.maxCompositeClauses else {
                throw DecodingError.dataCorruptedError(forKey: key, in: container, debugDescription: "Predicate 'all' exceeds \(Self.maxCompositeClauses) clauses.")
            }
            self = .all(list)
        case "any":
            let list = try container.decode([OpenUIPredicate].self, forKey: key)
            guard list.count <= Self.maxCompositeClauses else {
                throw DecodingError.dataCorruptedError(forKey: key, in: container, debugDescription: "Predicate 'any' exceeds \(Self.maxCompositeClauses) clauses.")
            }
            self = .any(list)
        default:
            throw DecodingError.dataCorruptedError(
                forKey: key,
                in: container,
                debugDescription: "Unknown closed predicate operator '\(keyName)'."
            )
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: DynamicASTKey.self)
        func key(_ name: String) -> DynamicASTKey { DynamicASTKey(stringValue: name)! }
        switch self {
        case .exists(let path):
            try container.encode(path, forKey: key("exists"))
        case .nonEmpty(let path):
            try container.encode(path, forKey: key("nonEmpty"))
        case .equals(let ref, let value):
            try container.encode([PolyglotJSONValue.string(ref), value], forKey: key("equals"))
        case .inSet(let ref, let values):
            try container.encode([PolyglotJSONValue.string(ref), .array(values)], forKey: key("in"))
        case .gt(let ref, let number):
            try container.encode([PolyglotJSONValue.string(ref), .double(number)], forKey: key("gt"))
        case .gte(let ref, let number):
            try container.encode([PolyglotJSONValue.string(ref), .double(number)], forKey: key("gte"))
        case .lt(let ref, let number):
            try container.encode([PolyglotJSONValue.string(ref), .double(number)], forKey: key("lt"))
        case .lte(let ref, let number):
            try container.encode([PolyglotJSONValue.string(ref), .double(number)], forKey: key("lte"))
        case .not(let inner):
            try container.encode(inner, forKey: key("not"))
        case .all(let items):
            try container.encode(items, forKey: key("all"))
        case .any(let items):
            try container.encode(items, forKey: key("any"))
        }
    }

    private static func decodeRefAndValue(
        from container: KeyedDecodingContainer<DynamicASTKey>,
        key: DynamicASTKey
    ) throws -> (String, PolyglotJSONValue) {
        let raw = try container.decode(PolyglotJSONValue.self, forKey: key)
        if case .array(let pair) = raw, pair.count == 2, let ref = pair[0].stringValue {
            return (ref, pair[1])
        }
        if case .object(let obj) = raw,
           Set(obj.keys) == Set(["ref", "value"]),
           let ref = obj["ref"]?.stringValue,
           let val = obj["value"] {
            return (ref, val)
        }
        throw DecodingError.dataCorruptedError(
            forKey: key,
            in: container,
            debugDescription: "Predicate '\(key.stringValue)' expects [path, value] or { ref, value }."
        )
    }

    private static func decodeRefAndValues(
        from container: KeyedDecodingContainer<DynamicASTKey>,
        key: DynamicASTKey
    ) throws -> (String, [PolyglotJSONValue]) {
        let raw = try container.decode(PolyglotJSONValue.self, forKey: key)
        if case .array(let pair) = raw, pair.count == 2,
           let ref = pair[0].stringValue,
           let arr = pair[1].arrayValue {
            return (ref, arr)
        }
        if case .object(let obj) = raw,
           Set(obj.keys) == Set(["ref", "values"]),
           let ref = obj["ref"]?.stringValue,
           let arr = obj["values"]?.arrayValue {
            return (ref, arr)
        }
        throw DecodingError.dataCorruptedError(
            forKey: key,
            in: container,
            debugDescription: "Predicate 'in' expects [path, [...]] or { ref, values }."
        )
    }

    private static func decodeRefAndNumber(
        from container: KeyedDecodingContainer<DynamicASTKey>,
        key: DynamicASTKey
    ) throws -> (String, Double) {
        let (ref, value) = try decodeRefAndValue(from: container, key: key)
        guard let num = value.doubleValue, num.isFinite else {
            throw DecodingError.dataCorruptedError(
                forKey: key,
                in: container,
                debugDescription: "Numeric predicate '\(key.stringValue)' requires a finite numeric RHS."
            )
        }
        return (ref, num)
    }
}

/// Closed Value Expression AST valid in node string fields and anywhere inside `node.props`.
public indirect enum OpenUIValueExpr: Sendable, Equatable, Codable {
    case literal(PolyglotJSONValue)
    case array([OpenUIValueExpr])
    case object([String: OpenUIValueExpr])
    case ref(path: String, fallback: OpenUIValueExpr?)
    case template(String)
    case mapTone(ref: String, cases: [String: String], defaultTone: String?)
    case cond(predicate: OpenUIPredicate, thenExpr: OpenUIValueExpr, elseExpr: OpenUIValueExpr?)
    case mapArray(sourcePath: String, alias: String, maxItems: Int?, itemExpr: OpenUIValueExpr)

    private struct MapTonePayload: Codable {
        let ref: String
        let cases: [String: String]
        let defaultTone: String?

        private enum CodingKeys: String, CodingKey {
            case ref, cases
            case defaultTone = "default"
        }

        init(ref: String, cases: [String: String], defaultTone: String?) {
            self.ref = ref
            self.cases = cases
            self.defaultTone = defaultTone
        }

        init(from decoder: Decoder) throws {
            let dyn = try decoder.container(keyedBy: DynamicASTKey.self)
            let allowed: Set<String> = ["ref", "cases", "default"]
            for key in dyn.allKeys where !allowed.contains(key.stringValue) {
                throw DecodingError.dataCorruptedError(
                    forKey: key,
                    in: dyn,
                    debugDescription: "Unexpected key '\(key.stringValue)' in $mapTone."
                )
            }
            let container = try decoder.container(keyedBy: CodingKeys.self)
            self.ref = try container.decode(String.self, forKey: .ref)
            self.cases = try container.decode([String: String].self, forKey: .cases)
            self.defaultTone = try container.decodeIfPresent(String.self, forKey: .defaultTone)
        }
    }

    public init(from decoder: Decoder) throws {
        if let container = try? decoder.container(keyedBy: DynamicASTKey.self) {
            let keyNames = Set(container.allKeys.map(\.stringValue))
            let dollarKeys = keyNames.filter { $0.hasPrefix("$") }

            if !dollarKeys.isEmpty {
                if keyNames.contains("$ref") {
                    let allowed: Set<String> = ["$ref", "fallback"]
                    guard keyNames.isSubset(of: allowed) else {
                        throw DecodingError.dataCorrupted(
                            DecodingError.Context(codingPath: decoder.codingPath, debugDescription: "Unexpected keys in $ref expression: \(keyNames).")
                        )
                    }
                    let path = try container.decode(String.self, forKey: DynamicASTKey(stringValue: "$ref")!)
                    let fallback = try container.decodeIfPresent(OpenUIValueExpr.self, forKey: DynamicASTKey(stringValue: "fallback")!)
                    self = .ref(path: path, fallback: fallback)
                    return
                }
                if keyNames.contains("$template") {
                    guard keyNames == ["$template"] else {
                        throw DecodingError.dataCorrupted(
                            DecodingError.Context(codingPath: decoder.codingPath, debugDescription: "Unexpected keys in $template expression: \(keyNames).")
                        )
                    }
                    let raw = try container.decode(String.self, forKey: DynamicASTKey(stringValue: "$template")!)
                    self = .template(raw)
                    return
                }
                if keyNames.contains("$mapTone") {
                    guard keyNames == ["$mapTone"] else {
                        throw DecodingError.dataCorrupted(
                            DecodingError.Context(codingPath: decoder.codingPath, debugDescription: "Unexpected keys in $mapTone expression: \(keyNames).")
                        )
                    }
                    let payload = try container.decode(MapTonePayload.self, forKey: DynamicASTKey(stringValue: "$mapTone")!)
                    self = .mapTone(ref: payload.ref, cases: payload.cases, defaultTone: payload.defaultTone)
                    return
                }
                if keyNames.contains("$cond") {
                    let allowed: Set<String> = ["$cond", "then", "else"]
                    guard keyNames.isSubset(of: allowed), keyNames.contains("then") else {
                        throw DecodingError.dataCorrupted(
                            DecodingError.Context(codingPath: decoder.codingPath, debugDescription: "Invalid $cond expression keys: \(keyNames).")
                        )
                    }
                    let pred = try container.decode(OpenUIPredicate.self, forKey: DynamicASTKey(stringValue: "$cond")!)
                    let thenExpr = try container.decode(OpenUIValueExpr.self, forKey: DynamicASTKey(stringValue: "then")!)
                    let elseExpr = try container.decodeIfPresent(OpenUIValueExpr.self, forKey: DynamicASTKey(stringValue: "else")!)
                    self = .cond(predicate: pred, thenExpr: thenExpr, elseExpr: elseExpr)
                    return
                }
                if keyNames.contains("$mapArray") {
                    let allowed: Set<String> = ["$mapArray", "as", "maxItems", "item"]
                    guard keyNames.isSubset(of: allowed), keyNames.contains("item") else {
                        throw DecodingError.dataCorrupted(
                            DecodingError.Context(codingPath: decoder.codingPath, debugDescription: "Invalid $mapArray expression keys: \(keyNames).")
                        )
                    }
                    let source = try container.decode(String.self, forKey: DynamicASTKey(stringValue: "$mapArray")!)
                    let alias = try container.decodeIfPresent(String.self, forKey: DynamicASTKey(stringValue: "as")!) ?? "item"
                    let maxItems = try container.decodeIfPresent(Int.self, forKey: DynamicASTKey(stringValue: "maxItems")!)
                    let itemExpr = try container.decode(OpenUIValueExpr.self, forKey: DynamicASTKey(stringValue: "item")!)
                    self = .mapArray(sourcePath: source, alias: alias, maxItems: maxItems, itemExpr: itemExpr)
                    return
                }
                throw DecodingError.dataCorrupted(
                    DecodingError.Context(
                        codingPath: decoder.codingPath,
                        debugDescription: "Unknown closed value expression operator(s): \(dollarKeys.sorted())."
                    )
                )
            }

            var map: [String: OpenUIValueExpr] = [:]
            map.reserveCapacity(container.allKeys.count)
            for key in container.allKeys {
                map[key.stringValue] = try container.decode(OpenUIValueExpr.self, forKey: key)
            }
            self = .object(map)
            return
        }

        if var arrayContainer = try? decoder.unkeyedContainer() {
            var items: [OpenUIValueExpr] = []
            while !arrayContainer.isAtEnd {
                items.append(try arrayContainer.decode(OpenUIValueExpr.self))
            }
            self = .array(items)
            return
        }

        let single = try decoder.singleValueContainer()
        let jsonVal = try single.decode(PolyglotJSONValue.self)
        self = .literal(jsonVal)
    }

    public func encode(to encoder: Encoder) throws {
        func key(_ name: String) -> DynamicASTKey { DynamicASTKey(stringValue: name)! }
        switch self {
        case .literal(let value):
            var container = encoder.singleValueContainer()
            try container.encode(value)
        case .array(let items):
            var container = encoder.unkeyedContainer()
            for item in items {
                try container.encode(item)
            }
        case .object(let map):
            var container = encoder.container(keyedBy: DynamicASTKey.self)
            for (k, v) in map {
                try container.encode(v, forKey: key(k))
            }
        case .ref(let path, let fallback):
            var container = encoder.container(keyedBy: DynamicASTKey.self)
            try container.encode(path, forKey: key("$ref"))
            try container.encodeIfPresent(fallback, forKey: key("fallback"))
        case .template(let raw):
            var container = encoder.container(keyedBy: DynamicASTKey.self)
            try container.encode(raw, forKey: key("$template"))
        case .mapTone(let ref, let cases, let defaultTone):
            var container = encoder.container(keyedBy: DynamicASTKey.self)
            try container.encode(MapTonePayload(ref: ref, cases: cases, defaultTone: defaultTone), forKey: key("$mapTone"))
        case .cond(let predicate, let thenExpr, let elseExpr):
            var container = encoder.container(keyedBy: DynamicASTKey.self)
            try container.encode(predicate, forKey: key("$cond"))
            try container.encode(thenExpr, forKey: key("then"))
            try container.encodeIfPresent(elseExpr, forKey: key("else"))
        case .mapArray(let sourcePath, let alias, let maxItems, let itemExpr):
            var container = encoder.container(keyedBy: DynamicASTKey.self)
            try container.encode(sourcePath, forKey: key("$mapArray"))
            try container.encode(alias, forKey: key("as"))
            try container.encodeIfPresent(maxItems, forKey: key("maxItems"))
            try container.encode(itemExpr, forKey: key("item"))
        }
    }
}

/// Element node inside a Tier A `workshop-openui-template@1` AST.
public struct OpenUITemplateElementNode: Sendable, Equatable, Codable {
    public let id: String
    public let kind: String
    public let title: OpenUIValueExpr?
    public let text: OpenUIValueExpr?
    public let tone: OpenUIValueExpr?
    public let binding: PanelProjectionBinding?
    public let command: PanelCommandTrigger?
    public let props: [String: OpenUIValueExpr]?
    public let children: [OpenUITemplateChild]?

    public init(
        id: String,
        kind: String,
        title: OpenUIValueExpr? = nil,
        text: OpenUIValueExpr? = nil,
        tone: OpenUIValueExpr? = nil,
        binding: PanelProjectionBinding? = nil,
        command: PanelCommandTrigger? = nil,
        props: [String: OpenUIValueExpr]? = nil,
        children: [OpenUITemplateChild]? = nil
    ) {
        self.id = id
        self.kind = kind
        self.title = title
        self.text = text
        self.tone = tone
        self.binding = binding
        self.command = command
        self.props = props
        self.children = children
    }

    private enum CodingKeys: String, CodingKey {
        case id, kind, title, text, tone, binding, command, props, children
    }

    public init(from decoder: Decoder) throws {
        let dyn = try decoder.container(keyedBy: DynamicASTKey.self)
        let allowed: Set<String> = ["id", "kind", "title", "text", "tone", "binding", "command", "props", "children"]
        for key in dyn.allKeys where !allowed.contains(key.stringValue) {
            throw DecodingError.dataCorruptedError(
                forKey: key,
                in: dyn,
                debugDescription: "Unexpected key '\(key.stringValue)' in OpenUITemplateElementNode."
            )
        }
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try container.decode(String.self, forKey: .id)
        self.kind = try container.decode(String.self, forKey: .kind)
        self.title = try container.decodeIfPresent(OpenUIValueExpr.self, forKey: .title)
        self.text = try container.decodeIfPresent(OpenUIValueExpr.self, forKey: .text)
        self.tone = try container.decodeIfPresent(OpenUIValueExpr.self, forKey: .tone)
        self.binding = try container.decodeIfPresent(PanelProjectionBinding.self, forKey: .binding)
        self.command = try container.decodeIfPresent(PanelCommandTrigger.self, forKey: .command)
        self.props = try container.decodeIfPresent([String: OpenUIValueExpr].self, forKey: .props)
        self.children = try container.decodeIfPresent([OpenUITemplateChild].self, forKey: .children)
    }
}

/// Structural child combinator inside `OpenUITemplateElementNode.children`.
public indirect enum OpenUITemplateChild: Sendable, Equatable, Codable {
    case node(OpenUITemplateElementNode)
    case when(predicate: OpenUIPredicate, thenChildren: [OpenUITemplateChild], elseChildren: [OpenUITemplateChild])
    case each(sourcePath: String, alias: String, maxItems: Int?, template: [OpenUITemplateChild], empty: [OpenUITemplateChild])
    case slot(name: String, fallback: [OpenUITemplateChild])

    private static func decodeOneOrMany(
        from container: KeyedDecodingContainer<DynamicASTKey>,
        key: DynamicASTKey
    ) throws -> [OpenUITemplateChild] {
        if let list = try? container.decode([OpenUITemplateChild].self, forKey: key) {
            return list
        }
        let single = try container.decode(OpenUITemplateChild.self, forKey: key)
        return [single]
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: DynamicASTKey.self)
        let keyNames = Set(container.allKeys.map(\.stringValue))
        let dollarKeys = keyNames.filter { $0.hasPrefix("$") }

        if !dollarKeys.isEmpty {
            if keyNames.contains("$when") {
                let allowed: Set<String> = ["$when", "then", "else"]
                guard keyNames.isSubset(of: allowed), keyNames.contains("then") else {
                    throw DecodingError.dataCorrupted(
                        DecodingError.Context(codingPath: decoder.codingPath, debugDescription: "Invalid $when combinator keys: \(keyNames).")
                    )
                }
                let pred = try container.decode(OpenUIPredicate.self, forKey: DynamicASTKey(stringValue: "$when")!)
                let thenChildren = try Self.decodeOneOrMany(from: container, key: DynamicASTKey(stringValue: "then")!)
                let elseChildren: [OpenUITemplateChild]
                if keyNames.contains("else") {
                    elseChildren = try Self.decodeOneOrMany(from: container, key: DynamicASTKey(stringValue: "else")!)
                } else {
                    elseChildren = []
                }
                self = .when(predicate: pred, thenChildren: thenChildren, elseChildren: elseChildren)
                return
            }

            if keyNames.contains("$each") {
                let allowed: Set<String> = ["$each", "as", "maxItems", "empty", "template"]
                guard keyNames.isSubset(of: allowed), keyNames.contains("template") else {
                    throw DecodingError.dataCorrupted(
                        DecodingError.Context(codingPath: decoder.codingPath, debugDescription: "Invalid $each combinator keys: \(keyNames).")
                    )
                }
                let source = try container.decode(String.self, forKey: DynamicASTKey(stringValue: "$each")!)
                let alias = try container.decodeIfPresent(String.self, forKey: DynamicASTKey(stringValue: "as")!) ?? "item"
                let maxItems = try container.decodeIfPresent(Int.self, forKey: DynamicASTKey(stringValue: "maxItems")!)
                let template = try Self.decodeOneOrMany(from: container, key: DynamicASTKey(stringValue: "template")!)
                let empty: [OpenUITemplateChild]
                if keyNames.contains("empty") {
                    empty = try Self.decodeOneOrMany(from: container, key: DynamicASTKey(stringValue: "empty")!)
                } else {
                    empty = []
                }
                self = .each(sourcePath: source, alias: alias, maxItems: maxItems, template: template, empty: empty)
                return
            }

            if keyNames.contains("$slot") {
                let allowed: Set<String> = ["$slot", "fallback"]
                guard keyNames.isSubset(of: allowed) else {
                    throw DecodingError.dataCorrupted(
                        DecodingError.Context(codingPath: decoder.codingPath, debugDescription: "Invalid $slot combinator keys: \(keyNames).")
                    )
                }
                let slotName = try container.decode(String.self, forKey: DynamicASTKey(stringValue: "$slot")!)
                let fallback: [OpenUITemplateChild]
                if keyNames.contains("fallback") {
                    fallback = try Self.decodeOneOrMany(from: container, key: DynamicASTKey(stringValue: "fallback")!)
                } else {
                    fallback = []
                }
                self = .slot(name: slotName, fallback: fallback)
                return
            }

            throw DecodingError.dataCorrupted(
                DecodingError.Context(
                    codingPath: decoder.codingPath,
                    debugDescription: "Unknown closed structural combinator(s): \(dollarKeys.sorted())."
                )
            )
        }

        self = .node(try OpenUITemplateElementNode(from: decoder))
    }

    public func encode(to encoder: Encoder) throws {
        func key(_ name: String) -> DynamicASTKey { DynamicASTKey(stringValue: name)! }
        switch self {
        case .node(let element):
            try element.encode(to: encoder)
        case .when(let predicate, let thenChildren, let elseChildren):
            var container = encoder.container(keyedBy: DynamicASTKey.self)
            try container.encode(predicate, forKey: key("$when"))
            try container.encode(thenChildren, forKey: key("then"))
            if !elseChildren.isEmpty {
                try container.encode(elseChildren, forKey: key("else"))
            }
        case .each(let sourcePath, let alias, let maxItems, let template, let empty):
            var container = encoder.container(keyedBy: DynamicASTKey.self)
            try container.encode(sourcePath, forKey: key("$each"))
            try container.encode(alias, forKey: key("as"))
            try container.encodeIfPresent(maxItems, forKey: key("maxItems"))
            try container.encode(template, forKey: key("template"))
            if !empty.isEmpty {
                try container.encode(empty, forKey: key("empty"))
            }
        case .slot(let name, let fallback):
            var container = encoder.container(keyedBy: DynamicASTKey.self)
            try container.encode(name, forKey: key("$slot"))
            if !fallback.isEmpty {
                try container.encode(fallback, forKey: key("fallback"))
            }
        }
    }
}

/// Complete Tier A declarative template document (`schema: "workshop-openui-template@1"`).
public struct OpenUITemplateDocument: Sendable, Equatable, Codable {
    public let schema: String
    public let kind: String
    public let limits: OpenUITemplateLimits?
    public let propsSchema: [String: OpenUIPropFieldSpec]
    public let slots: [String: OpenUISlotSpec]?
    public let root: OpenUITemplateElementNode

    public init(
        schema: String = GenerativeUIPackContractID.templateSchema,
        kind: String,
        limits: OpenUITemplateLimits? = nil,
        propsSchema: [String: OpenUIPropFieldSpec] = [:],
        slots: [String: OpenUISlotSpec]? = nil,
        root: OpenUITemplateElementNode
    ) {
        self.schema = schema
        self.kind = kind
        self.limits = limits
        self.propsSchema = propsSchema
        self.slots = slots
        self.root = root
    }

    private enum CodingKeys: String, CodingKey {
        case schema, kind, limits, propsSchema, slots, root
    }

    public init(from decoder: Decoder) throws {
        let dyn = try decoder.container(keyedBy: DynamicASTKey.self)
        let allowed: Set<String> = ["schema", "kind", "limits", "propsSchema", "slots", "root"]
        for key in dyn.allKeys where !allowed.contains(key.stringValue) {
            throw DecodingError.dataCorruptedError(
                forKey: key,
                in: dyn,
                debugDescription: "Unexpected key '\(key.stringValue)' in OpenUITemplateDocument."
            )
        }
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.schema = try container.decode(String.self, forKey: .schema)
        self.kind = try container.decode(String.self, forKey: .kind)
        self.limits = try container.decodeIfPresent(OpenUITemplateLimits.self, forKey: .limits)
        self.propsSchema = try container.decodeIfPresent([String: OpenUIPropFieldSpec].self, forKey: .propsSchema) ?? [:]
        self.slots = try container.decodeIfPresent([String: OpenUISlotSpec].self, forKey: .slots)
        self.root = try container.decode(OpenUITemplateElementNode.self, forKey: .root)
    }
}

// MARK: - Expansion Budget, Options, Result & Errors

public enum MacroExpansionBudgetKind: String, Sendable, Equatable, Codable {
    case maxDepth
    case maxExpandedNodes
    case maxRepeatItems
    case maxStringBytes
}

/// Shared mutable resource budget threaded across recursive and nested Tier A macro expansions.
public struct MacroExpansionBudget: Sendable, Equatable {
    public let maxDepth: Int
    public let maxExpandedNodes: Int
    public let maxRepeatItems: Int
    public let maxStringBytes: Int
    public private(set) var expandedNodeCount: Int = 0
    public private(set) var maxDepthReached: Int = 0

    public init(limits: OpenUITemplateLimits = .init()) {
        let effective = limits.clamped
        self.maxDepth = effective.maxDepth
        self.maxExpandedNodes = effective.maxExpandedNodes
        self.maxRepeatItems = effective.maxRepeatItems
        self.maxStringBytes = effective.maxStringBytes
    }

    public mutating func enterDepth(_ depth: Int) throws {
        if depth > maxDepth {
            throw MacroExpansionError.budgetExceeded(kind: .maxDepth, limit: maxDepth)
        }
        if depth > maxDepthReached {
            maxDepthReached = depth
        }
    }

    public mutating func recordNode() throws {
        expandedNodeCount += 1
        if expandedNodeCount > maxExpandedNodes {
            throw MacroExpansionError.budgetExceeded(kind: .maxExpandedNodes, limit: maxExpandedNodes)
        }
    }

    public func validateStringBytes(_ text: String) throws {
        if text.utf8.count > maxStringBytes {
            throw MacroExpansionError.budgetExceeded(kind: .maxStringBytes, limit: maxStringBytes)
        }
    }

    public func effectiveRepeatLimit(localMax: Int?) -> Int {
        let clampedLocal = localMax.map { max(1, min($0, OpenUITemplateLimits.hardMaxRepeatItems)) } ?? maxRepeatItems
        return min(clampedLocal, min(maxRepeatItems, OpenUITemplateLimits.hardMaxRepeatItems))
    }
}

public struct MacroExpansionOptions: Sendable, Equatable {
    public let allowGenerativeCanvas: Bool
    public let panelID: String?
    public let revision: Int

    public init(
        allowGenerativeCanvas: Bool = false,
        panelID: String? = nil,
        revision: Int = 1
    ) {
        self.allowGenerativeCanvas = allowGenerativeCanvas
        self.panelID = panelID
        self.revision = max(1, revision)
    }
}

public struct MacroExpansionResult: Sendable, Equatable {
    public let document: PolyglotPanelDocument
    public let expandedNodeCount: Int
    public let maxDepthReached: Int
    public let normalizedProps: [String: PolyglotJSONValue]

    public init(
        document: PolyglotPanelDocument,
        expandedNodeCount: Int,
        maxDepthReached: Int,
        normalizedProps: [String: PolyglotJSONValue]
    ) {
        self.document = document
        self.expandedNodeCount = expandedNodeCount
        self.maxDepthReached = maxDepthReached
        self.normalizedProps = normalizedProps
    }
}

public enum MacroExpansionError: Error, Equatable, Sendable, LocalizedError {
    case unsupportedTemplateSchema(String)
    case invalidTemplateDefinition(String)
    case missingRequiredProp(String)
    case propTypeMismatch(field: String, expected: OpenUIPropType)
    case propEnumViolation(field: String)
    case propMaxLengthExceeded(field: String, actual: Int, limit: Int)
    case propMaxItemsExceeded(field: String, actual: Int, limit: Int)
    case invalidToneValue(String)
    case invalidPathExpression(String)
    case invalidLoopAlias(String)
    case typeMismatch(context: String, expected: String)
    case budgetExceeded(kind: MacroExpansionBudgetKind, limit: Int)
    case macroCycleDetected(kind: String)
    case undeclaredSlot(String)
    case slotChildLimitExceeded(slot: String, actual: Int, limit: Int)
    case slotDisallowedKind(slot: String, kind: String)
    case generativeCanvasNotPermitted(nodeID: String)
    case generativeCanvasPolicyDenied(nodeID: String, reason: String)
    case invalidOutputDocument([String])

    public var errorDescription: String? {
        switch self {
        case .unsupportedTemplateSchema(let schema):
            return "Unsupported template schema '\(schema)'."
        case .invalidTemplateDefinition(let detail):
            return "Invalid template definition: \(detail)"
        case .missingRequiredProp(let field):
            return "Missing required prop '\(field)'."
        case .propTypeMismatch(let field, let expected):
            return "Prop '\(field)' must be of type '\(expected.rawValue)'."
        case .propEnumViolation(let field):
            return "Prop '\(field)' is not an allowed enum value."
        case .propMaxLengthExceeded(let field, let actual, let limit):
            return "Prop '\(field)' length \(actual) exceeds maxLength \(limit)."
        case .propMaxItemsExceeded(let field, let actual, let limit):
            return "Prop '\(field)' item count \(actual) exceeds maxItems \(limit)."
        case .invalidToneValue(let raw):
            return "Invalid PolyglotTone value '\(raw)'."
        case .invalidPathExpression(let path):
            return "Invalid JSON path expression '\(path)'."
        case .invalidLoopAlias(let alias):
            return "Invalid loop alias '\(alias)'."
        case .typeMismatch(let context, let expected):
            return "Type mismatch in \(context): expected \(expected)."
        case .budgetExceeded(let kind, let limit):
            return "Macro expansion exceeded \(kind.rawValue) budget (\(limit))."
        case .macroCycleDetected(let kind):
            return "Recursive macro cycle detected for '\(kind)'."
        case .undeclaredSlot(let slot):
            return "Template references undeclared slot '\(slot)'."
        case .slotChildLimitExceeded(let slot, let actual, let limit):
            return "Slot '\(slot)' received \(actual) children; maximum is \(limit)."
        case .slotDisallowedKind(let slot, let kind):
            return "Slot '\(slot)' does not allow component kind '\(kind)'."
        case .generativeCanvasNotPermitted(let nodeID):
            return "Tier A macro node '\(nodeID)' emitted generativeCanvas without explicit host policy permission."
        case .generativeCanvasPolicyDenied(let nodeID, let reason):
            return "Tier A generativeCanvas node '\(nodeID)' failed offline sandbox policy: \(reason)"
        case .invalidOutputDocument(let errors):
            return "Expanded PolyglotPanelDocument is invalid: \(errors.joined(separator: "; "))"
        }
    }
}

// MARK: - Pure Deterministic Tier A Declarative Macro Expander

/// Pure deterministic, injection-safe Swift AST expander for `workshop-openui-template@1`.
///
/// Guarantees:
/// - Zero JavaScript/code evaluation and zero untrusted regular expressions.
/// - Single-pass left-to-right `$template` scanning (substituted values are never re-parsed).
/// - Strict `propsSchema` validation failing closed on any type, enum, length, or item-count violation.
/// - Shared `MacroExpansionBudget` (`maxDepth <= 16`, `maxExpandedNodes <= 256`, `maxRepeatItems <= 64`, `maxStringBytes <= 4096`).
/// - Cycle detection (`activeMacroKinds`) across nested macros and slots.
/// - Output document verified against `PolyglotPanelDocument.isValid` and Tier A `generativeCanvas` policy.
public enum DeclarativeMacroExpander: Sendable {
    /// Validates and normalizes `rawProps` against `schema`, applying declared defaults and failing closed on violations.
    public static func validateProps(
        _ rawProps: [String: PolyglotJSONValue],
        against schema: [String: OpenUIPropFieldSpec],
        maxStringBytes: Int = OpenUITemplateLimits.hardMaxStringBytes
    ) throws -> [String: PolyglotJSONValue] {
        let clampedStringCap = max(1, min(maxStringBytes, OpenUITemplateLimits.hardMaxStringBytes))
        var normalized: [String: PolyglotJSONValue] = [:]
        normalized.reserveCapacity(schema.count)

        for key in schema.keys.sorted() {
            guard let spec = schema[key] else { continue }
            let supplied = rawProps[key]
            let resolvedValue: PolyglotJSONValue?
            if let supplied, supplied != .null {
                resolvedValue = supplied
            } else if let defaultValue = spec.defaultValue {
                resolvedValue = defaultValue
            } else if spec.required {
                throw MacroExpansionError.missingRequiredProp(key)
            } else {
                resolvedValue = nil
            }

            guard let value = resolvedValue else { continue }
            let validated = try validateSingleProp(
                name: key,
                value: value,
                spec: spec,
                maxStringBytes: clampedStringCap
            )
            normalized[key] = validated
        }

        return normalized
    }

    /// Expands a Tier A `OpenUITemplateDocument` into a validated `PolyglotPanelDocument`.
    public static func expand(
        template: OpenUITemplateDocument,
        invocationNodeID: String,
        props: [String: PolyglotJSONValue] = [:],
        slotChildren: [String: [PolyglotPanelNode]] = [:],
        options: MacroExpansionOptions = .init(),
        templateResolver: ((String) -> OpenUITemplateDocument?)? = nil
    ) throws -> MacroExpansionResult {
        let cleanInvocationID = invocationNodeID.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanInvocationID.isEmpty else {
            throw MacroExpansionError.invalidTemplateDefinition("invocationNodeID must not be empty.")
        }

        var budget = MacroExpansionBudget(limits: template.limits ?? .init())
        var loopCounter = 0
        var activeMacros: Set<String> = [template.kind]

        let (rootNode, normalizedProps) = try expandTemplateInternal(
            template: template,
            invocationNodeID: cleanInvocationID,
            rawProps: props,
            slotChildren: slotChildren,
            depth: 1,
            loopPath: "",
            loopCounter: &loopCounter,
            activeMacros: &activeMacros,
            budget: &budget,
            options: options,
            templateResolver: templateResolver
        )

        try enforceOutputTrustInvariants(rootNode, options: options)

        let panelID = options.panelID ?? "macro.\(template.kind)"
        let document = PolyglotPanelDocument(
            contract: PolyglotPanelContractID.canonical,
            panelID: panelID,
            title: rootNode.title,
            revision: options.revision,
            root: rootNode
        )
        let docErrors = document.validationErrors
        guard docErrors.isEmpty else {
            throw MacroExpansionError.invalidOutputDocument(docErrors)
        }

        return MacroExpansionResult(
            document: document,
            expandedNodeCount: budget.expandedNodeCount,
            maxDepthReached: budget.maxDepthReached,
            normalizedProps: normalizedProps
        )
    }

    // MARK: - Internal Expansion Engine

    private static func expandTemplateInternal(
        template: OpenUITemplateDocument,
        invocationNodeID: String,
        rawProps: [String: PolyglotJSONValue],
        slotChildren: [String: [PolyglotPanelNode]],
        depth: Int,
        loopPath: String,
        loopCounter: inout Int,
        activeMacros: inout Set<String>,
        budget: inout MacroExpansionBudget,
        options: MacroExpansionOptions,
        templateResolver: ((String) -> OpenUITemplateDocument?)?
    ) throws -> (PolyglotPanelNode, [String: PolyglotJSONValue]) {
        guard template.schema == GenerativeUIPackContractID.templateSchema else {
            throw MacroExpansionError.unsupportedTemplateSchema(template.schema)
        }
        guard !template.kind.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw MacroExpansionError.invalidTemplateDefinition("template.kind must not be empty.")
        }

        let normalizedProps = try validateProps(
            rawProps,
            against: template.propsSchema,
            maxStringBytes: budget.maxStringBytes
        )
        let scope: [String: PolyglotJSONValue] = ["props": .object(normalizedProps)]

        let expandedRoot = try expandElementNode(
            template.root,
            template: template,
            invocationNodeID: invocationNodeID,
            scope: scope,
            slotChildren: slotChildren,
            depth: depth,
            loopPath: loopPath,
            loopCounter: &loopCounter,
            activeMacros: &activeMacros,
            budget: &budget,
            options: options,
            templateResolver: templateResolver
        )
        return (expandedRoot, normalizedProps)
    }

    private static func expandElementNode(
        _ element: OpenUITemplateElementNode,
        template: OpenUITemplateDocument,
        invocationNodeID: String,
        scope: [String: PolyglotJSONValue],
        slotChildren: [String: [PolyglotPanelNode]],
        depth: Int,
        loopPath: String,
        loopCounter: inout Int,
        activeMacros: inout Set<String>,
        budget: inout MacroExpansionBudget,
        options: MacroExpansionOptions,
        templateResolver: ((String) -> OpenUITemplateDocument?)?
    ) throws -> PolyglotPanelNode {
        try budget.enterDepth(depth)

        let trimmedID = element.id.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedID.isEmpty else {
            throw MacroExpansionError.invalidTemplateDefinition("Element node id must not be empty.")
        }
        let trimmedKind = element.kind.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedKind.isEmpty else {
            throw MacroExpansionError.invalidTemplateDefinition("Element node '\(trimmedID)' kind must not be empty.")
        }

        let scopedID = "\(invocationNodeID)__\(loopPath)\(trimmedID)"

        let evaluatedTitle = try evaluateOptionalString(element.title, field: "title", scope: scope, depth: depth, budget: &budget)
        let evaluatedText = try evaluateOptionalString(element.text, field: "text", scope: scope, depth: depth, budget: &budget)
        let evaluatedTone = try evaluateOptionalTone(element.tone, scope: scope, depth: depth, budget: &budget)

        var evaluatedProps: [String: PolyglotJSONValue]?
        if let rawProps = element.props, !rawProps.isEmpty {
            var resolved: [String: PolyglotJSONValue] = [:]
            resolved.reserveCapacity(rawProps.count)
            for key in rawProps.keys.sorted() {
                if let expr = rawProps[key] {
                    resolved[key] = try evaluateValueExpr(expr, scope: scope, depth: depth + 1, budget: &budget)
                }
            }
            evaluatedProps = resolved
        }

        // Check if this emitted element invokes another Tier A macro template (cycle-guarded, shared budget).
        if let nestedTemplate = templateResolver?(trimmedKind) {
            if activeMacros.contains(nestedTemplate.kind) {
                throw MacroExpansionError.macroCycleDetected(kind: nestedTemplate.kind)
            }
            var nestedRawProps = evaluatedProps ?? [:]
            if let evaluatedTitle, nestedRawProps["title"] == nil, nestedTemplate.propsSchema["title"] != nil {
                nestedRawProps["title"] = .string(evaluatedTitle)
            }
            if let evaluatedText, nestedRawProps["text"] == nil, nestedTemplate.propsSchema["text"] != nil {
                nestedRawProps["text"] = .string(evaluatedText)
            }
            if let evaluatedTone, nestedRawProps["tone"] == nil, nestedTemplate.propsSchema["tone"] != nil {
                nestedRawProps["tone"] = .string(evaluatedTone.rawValue)
            }

            let expandedDirectChildren = try expandChildList(
                element.children ?? [],
                template: template,
                invocationNodeID: invocationNodeID,
                scope: scope,
                slotChildren: slotChildren,
                depth: depth + 1,
                loopPath: loopPath,
                loopCounter: &loopCounter,
                activeMacros: &activeMacros,
                budget: &budget,
                options: options,
                templateResolver: templateResolver
            )
            let nestedSlots = extractSlotChildren(from: expandedDirectChildren)

            activeMacros.insert(nestedTemplate.kind)
            defer { activeMacros.remove(nestedTemplate.kind) }

            let (nestedNode, _) = try expandTemplateInternal(
                template: nestedTemplate,
                invocationNodeID: scopedID,
                rawProps: nestedRawProps,
                slotChildren: nestedSlots,
                depth: depth + 1,
                loopPath: "",
                loopCounter: &loopCounter,
                activeMacros: &activeMacros,
                budget: &budget,
                options: options,
                templateResolver: templateResolver
            )
            return nestedNode
        }

        try budget.recordNode()

        let expandedChildren: [PolyglotPanelNode]?
        if let rawChildren = element.children {
            let list = try expandChildList(
                rawChildren,
                template: template,
                invocationNodeID: invocationNodeID,
                scope: scope,
                slotChildren: slotChildren,
                depth: depth + 1,
                loopPath: loopPath,
                loopCounter: &loopCounter,
                activeMacros: &activeMacros,
                budget: &budget,
                options: options,
                templateResolver: templateResolver
            )
            expandedChildren = list.isEmpty ? nil : list
        } else {
            expandedChildren = nil
        }

        return PolyglotPanelNode(
            id: scopedID,
            kind: PolyglotPanelComponentKind(rawValue: trimmedKind),
            title: evaluatedTitle,
            text: evaluatedText,
            tone: evaluatedTone,
            binding: element.binding,
            command: element.command,
            props: evaluatedProps,
            children: expandedChildren
        )
    }

    private static func expandChildList(
        _ children: [OpenUITemplateChild],
        template: OpenUITemplateDocument,
        invocationNodeID: String,
        scope: [String: PolyglotJSONValue],
        slotChildren: [String: [PolyglotPanelNode]],
        depth: Int,
        loopPath: String,
        loopCounter: inout Int,
        activeMacros: inout Set<String>,
        budget: inout MacroExpansionBudget,
        options: MacroExpansionOptions,
        templateResolver: ((String) -> OpenUITemplateDocument?)?
    ) throws -> [PolyglotPanelNode] {
        var output: [PolyglotPanelNode] = []
        for child in children {
            switch child {
            case .node(let element):
                let node = try expandElementNode(
                    element,
                    template: template,
                    invocationNodeID: invocationNodeID,
                    scope: scope,
                    slotChildren: slotChildren,
                    depth: depth,
                    loopPath: loopPath,
                    loopCounter: &loopCounter,
                    activeMacros: &activeMacros,
                    budget: &budget,
                    options: options,
                    templateResolver: templateResolver
                )
                output.append(node)

            case .when(let predicate, let thenChildren, let elseChildren):
                let branch = try evaluatePredicate(predicate, scope: scope, depth: depth, budget: &budget)
                    ? thenChildren
                    : elseChildren
                if !branch.isEmpty {
                    let expanded = try expandChildList(
                        branch,
                        template: template,
                        invocationNodeID: invocationNodeID,
                        scope: scope,
                        slotChildren: slotChildren,
                        depth: depth,
                        loopPath: loopPath,
                        loopCounter: &loopCounter,
                        activeMacros: &activeMacros,
                        budget: &budget,
                        options: options,
                        templateResolver: templateResolver
                    )
                    output.append(contentsOf: expanded)
                }

            case .each(let sourcePath, let alias, let localMax, let bodyTemplate, let emptyTemplate):
                try validateLoopAlias(alias)
                let resolved = try resolveScopePath(sourcePath, in: scope)
                let items: [PolyglotJSONValue]
                if let resolved, resolved != .null {
                    guard case .array(let arrayItems) = resolved else {
                        throw MacroExpansionError.typeMismatch(context: "$each(\(sourcePath))", expected: "array")
                    }
                    items = arrayItems
                } else {
                    items = []
                }

                if items.isEmpty {
                    if !emptyTemplate.isEmpty {
                        let fallbackNodes = try expandChildList(
                            emptyTemplate,
                            template: template,
                            invocationNodeID: invocationNodeID,
                            scope: scope,
                            slotChildren: slotChildren,
                            depth: depth,
                            loopPath: loopPath,
                            loopCounter: &loopCounter,
                            activeMacros: &activeMacros,
                            budget: &budget,
                            options: options,
                            templateResolver: templateResolver
                        )
                        output.append(contentsOf: fallbackNodes)
                    }
                    continue
                }

                let repeatLimit = budget.effectiveRepeatLimit(localMax: localMax)
                if items.count > repeatLimit {
                    throw MacroExpansionError.budgetExceeded(kind: .maxRepeatItems, limit: repeatLimit)
                }

                let currentLoopID = loopCounter
                loopCounter += 1

                for (index, item) in items.enumerated() {
                    var childScope = scope
                    childScope["item"] = item
                    childScope[alias] = item
                    childScope["loop"] = .object([
                        "index": .int(index),
                        "position": .int(index + 1),
                        "count": .int(items.count),
                        "first": .bool(index == 0),
                        "last": .bool(index == items.count - 1),
                    ])
                    let nextLoopPath = "\(loopPath)l\(currentLoopID)_\(index)_"
                    let expanded = try expandChildList(
                        bodyTemplate,
                        template: template,
                        invocationNodeID: invocationNodeID,
                        scope: childScope,
                        slotChildren: slotChildren,
                        depth: depth,
                        loopPath: nextLoopPath,
                        loopCounter: &loopCounter,
                        activeMacros: &activeMacros,
                        budget: &budget,
                        options: options,
                        templateResolver: templateResolver
                    )
                    output.append(contentsOf: expanded)
                }

            case .slot(let slotName, let fallback):
                guard let slotSpec = template.slots?[slotName] else {
                    throw MacroExpansionError.undeclaredSlot(slotName)
                }
                let provided = slotChildren[slotName] ?? []
                if provided.isEmpty {
                    if !fallback.isEmpty {
                        let fallbackNodes = try expandChildList(
                            fallback,
                            template: template,
                            invocationNodeID: invocationNodeID,
                            scope: scope,
                            slotChildren: slotChildren,
                            depth: depth,
                            loopPath: loopPath,
                            loopCounter: &loopCounter,
                            activeMacros: &activeMacros,
                            budget: &budget,
                            options: options,
                            templateResolver: templateResolver
                        )
                        output.append(contentsOf: fallbackNodes)
                    }
                    continue
                }

                if provided.count > slotSpec.maxChildren {
                    throw MacroExpansionError.slotChildLimitExceeded(
                        slot: slotName,
                        actual: provided.count,
                        limit: slotSpec.maxChildren
                    )
                }
                let allowedSet = slotSpec.allowedKinds.map(Set.init)
                for (slotIdx, providedChild) in provided.enumerated() {
                    if let allowedSet, !allowedSet.isEmpty, !allowedSet.contains(providedChild.kind.rawValue) {
                        throw MacroExpansionError.slotDisallowedKind(slot: slotName, kind: providedChild.kind.rawValue)
                    }
                    let scopedChild = try ingestSlotSubtree(
                        providedChild,
                        idPrefix: "\(invocationNodeID)__\(loopPath)slot_\(slotName)_\(slotIdx)_",
                        depth: depth,
                        loopCounter: &loopCounter,
                        activeMacros: &activeMacros,
                        budget: &budget,
                        options: options,
                        templateResolver: templateResolver
                    )
                    output.append(scopedChild)
                }
            }
        }
        return output
    }

    private static func ingestSlotSubtree(
        _ node: PolyglotPanelNode,
        idPrefix: String,
        depth: Int,
        loopCounter: inout Int,
        activeMacros: inout Set<String>,
        budget: inout MacroExpansionBudget,
        options: MacroExpansionOptions,
        templateResolver: ((String) -> OpenUITemplateDocument?)?
    ) throws -> PolyglotPanelNode {
        try budget.enterDepth(depth)

        if let nestedTemplate = templateResolver?(node.kind.rawValue) {
            if activeMacros.contains(nestedTemplate.kind) {
                throw MacroExpansionError.macroCycleDetected(kind: nestedTemplate.kind)
            }
            var rawProps = node.props ?? [:]
            if let title = node.title, rawProps["title"] == nil, nestedTemplate.propsSchema["title"] != nil {
                rawProps["title"] = .string(title)
            }
            if let text = node.text, rawProps["text"] == nil, nestedTemplate.propsSchema["text"] != nil {
                rawProps["text"] = .string(text)
            }
            if let tone = node.tone, rawProps["tone"] == nil, nestedTemplate.propsSchema["tone"] != nil {
                rawProps["tone"] = .string(tone.rawValue)
            }
            let nestedSlots = extractSlotChildren(from: node.children ?? [])
            activeMacros.insert(nestedTemplate.kind)
            defer { activeMacros.remove(nestedTemplate.kind) }

            let (expanded, _) = try expandTemplateInternal(
                template: nestedTemplate,
                invocationNodeID: "\(idPrefix)\(node.id)",
                rawProps: rawProps,
                slotChildren: nestedSlots,
                depth: depth,
                loopPath: "",
                loopCounter: &loopCounter,
                activeMacros: &activeMacros,
                budget: &budget,
                options: options,
                templateResolver: templateResolver
            )
            return expanded
        }

        try budget.recordNode()
        if let title = node.title { try budget.validateStringBytes(title) }
        if let text = node.text { try budget.validateStringBytes(text) }

        let children: [PolyglotPanelNode]?
        if let rawChildren = node.children, !rawChildren.isEmpty {
            children = try rawChildren.enumerated().map { idx, child in
                try ingestSlotSubtree(
                    child,
                    idPrefix: "\(idPrefix)\(idx)_",
                    depth: depth + 1,
                    loopCounter: &loopCounter,
                    activeMacros: &activeMacros,
                    budget: &budget,
                    options: options,
                    templateResolver: templateResolver
                )
            }
        } else {
            children = nil
        }

        return PolyglotPanelNode(
            id: "\(idPrefix)\(node.id)",
            kind: node.kind,
            title: node.title,
            text: node.text,
            tone: node.tone,
            binding: node.binding,
            command: node.command,
            props: node.props,
            children: children
        )
    }

    // MARK: - Expression & Predicate Evaluators

    private static func evaluateOptionalString(
        _ expr: OpenUIValueExpr?,
        field: String,
        scope: [String: PolyglotJSONValue],
        depth: Int,
        budget: inout MacroExpansionBudget
    ) throws -> String? {
        guard let expr else { return nil }
        let value = try evaluateValueExpr(expr, scope: scope, depth: depth + 1, budget: &budget)
        switch value {
        case .null:
            return nil
        case .string(let s):
            try budget.validateStringBytes(s)
            return s
        case .int(let i):
            let s = String(i)
            try budget.validateStringBytes(s)
            return s
        case .double(let d):
            let s = String(d)
            try budget.validateStringBytes(s)
            return s
        case .bool(let b):
            return b ? "true" : "false"
        case .array, .object:
            throw MacroExpansionError.typeMismatch(context: field, expected: "string")
        }
    }

    private static func evaluateOptionalTone(
        _ expr: OpenUIValueExpr?,
        scope: [String: PolyglotJSONValue],
        depth: Int,
        budget: inout MacroExpansionBudget
    ) throws -> PolyglotTone? {
        guard let expr else { return nil }
        let value = try evaluateValueExpr(expr, scope: scope, depth: depth + 1, budget: &budget)
        switch value {
        case .null:
            return nil
        case .string(let raw):
            guard let parsed = PolyglotTone.parse(raw) else {
                throw MacroExpansionError.invalidToneValue(raw)
            }
            return parsed
        default:
            throw MacroExpansionError.typeMismatch(context: "tone", expected: "string")
        }
    }

    private static func evaluateValueExpr(
        _ expr: OpenUIValueExpr,
        scope: [String: PolyglotJSONValue],
        depth: Int,
        budget: inout MacroExpansionBudget
    ) throws -> PolyglotJSONValue {
        try budget.enterDepth(depth)

        switch expr {
        case .literal(let val):
            try validateJSONValueStringLimits(val, budget: budget)
            return val

        case .array(let elements):
            var out: [PolyglotJSONValue] = []
            out.reserveCapacity(elements.count)
            for item in elements {
                out.append(try evaluateValueExpr(item, scope: scope, depth: depth + 1, budget: &budget))
            }
            return .array(out)

        case .object(let fields):
            var out: [String: PolyglotJSONValue] = [:]
            out.reserveCapacity(fields.count)
            for key in fields.keys.sorted() {
                if let sub = fields[key] {
                    out[key] = try evaluateValueExpr(sub, scope: scope, depth: depth + 1, budget: &budget)
                }
            }
            return .object(out)

        case .ref(let path, let fallback):
            if let resolved = try resolveScopePath(path, in: scope), resolved != .null {
                try validateJSONValueStringLimits(resolved, budget: budget)
                return resolved
            }
            if let fallback {
                return try evaluateValueExpr(fallback, scope: scope, depth: depth + 1, budget: &budget)
            }
            return .null

        case .template(let pattern):
            let rendered = try renderTemplateSinglePass(pattern, scope: scope, budget: budget)
            return .string(rendered)

        case .mapTone(let refPath, let cases, let defaultToneRaw):
            var validatedCases: [String: PolyglotTone] = [:]
            validatedCases.reserveCapacity(cases.count)
            for (k, rawTone) in cases {
                guard let parsed = PolyglotTone.parse(rawTone) else {
                    throw MacroExpansionError.invalidToneValue(rawTone)
                }
                validatedCases[k] = parsed
            }
            let fallbackTone: PolyglotTone
            if let defaultToneRaw {
                guard let parsedDefault = PolyglotTone.parse(defaultToneRaw) else {
                    throw MacroExpansionError.invalidToneValue(defaultToneRaw)
                }
                fallbackTone = parsedDefault
            } else {
                fallbackTone = .neutral
            }
            let resolved = try resolveScopePath(refPath, in: scope)
            if let key = resolved?.stringValue, let mapped = validatedCases[key] {
                return .string(mapped.rawValue)
            }
            return .string(fallbackTone.rawValue)

        case .cond(let predicate, let thenExpr, let elseExpr):
            if try evaluatePredicate(predicate, scope: scope, depth: depth + 1, budget: &budget) {
                return try evaluateValueExpr(thenExpr, scope: scope, depth: depth + 1, budget: &budget)
            }
            if let elseExpr {
                return try evaluateValueExpr(elseExpr, scope: scope, depth: depth + 1, budget: &budget)
            }
            return .null

        case .mapArray(let sourcePath, let alias, let localMax, let itemExpr):
            try validateLoopAlias(alias)
            let resolved = try resolveScopePath(sourcePath, in: scope)
            let sourceItems: [PolyglotJSONValue]
            if let resolved, resolved != .null {
                guard case .array(let arrayItems) = resolved else {
                    throw MacroExpansionError.typeMismatch(context: "$mapArray(\(sourcePath))", expected: "array")
                }
                sourceItems = arrayItems
            } else {
                sourceItems = []
            }
            let repeatLimit = budget.effectiveRepeatLimit(localMax: localMax)
            if sourceItems.count > repeatLimit {
                throw MacroExpansionError.budgetExceeded(kind: .maxRepeatItems, limit: repeatLimit)
            }

            var mapped: [PolyglotJSONValue] = []
            mapped.reserveCapacity(sourceItems.count)
            for (index, element) in sourceItems.enumerated() {
                var childScope = scope
                childScope["item"] = element
                childScope[alias] = element
                childScope["loop"] = .object([
                    "index": .int(index),
                    "position": .int(index + 1),
                    "count": .int(sourceItems.count),
                    "first": .bool(index == 0),
                    "last": .bool(index == sourceItems.count - 1),
                ])
                let evaluated = try evaluateValueExpr(itemExpr, scope: childScope, depth: depth + 1, budget: &budget)
                mapped.append(evaluated)
            }
            return .array(mapped)
        }
    }

    private static func evaluatePredicate(
        _ predicate: OpenUIPredicate,
        scope: [String: PolyglotJSONValue],
        depth: Int,
        budget: inout MacroExpansionBudget
    ) throws -> Bool {
        try budget.enterDepth(depth)

        switch predicate {
        case .exists(let path):
            if let val = try resolveScopePath(path, in: scope) {
                return val != .null
            }
            return false

        case .nonEmpty(let path):
            guard let val = try resolveScopePath(path, in: scope) else { return false }
            switch val {
            case .string(let s): return !s.isEmpty
            case .array(let arr): return !arr.isEmpty
            case .object(let obj): return !obj.isEmpty
            case .null: return false
            case .int, .double, .bool: return true
            }

        case .equals(let ref, let expected):
            guard let actual = try resolveScopePath(ref, in: scope) else {
                return expected == .null
            }
            return jsonValuesEqual(actual, expected)

        case .inSet(let ref, let allowed):
            guard let actual = try resolveScopePath(ref, in: scope) else { return false }
            return allowed.contains { jsonValuesEqual(actual, $0) }

        case .gt(let ref, let number):
            guard let actual = try resolveScopePath(ref, in: scope)?.doubleValue, actual.isFinite else { return false }
            return actual > number

        case .gte(let ref, let number):
            guard let actual = try resolveScopePath(ref, in: scope)?.doubleValue, actual.isFinite else { return false }
            return actual >= number

        case .lt(let ref, let number):
            guard let actual = try resolveScopePath(ref, in: scope)?.doubleValue, actual.isFinite else { return false }
            return actual < number

        case .lte(let ref, let number):
            guard let actual = try resolveScopePath(ref, in: scope)?.doubleValue, actual.isFinite else { return false }
            return actual <= number

        case .not(let inner):
            return try !evaluatePredicate(inner, scope: scope, depth: depth + 1, budget: &budget)

        case .all(let predicates):
            for clause in predicates {
                if try !evaluatePredicate(clause, scope: scope, depth: depth + 1, budget: &budget) {
                    return false
                }
            }
            return true

        case .any(let predicates):
            for clause in predicates {
                if try evaluatePredicate(clause, scope: scope, depth: depth + 1, budget: &budget) {
                    return true
                }
            }
            return false
        }
    }

    /// Strictly single-pass left-to-right `{{path}}` scanner; substituted values are appended verbatim and NEVER re-parsed.
    private static func renderTemplateSinglePass(
        _ template: String,
        scope: [String: PolyglotJSONValue],
        budget: MacroExpansionBudget
    ) throws -> String {
        try budget.validateStringBytes(template)

        var output = ""
        output.reserveCapacity(min(template.utf8.count, budget.maxStringBytes))

        var cursor = template.startIndex
        while cursor < template.endIndex {
            guard let openRange = template.range(of: "{{", range: cursor..<template.endIndex) else {
                output.append(contentsOf: template[cursor..<template.endIndex])
                try budget.validateStringBytes(output)
                break
            }

            if cursor < openRange.lowerBound {
                output.append(contentsOf: template[cursor..<openRange.lowerBound])
                try budget.validateStringBytes(output)
            }

            let exprStart = openRange.upperBound
            guard let closeRange = template.range(of: "}}", range: exprStart..<template.endIndex) else {
                // No closing delimiter: emit literal remainder without re-parsing.
                output.append(contentsOf: template[openRange.lowerBound..<template.endIndex])
                try budget.validateStringBytes(output)
                break
            }

            let rawPath = String(template[exprStart..<closeRange.lowerBound]).trimmingCharacters(in: .whitespaces)
            if let resolved = try resolveScopePath(rawPath, in: scope), resolved != .null {
                let piece = resolved.displayString
                output.append(piece)
                try budget.validateStringBytes(output)
            }

            // Advance strictly past `}}` in the original template so substituted text is never inspected.
            cursor = closeRange.upperBound
        }

        return output
    }

    // MARK: - Path Normalization, Prop Validation & Output Trust Invariants

    private static func normalizeScopePath(_ rawPath: String) throws -> String {
        let trimmed = rawPath.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed.utf8.count <= 200 else {
            throw MacroExpansionError.invalidPathExpression(rawPath)
        }
        let normalized: String
        if trimmed == "$" || trimmed.hasPrefix("$.") {
            normalized = trimmed
        } else if trimmed.hasPrefix("$") {
            throw MacroExpansionError.invalidPathExpression(rawPath)
        } else {
            normalized = "$." + trimmed
        }

        if normalized == "$" {
            return normalized
        }
        let segments = normalized.dropFirst(2).split(separator: ".", omittingEmptySubsequences: false)
        guard !segments.isEmpty else {
            throw MacroExpansionError.invalidPathExpression(rawPath)
        }
        for segment in segments {
            guard !segment.isEmpty else {
                throw MacroExpansionError.invalidPathExpression(rawPath)
            }
            for scalar in segment.unicodeScalars {
                let ok = (scalar >= "a" && scalar <= "z")
                    || (scalar >= "A" && scalar <= "Z")
                    || (scalar >= "0" && scalar <= "9")
                    || scalar == "_" || scalar == "-"
                if !ok {
                    throw MacroExpansionError.invalidPathExpression(rawPath)
                }
            }
        }
        return normalized
    }

    private static func resolveScopePath(
        _ rawPath: String,
        in scope: [String: PolyglotJSONValue]
    ) throws -> PolyglotJSONValue? {
        let normalized = try normalizeScopePath(rawPath)
        return PolyglotJSONValue.object(scope).resolve(jsonPath: normalized)
    }

    private static func validateLoopAlias(_ alias: String) throws {
        guard !alias.isEmpty, alias.utf8.count <= 48, alias != "props", alias != "loop" else {
            throw MacroExpansionError.invalidLoopAlias(alias)
        }
        var iter = alias.unicodeScalars.makeIterator()
        guard let first = iter.next(),
              (first >= "a" && first <= "z") || (first >= "A" && first <= "Z") || first == "_" else {
            throw MacroExpansionError.invalidLoopAlias(alias)
        }
        while let scalar = iter.next() {
            let ok = (scalar >= "a" && scalar <= "z")
                || (scalar >= "A" && scalar <= "Z")
                || (scalar >= "0" && scalar <= "9")
                || scalar == "_"
            if !ok {
                throw MacroExpansionError.invalidLoopAlias(alias)
            }
        }
    }

    private static func validateSingleProp(
        name: String,
        value: PolyglotJSONValue,
        spec: OpenUIPropFieldSpec,
        maxStringBytes: Int
    ) throws -> PolyglotJSONValue {
        let validated: PolyglotJSONValue
        switch spec.type {
        case .string:
            guard case .string(let s) = value else {
                throw MacroExpansionError.propTypeMismatch(field: name, expected: .string)
            }
            let effectiveMaxLen = min(spec.maxLength ?? OpenUITemplateLimits.hardMaxStringBytes, min(maxStringBytes, OpenUITemplateLimits.hardMaxStringBytes))
            if s.utf8.count > effectiveMaxLen {
                throw MacroExpansionError.propMaxLengthExceeded(field: name, actual: s.utf8.count, limit: effectiveMaxLen)
            }
            validated = .string(s)

        case .int:
            guard case .int(let n) = value else {
                throw MacroExpansionError.propTypeMismatch(field: name, expected: .int)
            }
            validated = .int(n)

        case .double:
            switch value {
            case .double(let d) where d.isFinite:
                validated = .double(d)
            case .int(let i):
                validated = .double(Double(i))
            default:
                throw MacroExpansionError.propTypeMismatch(field: name, expected: .double)
            }

        case .bool:
            guard case .bool(let b) = value else {
                throw MacroExpansionError.propTypeMismatch(field: name, expected: .bool)
            }
            validated = .bool(b)

        case .tone:
            guard case .string(let raw) = value else {
                throw MacroExpansionError.propTypeMismatch(field: name, expected: .tone)
            }
            guard let parsed = PolyglotTone.parse(raw) else {
                throw MacroExpansionError.invalidToneValue(raw)
            }
            validated = .string(parsed.rawValue)

        case .array:
            guard case .array(let items) = value else {
                throw MacroExpansionError.propTypeMismatch(field: name, expected: .array)
            }
            let effectiveMaxItems = min(spec.maxItems ?? OpenUITemplateLimits.hardMaxRepeatItems, OpenUITemplateLimits.hardMaxRepeatItems)
            if items.count > effectiveMaxItems {
                throw MacroExpansionError.propMaxItemsExceeded(field: name, actual: items.count, limit: effectiveMaxItems)
            }
            validated = .array(items)

        case .object:
            guard case .object(let dict) = value else {
                throw MacroExpansionError.propTypeMismatch(field: name, expected: .object)
            }
            validated = .object(dict)
        }

        if let allowed = spec.enumValues, !allowed.isEmpty {
            let matches = allowed.contains { candidate in
                if spec.type == .tone, let cRaw = candidate.stringValue, let cTone = PolyglotTone.parse(cRaw),
                   let vRaw = validated.stringValue, let vTone = PolyglotTone.parse(vRaw) {
                    return cTone == vTone
                }
                return jsonValuesEqual(validated, candidate)
            }
            if !matches {
                throw MacroExpansionError.propEnumViolation(field: name)
            }
        }

        return validated
    }

    private static func validateJSONValueStringLimits(
        _ value: PolyglotJSONValue,
        budget: MacroExpansionBudget
    ) throws {
        switch value {
        case .string(let s):
            try budget.validateStringBytes(s)
        case .array(let arr):
            for item in arr {
                try validateJSONValueStringLimits(item, budget: budget)
            }
        case .object(let dict):
            for v in dict.values {
                try validateJSONValueStringLimits(v, budget: budget)
            }
        case .int, .double, .bool, .null:
            break
        }
    }

    private static func jsonValuesEqual(_ lhs: PolyglotJSONValue, _ rhs: PolyglotJSONValue) -> Bool {
        if let lNum = lhs.doubleValue, let rNum = rhs.doubleValue {
            // Preserve strict distinction between Bool and numeric values (`boolValue` is nil for int/double).
            if lhs.boolValue == nil && rhs.boolValue == nil {
                return lNum == rNum
            }
        }
        return lhs == rhs
    }

    private static func enforceOutputTrustInvariants(
        _ node: PolyglotPanelNode,
        options: MacroExpansionOptions
    ) throws {
        if node.kind == .generativeCanvas {
            guard options.allowGenerativeCanvas else {
                throw MacroExpansionError.generativeCanvasNotPermitted(nodeID: node.id)
            }
            let html = node.props?["html"]?.stringValue ?? node.text ?? ""
            if case .denied(let reason) = GenerativeCanvasPolicy.validate(html: html) {
                throw MacroExpansionError.generativeCanvasPolicyDenied(nodeID: node.id, reason: reason)
            }
        }
        for child in node.children ?? [] {
            try enforceOutputTrustInvariants(child, options: options)
        }
    }

    /// Groups child nodes into named slot buckets (supporting `.slot` wrapper nodes, explicit `props["slot"]`, and `"default"`).
    internal static func extractSlotChildren(from children: [PolyglotPanelNode]) -> [String: [PolyglotPanelNode]] {
        var result: [String: [PolyglotPanelNode]] = [:]
        for child in children {
            if child.kind == .slot {
                let slotName = child.title ?? child.props?["name"]?.stringValue ?? "default"
                result[slotName, default: []].append(contentsOf: child.children ?? [])
            } else if let explicitSlot = child.props?["slot"]?.stringValue, !explicitSlot.isEmpty {
                result[explicitSlot, default: []].append(child)
            } else {
                result["default", default: []].append(child)
            }
        }
        return result
    }
}
