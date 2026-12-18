import Foundation

// MARK: - Normative Models (@helms-ai/terminal-surface@1)

public enum TerminalSurfaceEngineKind: String, Codable, Equatable, Hashable, CaseIterable, Sendable {
    case ghosttyKit
    case appKitBasic
    case fixture
    case custom
}

public struct TerminalSurfaceCapabilities: Codable, Equatable, Hashable, Sendable {
    public let providerID: String
    public let engineKind: TerminalSurfaceEngineKind
    public let displayName: String
    public let version: String?
    public let gpuAccelerated: Bool
    public let supportsTrueColor: Bool
    public let supportsTextInjection: Bool
    public let supportsThemeSync: Bool

    public init(
        providerID: String,
        engineKind: TerminalSurfaceEngineKind,
        displayName: String,
        version: String? = nil,
        gpuAccelerated: Bool = false,
        supportsTrueColor: Bool = true,
        supportsTextInjection: Bool = false,
        supportsThemeSync: Bool = true
    ) {
        self.providerID = providerID
        self.engineKind = engineKind
        self.displayName = displayName
        self.version = version
        self.gpuAccelerated = gpuAccelerated
        self.supportsTrueColor = supportsTrueColor
        self.supportsTextInjection = supportsTextInjection
        self.supportsThemeSync = supportsThemeSync
    }
}

public struct TerminalSurfaceHealth: Codable, Equatable, Hashable, Sendable {
    public let ready: Bool
    public let engineKind: TerminalSurfaceEngineKind
    public let summary: String
    public let fallbackReason: String?

    public init(
        ready: Bool,
        engineKind: TerminalSurfaceEngineKind,
        summary: String,
        fallbackReason: String? = nil
    ) {
        self.ready = ready
        self.engineKind = engineKind
        self.summary = summary
        self.fallbackReason = fallbackReason
    }
}

public struct TerminalSurfaceThemeTokens: Codable, Equatable, Hashable, Sendable {
    public let themeID: String
    public let backgroundHex: String
    public let foregroundHex: String
    public let cursorHex: String
    public let selectionHex: String

    public init(
        themeID: String,
        backgroundHex: String,
        foregroundHex: String,
        cursorHex: String,
        selectionHex: String
    ) {
        self.themeID = themeID
        self.backgroundHex = backgroundHex
        self.foregroundHex = foregroundHex
        self.cursorHex = cursorHex
        self.selectionHex = selectionHex
    }
}

// MARK: - Fail-Closed Singleton Port (@helms-ai/terminal-surface@1)

/// Fail-closed singleton port over `@helms-ai/terminal-surface@1`.
public struct TerminalSurfacePort: Sendable {
    public static let contract = "@helms-ai/terminal-surface@1"
    public static let defaultRange = "^1.0.0"

    private let container: SpiContainer
    private let injectedProviders: [SpiProviderDescriptor]?
    private let explicitProvider: String?
    private let range: String

    public init(
        container: SpiContainer,
        injectedProviders: [SpiProviderDescriptor]? = nil,
        explicitProvider: String? = nil,
        range: String = TerminalSurfacePort.defaultRange
    ) {
        self.container = container
        self.injectedProviders = injectedProviders
        self.explicitProvider = explicitProvider
        self.range = range
    }

    public func activePlan(requiredFeatures: [String] = []) -> SpiSelectionPlan {
        SpiContractPlanHelper.resolve(
            contract: Self.contract,
            cardinality: "singleton",
            range: range,
            requiredFeatures: requiredFeatures,
            container: container,
            injectedProviders: injectedProviders,
            explicitProvider: explicitProvider
        )
    }

    public func capabilities() throws -> TerminalSurfaceCapabilities {
        let plan = activePlan(requiredFeatures: ["capabilities"])
        guard let result: TerminalSurfaceCapabilities = try SpiContractPlanHelper.invokeSingleton(
            plan: plan,
            container: container,
            op: "capabilities",
            params: [:]
        ) else {
            throw SpiProviderError(code: "UNBOUND", message: "No @helms-ai/terminal-surface@1 provider is bound.")
        }
        return result
    }

    public func health() throws -> TerminalSurfaceHealth {
        let plan = activePlan(requiredFeatures: ["health"])
        guard let result: TerminalSurfaceHealth = try SpiContractPlanHelper.invokeSingleton(
            plan: plan,
            container: container,
            op: "health",
            params: [:]
        ) else {
            throw SpiProviderError(code: "UNBOUND", message: "No @helms-ai/terminal-surface@1 provider is bound.")
        }
        return result
    }

    public func themeTokens(themeID: String) throws -> TerminalSurfaceThemeTokens {
        let plan = activePlan(requiredFeatures: ["themeTokens"])
        guard let result: TerminalSurfaceThemeTokens = try SpiContractPlanHelper.invokeSingleton(
            plan: plan,
            container: container,
            op: "themeTokens",
            params: ["themeID": .string(themeID)]
        ) else {
            throw SpiProviderError(code: "UNBOUND", message: "No @helms-ai/terminal-surface@1 provider supports themeTokens.")
        }
        return result
    }
}
