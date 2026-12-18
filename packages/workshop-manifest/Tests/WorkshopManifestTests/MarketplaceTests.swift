import Foundation
import Testing
@testable import WorkshopManifest

extension ReleaseTests {
    @Test func marketplaceReceiptRechecksPolicyAndCatalogOnRestart() throws {
        let document = try PluginDeclaration.read(fixture("provider"))
        let operation = AuthorityOperation(contractID: "example@0.2", version: "0.2.4", operation: "list")
        let trust = authority(operations: [operation])
        let bundle = try ReleaseBundle.sign(document, artifact: artifact, trust: trust, at: 25, using: signingKey)
        let claim = try bundle.inspect(artifact: artifact, trust: trust, at: 25).attestation
        let actor = AuthorityActor(actorID: "author", organizationID: "org-example", tier: .external)
        let request = AuthorityRequest(actor: actor, action: .install, environment: "preview")
        let enable = AuthorityRequest(actor: actor, action: .enable, environment: "preview")
        let definition = try fixture("definition")
        let catalog = Discovery.Catalog(id: "public", visibility: .public, definitions: [definition])
        let pin = Discovery.Pin(catalogID: catalog.id, visibility: catalog.visibility,
            contract: operation.contractID, contractVersion: operation.version, schemaDigest: ReleaseBundle.digest(definition))
        func snapshot(_ grants: [AuthorityRequest], catalogs: [Discovery.Catalog] = [catalog]) -> MarketplaceSnapshot {
            let records = grants.map { action in
                EntitlementRecord(id: action.action.rawValue, effect: .allow, request: action, release: claim,
                    policyRevision: 9, validFrom: 25, validUntil: 75)
            }
            let policy = AuthorityPolicy(publisher: trust.publisher, key: trust.key, entitlements: records, policyRevision: 9)
            return MarketplaceSnapshot(policy: policy, catalogs: catalogs, pins: [pin], providers: [])
        }
        let cached = try ManifestJSON.decode(ReleaseBundle.self, from: ManifestJSON.encode(bundle))
        let anchor = ReleaseBundle.digest(cached.release)
        let market = snapshot([request, enable])
        let record = try market.install(cached, artifact: artifact, request: request, expectedDigest: anchor, at: 26)
        let saved = try ManifestJSON.encode(record)
        let restored = try ManifestJSON.decode(InstalledMetadata.self, from: saved)
        let descriptor = try market.restore(restored, artifact: artifact, request: enable, expectedDigest: anchor, at: 30)
        #expect(descriptor.declaration == document)
        #expect(descriptor.bindings.isEmpty)
        #expect(descriptor.declaration.discovery.offers.first?.contractVersion == "0.2.4")
        #expect(throws: (any Error).self) {
            try snapshot([]).install(cached, artifact: artifact, request: request, expectedDigest: anchor, at: 26)
        }
        #expect(throws: (any Error).self) {
            try market.install(cached, artifact: artifact, request: enable, expectedDigest: anchor, at: 26)
        }
        #expect(throws: (any Error).self) {
            try market.restore(restored, artifact: artifact, request: request, expectedDigest: anchor, at: 30)
        }
        #expect(throws: (any Error).self) {
            try market.restore(restored, artifact: artifact, request: enable, expectedDigest: anchor, at: 75)
        }
        #expect(throws: (any Error).self) {
            try market.restore(restored, artifact: artifact, request: enable, expectedDigest: "changed", at: 30)
        }
        #expect(throws: (any Error).self) {
            try snapshot([enable], catalogs: []).restore(restored, artifact: artifact, request: enable, expectedDigest: anchor, at: 30)
        }
    }
}
