import Foundation

/// Where a setting value can live. Resolution order is decided by the host, not by this type.
public enum SettingsScopeID: String, Codable, CaseIterable, Sendable {
    case personal, mac, project, remote, team, github
}

/// Settings tabs. Raw values match the ids used by the Mac sidebar and the web workbench, plus the mounted Assistant tab.
public enum SettingsSectionID: String, Codable, CaseIterable, Identifiable, Sendable {
    case accounts, pool, installers, projects, assistant, voice, companion, typography, notifications
    case general, developer, automation, routing, collaboration, repositories
    /// Pages that turned-on plugins add. The host lists them by plugin ID.
    case plugins

    public var id: String { rawValue }
}

/// A JSON-shaped value that a setting can hold.
public enum SettingValue: Codable, Equatable, Sendable {
    case null
    case bool(Bool)
    case int(Int)
    case double(Double)
    case string(String)
    case array([SettingValue])
    case object([String: SettingValue])

    public init(from decoder: any Decoder) throws {
        let c = try decoder.singleValueContainer()
        if c.decodeNil() { self = .null }
        else if let v = try? c.decode(Bool.self) { self = .bool(v) }
        else if let v = try? c.decode(Int.self) { self = .int(v) }
        else if let v = try? c.decode(Double.self) { self = .double(v) }
        else if let v = try? c.decode(String.self) { self = .string(v) }
        else if let v = try? c.decode([SettingValue].self) { self = .array(v) }
        else if let v = try? c.decode([String: SettingValue].self) { self = .object(v) }
        else { throw DecodingError.dataCorruptedError(in: c, debugDescription: "Unsupported setting value") }
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        switch self {
        case .null: try c.encodeNil()
        case .bool(let v): try c.encode(v)
        case .int(let v): try c.encode(v)
        case .double(let v): try c.encode(v)
        case .string(let v): try c.encode(v)
        case .array(let v): try c.encode(v)
        case .object(let v): try c.encode(v)
        }
    }
}

/// Describes the control a Settings row should render.
public struct SettingControlSchema: Codable, Equatable, Sendable {
    public enum Kind: String, Codable, CaseIterable, Sendable { case toggle, text, number, choice, multiChoice, path, action }
    public struct Option: Codable, Equatable, Sendable {
        public let value: SettingValue
        public let label: String
        public init(value: SettingValue, label: String) { self.value = value; self.label = label }
    }
    public let kind: Kind
    public let options: [Option]
    public let minimum, maximum: Double?
    public init(kind: Kind, options: [Option] = [], minimum: Double? = nil, maximum: Double? = nil) {
        self.kind = kind; self.options = options; self.minimum = minimum; self.maximum = maximum
    }
}

/// Static description of one setting.
public struct SettingSpecDescriptor: Codable, Equatable, Sendable, Identifiable {
    public let id: String
    public let section: SettingsSectionID
    public let title, summary: String
    public let control: SettingControlSchema
    public let defaultValue: SettingValue
    public let scopes: [SettingsScopeID]
    public init(id: String, section: SettingsSectionID, title: String, summary: String,
                control: SettingControlSchema, defaultValue: SettingValue, scopes: [SettingsScopeID]) {
        self.id = id; self.section = section; self.title = title; self.summary = summary
        self.control = control; self.defaultValue = defaultValue; self.scopes = scopes
    }
}

/// The effective value of a setting plus where it came from.
public struct ResolvedSettingValue: Codable, Equatable, Sendable {
    public let settingID: String
    public let value: SettingValue
    /// `nil` means the plugin default supplied the value.
    public let source: SettingsScopeID?
    public let revision: Int
    public let enforced: Bool
    public init(settingID: String, value: SettingValue, source: SettingsScopeID?, revision: Int, enforced: Bool = false) {
        self.settingID = settingID; self.value = value; self.source = source
        self.revision = revision; self.enforced = enforced
    }
}

/// A provider-neutral write request. A `nil` value resets the override in that scope.
public struct PreferenceWriteEnvelope: Codable, Equatable, Sendable {
    public let requestID, idempotencyID, settingID: String
    public let scope: SettingsScopeID
    public let target: String?
    public let value: SettingValue?
    public let expectedRevision: Int
    public init(requestID: String, idempotencyID: String, settingID: String, scope: SettingsScopeID,
                target: String? = nil, value: SettingValue?, expectedRevision: Int) {
        self.requestID = requestID; self.idempotencyID = idempotencyID; self.settingID = settingID
        self.scope = scope; self.target = target; self.value = value; self.expectedRevision = expectedRevision
    }
}
