import Foundation
import Testing
import WorkshopMCP

private struct EchoInput: Decodable, Sendable {
    let text: String
    let prefix: String?
}
private struct EchoOutput: Codable, Equatable, Sendable {
    let text: String
    let call: Int
}
private enum TestFailure: Error { case rejected }
@MainActor private final class Fixture {
    var received: [String] = []

    func tool(name: String = "echo", required: [String] = ["text"]) throws -> AuthoringTool {
        try AuthoringTool(name: name, description: "Return text", required: required, optional: ["prefix"]) {
            (input: EchoInput) throws -> EchoOutput in
            if input.text == "offline" { throw AuthoringIssue.unavailable }
            if input.text == "failure" { throw TestFailure.rejected }
            self.received.append(input.text)
            return EchoOutput(text: (input.prefix ?? "") + input.text, call: self.received.count)
        }
    }
}

private struct Reply: Decodable {
    struct Failure: Decodable { let code: Int }
    struct Result: Decodable {
        struct Content: Decodable { let text: String }
        struct Tool: Decodable {
            struct Schema: Decodable {
                struct Field: Decodable { let type: String }
                let properties: [String: Field]
                let required: [String]
                let additionalProperties: Bool
            }
            let name: String
            let inputSchema: Schema
        }
        let protocolVersion: String?
        let tools: [Tool]?
        let isError: Bool?
        let content: [Content]?
        let structuredContent: EchoOutput?
    }
    let error: Failure?
    let result: Result?
}

@MainActor struct AuthoringServerTests {
    private func request(_ server: AuthoringServer, _ method: String, _ params: String = "{}") throws -> Reply {
        let frame = Data(#"{"jsonrpc":"2.0","id":15,"method":"\#(method)","params":\#(params)}"#.utf8)
        let data = try #require(try server.receive(frame))
        #expect(String(decoding: data, as: UTF8.self).contains(#""id":15"#))
        return try JSONDecoder().decode(Reply.self, from: data)
    }

    private func server(_ tools: [AuthoringTool] = []) throws -> AuthoringServer {
        try AuthoringServer(name: "sample", version: "1.0.0", tools: tools)
    }

    private func start(_ server: AuthoringServer, version: String = "2025-06-18") throws {
        let params = #"{"protocolVersion":"\#(version)","clientInfo":{"name":"sample","version":"1"},"capabilities":{}}"#
        let reply = try request(server, "initialize", params)
        #expect(reply.result?.protocolVersion == (version == "unsupported" ? "2025-11-25" : version))
        #expect(try request(server, "initialize", params).error?.code == -32600)
        #expect(try request(server, "tools/list").error?.code == -32002)
        let frame = Data(#"{"jsonrpc":"2.0","method":"notifications/initialized"}"#.utf8)
        #expect(try server.receive(frame) == nil)
    }

    @Test func emptySessionHasNoImplicitRoutes() async throws {
        let first = try server()
        #expect(try request(first, "ping").result != nil)
        #expect(try request(first, "initialize").error?.code == -32602)
        try start(first, version: "unsupported")
        #expect(try request(first, "tools/list").result?.tools?.isEmpty == true)
        #expect(try request(first, "tools/list", #"{"cursor":"other"}"#).error?.code == -32602)
        #expect(try request(first, "tools/call", #"{"name":"missing"}"#).error?.code == -32602)
        #expect(try request(first, "other").error?.code == -32601)
        let ping = Data(#"{"jsonrpc":"2.0","id":"sample-id","method":"ping"}"#.utf8)
        let asyncReply = try await first.receiveAsync(ping)
        let payload = try #require(asyncReply)
        #expect(String(decoding: payload, as: UTF8.self).contains(#""id":"sample-id""#))
    }

    @Test func injectedToolsAreScopedAndTyped() throws {
        let provider = Fixture()
        let first = try server([provider.tool()])
        try start(first)
        let listing = try #require(try request(first, "tools/list").result?.tools)
        #expect(listing.map(\.name) == ["echo"])
        let schema = try #require(listing.first?.inputSchema)
        #expect(schema.properties.mapValues(\.type) == ["text": "string", "prefix": "string"])
        #expect(schema.required == ["text"])
        #expect(!schema.additionalProperties)

        for args in ["{}", #"{"text":3}"#, #"{"text":"ok","extra":"x"}"#] {
            #expect(try request(first, "tools/call", #"{"name":"echo","arguments":\#(args)}"#).error?.code == -32602)
        }
        #expect(provider.received.isEmpty)
        let params = #"{"name":"echo","arguments":{"text":"value","prefix":"Prefix "}}"#
        let echoed = try request(first, "tools/call", params)
        #expect(echoed.result?.isError == false)
        #expect(echoed.result?.structuredContent == EchoOutput(text: "Prefix value", call: 1))
        #expect(try request(first, "tools/call", params).result?.structuredContent?.call == 2)
        let second = try server([Fixture().tool()])
        try start(second)
        #expect(try request(second, "tools/call", params).result?.structuredContent?.call == 1)
        #expect(provider.received == ["value", "value"])
    }

    @Test func providerFailuresAreRedacted() throws {
        let first = try server([Fixture().tool()])
        try start(first)
        for (input, expected) in [("offline", "Provider unavailable"), ("failure", "Tool failed")] {
            let reply = try request(first, "tools/call", #"{"name":"echo","arguments":{"text":"\#(input)"}}"#)
            #expect(reply.result?.isError == true)
            #expect(reply.result?.structuredContent == nil)
            #expect(reply.result?.content?.first?.text == expected)
        }
    }

    @Test func invalidSchemasAndMalformedFramesFailClosed() throws {
        let provider = Fixture()
        #expect(throws: AuthoringIssue.duplicateTool("echo")) { try server([provider.tool(), provider.tool()]) }
        #expect(throws: AuthoringIssue.invalidDefinition) { try provider.tool(name: "bad name") }
        #expect(throws: AuthoringIssue.invalidDefinition) { try provider.tool(required: ["text", "text"]) }
        #expect(throws: AuthoringIssue.invalidDefinition) { try provider.tool(required: ["prefix"]) }
        let first = try server()
        for (frame, code) in [("bad", -32700), ("{}", -32600), (#"{"jsonrpc":"1","method":"ping"}"#, -32600),
                              (#"{"jsonrpc":"2.0","method":"ping","id":null}"#, -32600)] {
            let result = try #require(try first.receive(Data(frame.utf8)))
            #expect(try JSONDecoder().decode(Reply.self, from: result).error?.code == code)
        }
    }
}
