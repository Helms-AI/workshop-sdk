import Foundation

fileprivate enum RPCID: Codable {
    case integer(Int), string(String)

    init(from decoder: any Decoder) throws {
        let value = try decoder.singleValueContainer()
        if let integer = try? value.decode(Int.self) { self = .integer(integer) }
        else { self = .string(try value.decode(String.self)) }
    }

    func encode(to encoder: any Encoder) throws {
        var value = encoder.singleValueContainer()
        switch self {
        case .integer(let integer): try value.encode(integer)
        case .string(let string): try value.encode(string)
        }
    }
}

private enum Field: String, CodingKey {
    case id, jsonrpc, method
}

private struct RequestHeader: Decodable {
    let id: RPCID?
    let jsonrpc, method: String

    init(from decoder: any Decoder) throws {
        let fields = try decoder.container(keyedBy: Field.self)
        id = fields.contains(.id) ? try fields.decode(RPCID.self, forKey: .id) : nil
        jsonrpc = try fields.decode(String.self, forKey: .jsonrpc)
        method = try fields.decode(String.self, forKey: .method)
    }
}

private struct RPCParameters<Value: Decodable>: Decodable {
    let params: Value
}

private struct RPCResult<Value: Encodable>: Encodable {
    let jsonrpc: String
    let id: RPCID
    let result: Value

    init(id: RPCID, result: Value) {
        self.id = id
        self.result = result
        jsonrpc = "2.0"
    }
}

private struct RPCFault: Encodable {
    let code: Int
    let message: String
}

private struct RPCError: Encodable {
    let id: RPCID?
    let error: RPCFault

    func encode(to encoder: any Encoder) throws {
        enum Key: String, CodingKey { case jsonrpc, id, error }
        var fields = encoder.container(keyedBy: Key.self)
        try fields.encode("2.0", forKey: .jsonrpc)
        try fields.encode(id, forKey: .id)
        try fields.encode(error, forKey: .error)
    }
}

private struct Object: Codable {
    init() {}
    init(from decoder: any Decoder) throws { _ = try decoder.container(keyedBy: Field.self) }
    func encode(to encoder: any Encoder) throws { _ = encoder.container(keyedBy: Field.self) }
}

private struct ClientInfo: Decodable { let name, version: String }
private struct Initialization: Decodable {
    let protocolVersion: String
    let capabilities: Object
    let clientInfo: ClientInfo
}

private struct ServerInfo: Encodable {
    let name: String
    let version: String
}

private struct Capabilities: Encodable { let tools = Object() }
private struct Initialized: Encodable {
    let protocolVersion: String
    let capabilities: Capabilities
    let serverInfo: ServerInfo
}

private struct StringSchema: Encodable { let type = "string" }
private struct ArgumentSchema: Encodable {
    let type = "object"
    let additionalProperties = false
    let required: [String]
    let properties: [String: StringSchema]

    init(required: [String], optional: [String]) {
        self.required = required
        self.properties = (required + optional).reduce(into: [:]) { fields, key in
            fields[key] = StringSchema()
        }
    }

    enum Key: String, CodingKey { case type, additionalProperties, required, properties }
    func encode(to encoder: any Encoder) throws {
        var fields = encoder.container(keyedBy: Key.self)
        try fields.encode(type, forKey: .type)
        try fields.encode(additionalProperties, forKey: .additionalProperties)
        try fields.encode(required, forKey: .required)
        try fields.encode(properties, forKey: .properties)
    }
}

fileprivate struct ToolDefinition: Encodable {
    let name: String
    let description: String
    let inputSchema: ArgumentSchema
}

private struct Tools: Encodable { let tools: [ToolDefinition] }
private struct Page: Decodable { let cursor: String? }
private struct ListRequest: Decodable { let params: Page? }

private struct ToolCall: Decodable {
    let name: String
    let arguments: [String: String]?
}

private struct TextItem: Encodable {
    let type, text: String
    init(text: String) {
        type = "text"
        self.text = text
    }
}

private struct ToolResult<Value: Encodable>: Encodable {
    let content: [TextItem]
    let isError: Bool
    let structuredContent: Value?
}

public enum AuthoringIssue: Error, Equatable, Sendable {
    case invalidDefinition
    case duplicateTool(String)
    case unavailable
}

private enum InvalidInput: Error { case schemaMismatch }

/// A typed handler with a closed set of required and optional string fields.
/// Throw `AuthoringIssue.unavailable` to report a disconnected provider.
@MainActor public struct AuthoringTool {
    fileprivate let definition: ToolDefinition
    fileprivate let invoke: ([String: String], RPCID) throws -> Data

    public init<Input: Decodable & Sendable, Output: Encodable & Sendable>(
        name: String, description: String, required: [String] = [], optional: [String] = [],
        handle: @escaping @MainActor (Input) throws -> Output
    ) throws {
        let keys = required + optional
        let allowed = Set(keys)
        guard Self.validName(name), !description.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              allowed.count == keys.count, keys.allSatisfy(Self.validName)
        else { throw AuthoringIssue.invalidDefinition }

        let schema = ArgumentSchema(required: required, optional: optional)
        definition = ToolDefinition(name: name, description: description, inputSchema: schema)
        invoke = { arguments, id in
            let provided = Set(arguments.keys)
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
            guard provided.isSubset(of: allowed), provided.isSuperset(of: required),
                  let input = try? JSONDecoder().decode(Input.self, from: encoder.encode(arguments))
            else { throw InvalidInput.schemaMismatch }
            let value = try handle(input)
            let payload = try encoder.encode(value)
            // MCP structured content is a JSON object. Never send invalid structured output.
            _ = try JSONDecoder().decode(Object.self, from: payload)
            let content = [TextItem(text: String(decoding: payload, as: UTF8.self))]
            let result = ToolResult(content: content, isError: false, structuredContent: value)
            return try encoder.encode(RPCResult(id: id, result: result))
        }
    }

