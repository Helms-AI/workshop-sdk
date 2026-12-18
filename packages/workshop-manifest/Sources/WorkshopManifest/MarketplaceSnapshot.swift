import Foundation

/// This descriptor is regenerated on every restore. It is never a runtime grant.
public struct RuntimeDescriptor: Equatable, Sendable {
    public let declaration: PluginDeclaration
    public let bindings: [Discovery.Binding]
}

/// Durable evidence. No resolved bindings, credentials, or previous access decisions.
public struct InstalledMetadata: Codable, Equatable, Sendable {
    fileprivate let bundle: ReleaseBundle
}

/// Pure marketplace validation over caller-authenticated inputs. The caller retains
/// the independent digest selected during review and provides current policy on restart.
public struct MarketplaceSnapshot: Sendable {
    public enum Failure: Error { case denied, changedRelease }
    private let policy: AuthorityPolicy
    private let catalogs: [Discovery.Catalog]
    private let pins: [Discovery.Pin]
    private let providers: [Discovery.Offer]

    public init(
        policy: AuthorityPolicy, catalogs: [Discovery.Catalog],
        pins: [Discovery.Pin], providers: [Discovery.Offer]
    ) {
        self.policy = policy
        self.catalogs = catalogs
        self.pins = pins
        self.providers = providers
    }

    public func install(
        _ candidate: ReleaseBundle, artifact: Data, request: AuthorityRequest,
        expectedDigest: String, at time: Int64
    ) throws -> InstalledMetadata {
        guard request.action == .install else { throw Failure.denied }
        _ = try validate(candidate, artifact: artifact, request: request, expectedDigest: expectedDigest, at: time)
        return InstalledMetadata(bundle: candidate)
    }

    public func restore(
        _ record: InstalledMetadata, artifact: Data, request: AuthorityRequest,
        expectedDigest: String, at time: Int64
    ) throws -> RuntimeDescriptor {
        guard request.action == .enable else { throw Failure.denied }
        return try validate(record.bundle, artifact: artifact, request: request, expectedDigest: expectedDigest, at: time)
    }

    private func validate(
        _ candidate: ReleaseBundle, artifact: Data, request: AuthorityRequest,
        expectedDigest: String, at time: Int64
    ) throws -> RuntimeDescriptor {
        guard ReleaseBundle.digest(candidate.release) == expectedDigest else { throw Failure.changedRelease }
        let trust = ReleaseTrust(publisher: policy.publisher, key: policy.key, policyRevision: policy.policyRevision)
        let verified = try candidate.inspect(artifact: artifact, trust: trust, at: time)
        guard policy.allows(request, for: verified.attestation, at: time) else { throw Failure.denied }
        let bindings = try verified.declaration.discovery.resolve(
            providers: providers, catalogs: catalogs, authorized: pins
        )
        return RuntimeDescriptor(declaration: verified.declaration, bindings: bindings)
    }
}
