import CryptoKit
import Foundation
import Testing
import WorkshopBindings
import WorkshopContracts
import WorkshopManifest

extension BindingTests {
    @Test func bothReviewedDigestsAndTheOriginalReleaseAreRequired() throws {
        let bundle = try release()
        let data = try sign(.init(actions: [action], stages: [screen]), for: bundle)
        let approved = pins(data, bundle)
        let other = try release(at: 24)
        #expect(throws: SignedBindings.Failure.changedRelease) {
            try SignedBindings.verify(data, for: other, artifact: bytes, trust: trust(), pins: approved, at: 26)
        }
        #expect(throws: SignedBindings.Failure.changedRelease) { try verify(data, other) }
        let substitution = try sign(.init(), for: bundle)
        #expect(throws: SignedBindings.Failure.changedBindings) {
            try SignedBindings.verify(substitution, for: bundle, artifact: bytes, trust: trust(), pins: approved, at: 26)
        }
        #expect(throws: SignedBindings.Failure.changedBindings) {
            try SignedBindings.verify(data + Data([32]), for: bundle, artifact: bytes, trust: trust(), pins: approved, at: 26)
        }
        #expect(throws: ReleaseBundle.Failure.mismatch) {
            try SignedBindings.verify(data, for: bundle, artifact: bytes + Data([0]), trust: trust(), pins: approved, at: 26)
        }
        for tampered in [
            ReleaseBundle(manifest: bundle.manifest + Data([32]), capabilities: bundle.capabilities, release: bundle.release),
            ReleaseBundle(manifest: bundle.manifest, capabilities: Data(), release: bundle.release)
        ] {
            #expect(throws: ReleaseBundle.Failure.mismatch) { try verify(data, tampered) }
        }
    }

    @Test func theSamePublisherKeyAndLivePolicyAreRequired() throws {
        let bundle = try release()
        let data = try sign(.init(actions: [action]), for: bundle)
        let wrongKey = Curve25519.Signing.PrivateKey()
        #expect(throws: SignedBindings.Failure.wrongKey) {
            try SignedBindings.sign(.init(), for: bundle, artifact: bytes, trust: trust(), at: 26, using: wrongKey)
        }
        let envelope = try ManifestJSON.decode(SignedRelease.self, from: data)
        let forged = try ManifestJSON.encode(SignedRelease(
            payload: envelope.payload, signature: wrongKey.signature(for: envelope.payload)
        ))
        #expect(throws: SignedBindings.Failure.invalidSignature) { try verify(forged, bundle) }
        for current in [trust(revoked: true), trust(revision: 10)] {
            #expect(throws: ReleaseBundle.Failure.mismatch) {
                try SignedBindings.verify(data, for: bundle, artifact: bytes, trust: current, pins: pins(data, bundle), at: 27)
            }
        }
        for outside in [Int64(24), 90] {
            #expect(throws: ReleaseBundle.Failure.mismatch) {
                try SignedBindings.verify(data, for: bundle, artifact: bytes, trust: trust(), pins: pins(data, bundle), at: outside)
            }
        }
    }

    @Test func strictVersionedPayloadRejectsEvenCorrectlySignedInvalidReferences() throws {
        let bundle = try release()
        let data = try sign(.init(actions: [action], stages: [screen]), for: bundle)
        let envelope = try ManifestJSON.decode(SignedRelease.self, from: data)
        let raw = String(decoding: envelope.payload, as: UTF8.self)
        #expect(raw.contains(SignedBindings.schemaID))
        func replace(_ original: String, _ replacement: String, resign: Bool = true) throws -> Data {
            let modified = Data(raw.replacingOccurrences(of: original, with: replacement).utf8)
            try #require(modified != envelope.payload)
            let signature = try resign ? key.signature(for: modified) : envelope.signature
            return try ManifestJSON.encode(SignedRelease(payload: modified, signature: signature))
        }
        #expect(throws: SignedBindings.Failure.invalidSignature) {
            try verify(replace("Read", "Write", resign: false), bundle)
        }
        #expect(throws: SignedBindings.Failure.unsupportedSchema) {
            try verify(replace("workshop-bindings@1", "workshop-bindings@2"), bundle)
        }
        #expect(throws: SignedBindings.Failure.invalidAction) {
            try verify(replace("fixture", "missing"), bundle)
        }
        #expect(throws: StageBinding.Failure.invalidPanel) {
            try verify(replace("ade/panel@0.1", "ade/panel@9"), bundle)
        }
        #expect(throws: ManifestJSON.Failure.unsupported) {
            try verify(replace(#""offerID":"#, #""exec":"run","offerID":"#), bundle)
        }
        #expect(throws: ManifestJSON.Failure.ambiguous) {
            try verify(replace(#""offerID":"#, #""offerID":"fixture","offerID":"#), bundle)
        }
        #expect(throws: ManifestJSON.Failure.unsupported) {
            try verify(Data(#"{"extra":0,"#.utf8) + data.dropFirst(), bundle)
        }
        #expect(throws: ManifestJSON.Failure.limit) { try verify(Data(repeating: 32, count: 2_097_153), bundle) }
        #expect(throws: DecodingError.self) { try verify(bundle.release, bundle) }
    }
}