    private nonisolated static func validName(_ value: String) -> Bool {
        (1...128).contains(value.utf8.count) && value.utf8.allSatisfy { byte in
            switch byte {
            case 45, 46, 48...57, 65...90, 95, 97...122: true
            default: false
            }
        }
    }
}

/// An in-memory MCP session. Supply one complete JSON-RPC frame per call.
/// Each session starts with exactly the tools passed to its initializer.
@MainActor public final class AuthoringServer {
    private enum State { case new, negotiated, ready }
    private static let supported = ["2025-11-25", "2025-06-18"]
    private var state = State.new
    private let serverInfo: ServerInfo
    private let tools: [AuthoringTool]
    private let decoder = JSONDecoder()
    private let encoder = JSONEncoder()

    public init(name: String, version: String, tools: [AuthoringTool] = []) throws {
        guard !name.isEmpty, !version.isEmpty else { throw AuthoringIssue.invalidDefinition }
        var names = Set<String>()
        for tool in tools where !names.insert(tool.definition.name).inserted {
            throw AuthoringIssue.duplicateTool(tool.definition.name)
        }
        self.tools = tools
        serverInfo = ServerInfo(name: name, version: version)
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
    }

    public func receiveAsync(_ frame: Data) async throws -> Data? {
        try receive(frame)
    }

    public func receive(_ frame: Data) throws -> Data? {
        let header: RequestHeader
        do {
            let request = try decoder.decode(RequestHeader.self, from: frame)
            guard request.jsonrpc == "2.0" else {
                return try failure(nil, -32600, "Invalid request")
            }
            header = request
        } catch {
            // Only fall back to Foundation on decode failure to distinguish malformed JSON (-32700) from wrong envelope (-32600).
            if (try? JSONSerialization.jsonObject(with: frame, options: [.fragmentsAllowed])) != nil {
                return try failure(nil, -32600, "Invalid request")
            }
            return try failure(nil, -32700, "Parse error")
        }
        return try handle(header, frame: frame)
    }

    private func handle(_ header: RequestHeader, frame: Data) throws -> Data? {
        guard let id = header.id else {
            if state == .negotiated, header.method == "notifications/initialized" { state = .ready }
            return nil
        }
        switch header.method {
        case "ping":
            return try result(id, Object())
        case "initialize":
            guard state == .new else { return try failure(id, -32600, "Already initialized") }
            guard let value = parameters(Initialization.self, frame),
                  !value.clientInfo.name.isEmpty, !value.clientInfo.version.isEmpty else {
                return try failure(id, -32602, "Invalid initialization parameters")
            }
            let version = Self.supported.contains(value.protocolVersion) ? value.protocolVersion : Self.supported[0]
            state = .negotiated
            return try result(id, Initialized(protocolVersion: version, capabilities: Capabilities(), serverInfo: serverInfo))
        default:
            guard state == .ready else { return try failure(id, -32002, "Server not initialized") }
            return try dispatch(header.method, id: id, frame: frame)
        }
    }

    private func dispatch(_ method: String, id: RPCID, frame: Data) throws -> Data {
        switch method {
        case "tools/list":
            guard let request = try? decoder.decode(ListRequest.self, from: frame), request.params?.cursor == nil else {
                return try failure(id, -32602, "Invalid tools cursor")
            }
            return try result(id, Tools(tools: tools.map(\.definition)))
        case "tools/call":
            guard let call = parameters(ToolCall.self, frame) else {
                return try failure(id, -32602, "Invalid tool call")
            }
            guard let tool = tools.first(where: { $0.definition.name == call.name }) else {
                return try failure(id, -32602, "Unknown tool")
            }
            do {
                return try tool.invoke(call.arguments ?? [:], id)
            } catch InvalidInput.schemaMismatch {
                return try failure(id, -32602, "Invalid tool arguments")
            } catch AuthoringIssue.unavailable {
                return try toolError(id, "Provider unavailable")
            } catch {
                return try toolError(id, "Tool failed")
            }
        default:
            return try failure(id, -32601, "Method not found")
        }
    }

    private func parameters<Value: Decodable>(_ type: Value.Type, _ frame: Data) -> Value? {
        (try? decoder.decode(RPCParameters<Value>.self, from: frame))?.params
    }

    private func toolError(_ id: RPCID, _ message: String) throws -> Data {
        try result(id, ToolResult<Object>(content: [TextItem(text: message)], isError: true, structuredContent: nil))
    }

    private func result<Value: Encodable>(_ id: RPCID, _ value: Value) throws -> Data {
        try encoder.encode(RPCResult(id: id, result: value))
    }

    private func failure(_ id: RPCID?, _ code: Int, _ message: String) throws -> Data {
        try encoder.encode(RPCError(id: id, error: RPCFault(code: code, message: message)))
    }
}
