import Foundation

/// Rendering technology used by a pluggable `ade/companion-character@1` character.
public enum CompanionCharacterRendererKind: String, Codable, Sendable, Equatable, Hashable, CaseIterable {
    /// Procedural / exported 3D mesh rig (SceneKit / USDZ / JSON geometry).
    case mesh3D
    /// Static or animated 2D artwork (PNG, WebP, SVG).
    case image2D
    /// Ordered frame sequence for sprite-sheet animations.
    case spriteFrames
    /// Token-driven SF Symbol / vector mark.
    case vectorSymbol
    /// Custom native SwiftUI / AppKit view factory supplied by a plugin.
    case custom

    public var label: String {
        switch self {
        case .mesh3D: "3D Mesh"
        case .image2D: "2D Image"
        case .spriteFrames: "Sprite Frames"
        case .vectorSymbol: "Vector Symbol"
        case .custom: "Custom Renderer"
        }
    }
}

/// Interactive behaviors supported by a pluggable character.
public enum CompanionCharacterCapability: String, Codable, Sendable, Equatable, Hashable, CaseIterable {
    case cursorTracking
    case peekBehindAssistant
    case startleFall
    case speechBubbles
    case idleAnimation
    case customActions
}

/// Canonical, strictly typed manifest describing any pluggable character contributed via `ade/companion-character@1`.
public struct CompanionCharacterDescriptor: Codable, Sendable, Equatable, Hashable, Identifiable {
    public let id: String
    public let displayName: String
    public let author: String
    public let version: String
    public let tagline: String
    public let defaultGreeting: String
    public let rendererKind: CompanionCharacterRendererKind
    public let capabilities: Set<CompanionCharacterCapability>
    public let assetURI: String?
    public let accentHex: String?
    public let symbolName: String?
    public let matchHarnessKeywords: [String]
    public let isBuiltIn: Bool

    public init(
        id: String,
        displayName: String,
        author: String = "Community",
        version: String = "1.0.0",
        tagline: String,
        defaultGreeting: String,
        rendererKind: CompanionCharacterRendererKind,
        capabilities: Set<CompanionCharacterCapability> = Set(CompanionCharacterCapability.allCases),
        assetURI: String? = nil,
        accentHex: String? = nil,
        symbolName: String? = nil,
        matchHarnessKeywords: [String] = [],
        isBuiltIn: Bool = false
    ) {
        self.id = id
        self.displayName = displayName
        self.author = author
        self.version = version
        self.tagline = tagline
        self.defaultGreeting = defaultGreeting
        self.rendererKind = rendererKind
        self.capabilities = capabilities
        self.assetURI = assetURI
        self.accentHex = accentHex
        self.symbolName = symbolName
        self.matchHarnessKeywords = matchHarnessKeywords
        self.isBuiltIn = isBuiltIn
    }
}

/// Pluggable Harness SPI provider contract for `ade/companion-character@1`.
public protocol CompanionCharacterProvider: Sendable {
    var providerID: String { get }
    var priority: Int { get }
    func characters() async -> [CompanionCharacterDescriptor]
}

public actor CompanionCharacterPort {
    public static let contract = "ade/companion-character@1"

    private var providers: [any CompanionCharacterProvider] = []

    public init(providers: [any CompanionCharacterProvider] = []) {
        self.providers = providers.sorted { $0.priority > $1.priority }
    }

    public func register(_ provider: any CompanionCharacterProvider) {
        providers.removeAll { $0.providerID == provider.providerID }
        providers.append(provider)
        providers.sort { $0.priority > $1.priority }
    }

    public func allCharacters() async -> [CompanionCharacterDescriptor] {
        var seen = Set<String>()
        var result: [CompanionCharacterDescriptor] = []
        for provider in providers {
            for item in await provider.characters() where seen.insert(item.id).inserted {
                result.append(item)
            }
        }
        return result
    }
}
