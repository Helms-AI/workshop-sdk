import CryptoKit
import Foundation
import Testing
@testable import WorkshopManifest

struct ReleaseTests {
    let signingKey = Curve25519.Signing.PrivateKey()
    let artifact = Data("opaque artifact bytes".utf8)

    func fixture(_ name: String = "valid") throws -> Data {
        try Data(contentsOf: #require(Bundle.module.url(forResource: name, withExtension: "json", subdirectory: "Fixtures")))
    }

    func authority(
        revoked: Bool = false, revision: UInt64 = 9, operations: [AuthorityOperation] = []
    ) -> ReleaseTrust {
        let publisher = PublisherRecord(
            publisherID: "publisher-example", organizationID: "org-example", namespace: "example",
            tier: .external, audience: .init(tiers: [.external]), allowedOperations: operations,
            policyRevision: 9, validFrom: 10, validUntil: 100
        )
        let key = SigningKeyRecord(
            keyID: "key-1", publicKey: signingKey.publicKey.rawRepresentation.base64EncodedString(),
            publisherID: publisher.publisherID, organizationID: publisher.organizationID,
            pluginID: "example.notes", namespace: "example", channel: "stable", policyRevision: 9,
            validFrom: 20, validUntil: 90, revoked: revoked
        )
        return ReleaseTrust(publisher: publisher, key: key, policyRevision: revision)
    }

    @Test func consumerSurvivesOfflineInstallAndRestart() throws {
        let plugin = try PluginDeclaration.read(fixture())
        let trust = authority()
        let bundle = try ReleaseBundle.sign(plugin, artifact: artifact, trust: trust, at: 25, using: signingKey)
        let entry = try bundle.inspect(artifact: artifact, trust: trust, at: 26)
        #expect(entry.declaration == plugin)
        #expect(entry.attestation.allowedOperations.isEmpty)
        #expect(entry.attestation.validFrom == 25)
        #expect(entry.attestation.validUntil == 90)
        #expect(entry.capabilities.provides.isEmpty)
        #expect(entry.capabilities.consumes.first?.contractRange == "^0.2.0")
        #expect(entry.capabilities.spiVersion == "0.2")
        let persisted = try ManifestJSON.encode(bundle)
        let restored = try ManifestJSON.decode(ReleaseBundle.self, from: persisted)
        #expect(try restored.inspect(artifact: artifact, trust: trust, at: 89) == entry)
        #expect(throws: (any Error).self) { try restored.inspect(artifact: artifact, trust: trust, at: 90) }
        #expect(throws: (any Error).self) { try restored.inspect(artifact: artifact, trust: authority(revoked: true), at: 35) }
        #expect(throws: (any Error).self) { try restored.inspect(artifact: artifact, trust: authority(revision: 10), at: 35) }
    }

    @Test func rejectedBeforeUse() throws {
        let plugin = try PluginDeclaration.read(fixture())
        let trust = authority()
        let bundle = try ReleaseBundle.sign(plugin, artifact: artifact, trust: trust, at: 25, using: signingKey)
        let wrong = Curve25519.Signing.PrivateKey()
        #expect(throws: (any Error).self) {
            try ReleaseBundle.sign(plugin, artifact: artifact, trust: trust, at: 25, using: wrong)
        }
        #expect(throws: (any Error).self) {
            try ReleaseBundle.sign(plugin, artifact: Data(), trust: trust, at: 25, using: signingKey)
        }
        let invalid = Data("tampered".utf8)
        #expect(throws: (any Error).self) { try bundle.inspect(artifact: invalid, trust: trust, at: 26) }
        let pieces = [bundle.manifest, bundle.capabilities, bundle.release]
        for i in pieces.indices {
            var copy = pieces
            copy[i] += Data(" ".utf8)
            if i == 2 {
                let record = try ManifestJSON.decode(SignedRelease.self, from: bundle.release)
                copy[i] = try ManifestJSON.encode(SignedRelease(payload: record.payload, signature: invalid))
            }
            let edited = ReleaseBundle(manifest: copy[0], capabilities: copy[1], release: copy[2])
            #expect(throws: (any Error).self) { try edited.inspect(artifact: artifact, trust: trust, at: 25) }
        }
    }

    @Test func publisherMustOwnEveryOperation() throws {
        let plugin = try PluginDeclaration.read(fixture("provider"))
        #expect(throws: (any Error).self) {
            try ReleaseBundle.sign(plugin, artifact: artifact, trust: authority(), at: 25, using: signingKey)
        }
        let op = AuthorityOperation(contractID: "example@0.2", version: "0.2.4", operation: "list")
        let trust = authority(operations: [op])
        let bundle = try ReleaseBundle.sign(plugin, artifact: artifact, trust: trust, at: 25, using: signingKey)
        let entry = try bundle.inspect(artifact: artifact, trust: trust, at: 26)
        #expect(entry.attestation.allowedOperations == [op])
        #expect(entry.capabilities.provides.first?.contractVersion == "0.2.4")
        let changed = String(decoding: try fixture(), as: UTF8.self).replacingOccurrences(of: "workshop-plugin@2", with: "workshop-plugin@3")
        #expect(throws: (any Error).self) { try PluginDeclaration.read(Data(changed.utf8)) }
    }
}
