import Foundation

// MARK: - Normative Models (@helms-ai/theme-appearance@1)

/// Interface layout density preference.
public enum ThemeInterfaceDensity: String, Codable, Equatable, Hashable, CaseIterable, Sendable {
    case compact
    case standard
    case comfortable
}

/// Appearance scheme reported by a theme pack.
public enum ThemePackColorScheme: String, Codable, Equatable, Hashable, CaseIterable, Sendable {
    case dark
    case light
}

/// Persisted appearance settings for the Workshop workbench.
public struct ThemeAppearanceSettings: Codable, Equatable, Hashable, Sendable {
    public let themeID: String
    public let density: ThemeInterfaceDensity
    public let fontScale: Double
    public let reducedMotion: Bool
    public let highContrast: Bool
    public let matchSystemAppearance: Bool

    public init(
        themeID: String = "helms",
        density: ThemeInterfaceDensity = .standard,
        fontScale: Double = 1.0,
        reducedMotion: Bool = false,
        highContrast: Bool = false,
        matchSystemAppearance: Bool = false
    ) {
        self.themeID = themeID
        self.density = density
        self.fontScale = fontScale
        self.reducedMotion = reducedMotion
        self.highContrast = highContrast
        self.matchSystemAppearance = matchSystemAppearance
    }

    public static let `default` = ThemeAppearanceSettings()
}

/// Metadata describing an installed or built-in Helms Design System theme pack.
public struct ThemePackDescriptor: Identifiable, Codable, Equatable, Hashable, Sendable {
    public let id: String
    public let name: String
    public let summary: String
    public let scheme: ThemePackColorScheme
    public let isBuiltIn: Bool
    public let canvasHex: String
    public let surfaceHex: String
    public let accentHex: String
    public let textPrimaryHex: String

    public init(
        id: String,
        name: String,
        summary: String,
        scheme: ThemePackColorScheme,
        isBuiltIn: Bool = true,
        canvasHex: String,
        surfaceHex: String,
        accentHex: String,
        textPrimaryHex: String
    ) {
        self.id = id
        self.name = name
        self.summary = summary
        self.scheme = scheme
        self.isBuiltIn = isBuiltIn
        self.canvasHex = canvasHex
        self.surfaceHex = surfaceHex
        self.accentHex = accentHex
        self.textPrimaryHex = textPrimaryHex
    }
}

/// Semantic preview swatch returned when inspecting a theme pack before applying.
public struct ThemeAppearancePreview: Codable, Equatable, Hashable, Sendable {
    public let themeID: String
    public let resolvedThemeID: String
    public let fallbackApplied: Bool
    public let scheme: ThemePackColorScheme
    public let canvasHex: String
    public let surfaceHex: String
    public let accentHex: String
    public let textPrimaryHex: String

    public init(
        themeID: String,
        resolvedThemeID: String,
        fallbackApplied: Bool,
        scheme: ThemePackColorScheme,
        canvasHex: String,
        surfaceHex: String,
        accentHex: String,
        textPrimaryHex: String
    ) {
        self.themeID = themeID
        self.resolvedThemeID = resolvedThemeID
        self.fallbackApplied = fallbackApplied
        self.scheme = scheme
        self.canvasHex = canvasHex
        self.surfaceHex = surfaceHex
        self.accentHex = accentHex
        self.textPrimaryHex = textPrimaryHex
    }
}

// MARK: - Fail-Open Singleton Port (@helms-ai/theme-appearance@1)

/// Fail-open singleton port over `@helms-ai/theme-appearance@1`.
/// A missing theme pack uses a neutral preview with fallbackApplied set.
public struct ThemeAppearancePort: Sendable {
    public static let contract = "@helms-ai/theme-appearance@1"
    public static let defaultRange = "^1.0.0"

    private struct ThemePacksWire: Decodable {
        let packs: [ThemePackDescriptor]
    }

    private let container: SpiContainer
    private let injectedProviders: [SpiProviderDescriptor]?
    private let explicitProvider: String?
    private let range: String

    public init(
        container: SpiContainer,
        injectedProviders: [SpiProviderDescriptor]? = nil,
        explicitProvider: String? = nil,
        range: String = ThemeAppearancePort.defaultRange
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

    public func getAppearance() -> ThemeAppearanceSettings {
        let plan = activePlan(requiredFeatures: ["getAppearance"])
        if let settings: ThemeAppearanceSettings = try? SpiContractPlanHelper.invokeSingleton(
            plan: plan,
            container: container,
            op: "getAppearance",
            params: [:]
        ) {
            return settings
        }
        return .default
    }

    public func setAppearance(_ settings: ThemeAppearanceSettings) throws -> ThemeAppearanceSettings {
        let plan = activePlan(requiredFeatures: ["setAppearance"])
        let params = try SpiContractPlanHelper.encodeParams(settings)
        guard let updated: ThemeAppearanceSettings = try SpiContractPlanHelper.invokeSingleton(
            plan: plan,
            container: container,
            op: "setAppearance",
            params: params
        ) else {
            throw SpiProviderError(code: "UNBOUND", message: "No provider supports the requested update.")
        }
        return updated
    }

    public func listThemePacks() -> [ThemePackDescriptor] {
        let plan = activePlan(requiredFeatures: ["listThemePacks"])
        if let wire: ThemePacksWire = try? SpiContractPlanHelper.invokeSingleton(
            plan: plan,
            container: container,
            op: "listThemePacks",
            params: [:]
        ) {
            return wire.packs
        }
        return Self.builtInThemePacks
    }

    public func previewTokens(themeID: String) -> ThemeAppearancePreview {
        let plan = activePlan(requiredFeatures: ["previewTokens"])
        if let preview: ThemeAppearancePreview = try? SpiContractPlanHelper.invokeSingleton(
            plan: plan,
            container: container,
            op: "previewTokens",
            params: ["themeID": .string(themeID)]
        ) {
            return preview
        }
        return Self.previewForBuiltIn(themeID: themeID)
    }

    public static func previewForBuiltIn(themeID: String) -> ThemeAppearancePreview {
        ThemeAppearancePreview(
            themeID: themeID, resolvedThemeID: "unavailable", fallbackApplied: true, scheme: .light,
            canvasHex: "#FFFFFF", surfaceHex: "#F2F2F2", accentHex: "#404040", textPrimaryHex: "#111111"
        )
    }

    public static let builtInThemePacks: [ThemePackDescriptor] = []
}
