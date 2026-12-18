import Foundation
import Testing
@testable import WorkshopManifest

extension ReleaseTests {
    @Test func commandContract() throws {
        let input = try fixture()
        let declaration = try PluginDeclaration.read(input)
        let trust = authority()
        let url = try #require(Bundle.module.url(forResource: "valid", withExtension: "json", subdirectory: "Fixtures"))
        let local = url.path()
        let artifactFile = try #require(Bundle.module.url(forResource: "definition", withExtension: "json", subdirectory: "Fixtures"))
        let root = try #require(ProcessInfo.processInfo.environment["TMPDIR"])
        let scratch = URL(filePath: root).appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: scratch) }
        let keyFile = scratch.appending(path: "authority.json")
        try ManifestJSON.encode(trust).write(to: keyFile)
        let output = scratch.appending(path: "release")
        let cli = ManifestCommand()
        #expect(try cli.run(["validate", local]) == ManifestJSON.encode(declaration))
        #expect(try cli.run(["capabilities", local]) == ManifestJSON.encode(PluginCapabilities(declaration)))
        let arguments = [local, artifactFile.path(), keyFile.path(), output.path()]
        let sign = ["sign"] + arguments
        let verify = ["verify", output.path(), artifactFile.path(), keyFile.path()]
        #expect(throws: (any Error).self) { try cli.run(sign, at: 25) }
        let record = try cli.run(sign, at: 25) { signingKey.rawRepresentation }
        #expect(try cli.run(verify, at: 29) == record)
        #expect(throws: (any Error).self) { try cli.run(sign, at: 25) { signingKey.rawRepresentation } }
        #expect(throws: (any Error).self) { try cli.run(verify, at: 91) }
        #expect(throws: (any Error).self) { try cli.run([]) }
        #expect(throws: (any Error).self) { try cli.run(["validate", scratch.path()]) }
        #expect(throws: (any Error).self) { try cli.run(["migrate", local, local]) }
        try FileManager.default.removeItem(at: output.appending(path: "capabilities.json"))
        try FileManager.default.createSymbolicLink(at: output.appending(path: "capabilities.json"), withDestinationURL: url)
        #expect(throws: (any Error).self) { try cli.run(verify, at: 26) }
    }
}

extension ReleaseTests {
    @Test func sharedDiscoveryExamples() throws {
        let cli = ManifestCommand()
        func path(_ name: String) throws -> String {
            try #require(Bundle.module.url(forResource: name, withExtension: "json", subdirectory: "Fixtures")).path()
        }
        let catalog = try path("catalog")
        let consumer = try path("valid")
        let migrated = try cli.run(["migrate", path("legacy"), consumer])
        #expect(try PluginDeclaration.read(migrated) == PluginDeclaration.read(fixture()))
        let result = try cli.run(["resolve", consumer, catalog])
        let bindings = try ManifestJSON.decode([Discovery.Binding].self, from: result)
        #expect(bindings.first?.fallback == .disabled)
        #expect(try cli.run(["resolve", path("provider"), catalog]) == Data("[]".utf8))
        let preview = try cli.run(["validate", path("prerelease")])
        #expect(try PluginDeclaration.read(preview).version == "1.2.4-rc.1")
        #expect(throws: (any Error).self) { try cli.run(["resolve", path("incompatible"), catalog]) }
        #expect(throws: (any Error).self) { try cli.run(["validate", path("mutable")]) }
    }
}
