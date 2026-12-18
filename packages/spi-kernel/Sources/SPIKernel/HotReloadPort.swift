import Foundation

/// Kind of hot-reloadable build artifact signaled across `ade/hot-reload@1`.
/// Designed to support both staged app handoffs today and in-place `.dylib` / detached-core
/// hot swaps without changing UI consumers.
public enum HotReloadArtifactKind: String, Codable, Sendable, Equatable, Hashable {
    case nativeApp
    case uiDylib
    case pluginDylib
    case coreDaemon
    case workbenchBundle
}

/// Strictly typed EIP Envelope emitted by a build watcher or core daemon when a new artifact is ready.
public struct HotReloadUpdateSignal: Codable, Sendable, Equatable, Hashable, Identifiable {
    public let buildID: String
    public let kind: HotReloadArtifactKind
    public let artifactPath: String
    public let changedModules: [String]
    public let builtAt: Date
    public let requiresProcessRestart: Bool

    public var id: String { buildID }

    public init(
        buildID: String,
        kind: HotReloadArtifactKind,
        artifactPath: String,
        changedModules: [String] = [],
        builtAt: Date = Date(),
        requiresProcessRestart: Bool = true
    ) {
        self.buildID = buildID
        self.kind = kind
        self.artifactPath = artifactPath
        self.changedModules = changedModules
        self.builtAt = builtAt
        self.requiresProcessRestart = requiresProcessRestart
    }
}

/// Outcome of applying a `HotReloadUpdateSignal` through an `ade/hot-reload@1` provider.
public enum HotReloadApplyResult: Codable, Sendable, Equatable, Hashable {
    case appliedInPlace(modules: [String])
    case relaunched(artifactPath: String)
    case deferred(reason: String)
    case failed(message: String)
}

/// Pluggable Harness SPI provider contract for `ade/hot-reload@1`.
public protocol HotReloadProvider: Sendable {
    var providerID: String { get }
    var priority: Int { get }
    var supportsInPlaceReload: Bool { get }
    func latestSignal() async -> HotReloadUpdateSignal?
    func acknowledge(_ buildID: String) async
    func apply(_ signal: HotReloadUpdateSignal) async -> HotReloadApplyResult
}

/// Priority-ordered, hot-swappable Harness SPI consumer port for `ade/hot-reload@1`.
public actor HotReloadPort {
    public static let contract = "ade/hot-reload@1"

    private var providers: [any HotReloadProvider] = []

    public init(providers: [any HotReloadProvider] = []) {
        self.providers = providers.sorted { $0.priority > $1.priority }
    }

    public func register(_ provider: any HotReloadProvider) {
        providers.removeAll { $0.providerID == provider.providerID }
        providers.append(provider)
        providers.sort { $0.priority > $1.priority }
    }

    public func unregister(providerID: String) {
        providers.removeAll { $0.providerID == providerID }
    }

    public var activeProviderID: String? {
        providers.first?.providerID
    }

    public func pollLatestSignal() async -> HotReloadUpdateSignal? {
        for provider in providers {
            if let signal = await provider.latestSignal() {
                return signal
            }
        }
        return nil
    }

    public func acknowledge(_ buildID: String) async {
        for provider in providers {
            await provider.acknowledge(buildID)
        }
    }

    public func apply(_ signal: HotReloadUpdateSignal) async -> HotReloadApplyResult {
        guard let provider = providers.first else {
            return .failed(message: "No \(Self.contract) provider registered.")
        }
        return await provider.apply(signal)
    }
}
