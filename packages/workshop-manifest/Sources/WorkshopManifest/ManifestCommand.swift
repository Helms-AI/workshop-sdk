import CryptoKit
import Foundation

/// Offline adapter. Every path comes from the caller. Never interpret a candidate's
/// entrypoint, repository URL or resource path as an instruction.
package struct ManifestCommand {
    package enum Failure: Error { case usage, invalidFile }
    private struct CatalogInput: Codable {
        let catalogs: [Discovery.Catalog]
        let pins: [Discovery.Pin]
        let providers: [Discovery.Offer]
    }

    package init() {}

    package func run(
        _ arguments: [String], at time: Int64 = Int64(Date().timeIntervalSince1970),
        signingSeed: () throws -> Data = { Data() }
    ) throws -> Data {
        let files = arguments.dropFirst().map { URL(filePath: $0) }
        switch (arguments.first, files.count) {
        case ("validate", 1):
            return try ManifestJSON.encode(PluginDeclaration.read(read(files[0])))
        case ("capabilities", 1):
            return try ManifestJSON.encode(PluginCapabilities(PluginDeclaration.read(read(files[0]))))
        case ("resolve", 2):
            let declaration = try PluginDeclaration.read(read(files[0]))
            let snapshot = try ManifestJSON.decode(CatalogInput.self, from: read(files[1]))
            return try ManifestJSON.encode(declaration.discovery.resolve(
                providers: snapshot.providers, catalogs: snapshot.catalogs, authorized: snapshot.pins
            ))
        case ("migrate", 2):
            let supplement = try PluginDeclaration.read(read(files[1]))
            return try ManifestJSON.encode(PluginDeclaration.migrate(from: read(files[0]), supplement: supplement))
        case ("sign", 4):
            let declaration = try PluginDeclaration.read(read(files[0]))
            let trust = try ManifestJSON.decode(ReleaseTrust.self, from: read(files[2]))
            let signingKey = try Curve25519.Signing.PrivateKey(rawRepresentation: signingSeed())
            let bundle = try ReleaseBundle.sign(
                declaration, artifact: read(files[1], artifact: true), trust: trust, at: time, using: signingKey
            )
            try write(bundle, to: files[3])
            return bundle.release
        case ("verify", 3):
            let directory = files[0]
            guard try directory.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink == false else {
                throw Failure.invalidFile
            }
            let bundle = try ReleaseBundle(
                manifest: read(directory.appending(path: "workshop-plugin.json")),
                capabilities: read(directory.appending(path: "capabilities.json")),
                release: read(directory.appending(path: "release.json"))
            )
            let trust = try ManifestJSON.decode(ReleaseTrust.self, from: read(files[2]))
            _ = try bundle.inspect(artifact: read(files[1], artifact: true), trust: trust, at: time)
            return bundle.release
        default:
            throw Failure.usage
        }
    }

    private func read(_ file: URL, artifact: Bool = false) throws -> Data {
        let values = try file.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey])
        guard values.isRegularFile == true, values.isSymbolicLink == false,
            let size = values.fileSize, artifact || size <= 2_097_152 else { throw Failure.invalidFile }
        return try Data(contentsOf: file, options: .mappedIfSafe)
    }

    private func write(_ bundle: ReleaseBundle, to directory: URL) throws {
        let manager = FileManager.default
        let stage = directory.deletingLastPathComponent().appending(path: UUID().uuidString)
        try manager.createDirectory(at: stage, withIntermediateDirectories: false)
        defer { try? manager.removeItem(at: stage) }
        try bundle.manifest.write(to: stage.appending(path: "workshop-plugin.json"), options: .withoutOverwriting)
        try bundle.capabilities.write(to: stage.appending(path: "capabilities.json"), options: .withoutOverwriting)
        try bundle.release.write(to: stage.appending(path: "release.json"), options: .withoutOverwriting)
        try manager.moveItem(at: stage, to: directory)
    }
}
