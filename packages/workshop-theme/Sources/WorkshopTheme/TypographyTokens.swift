import Foundation

/// Distinct UI regions whose typeface can be configured independently via `ade/typography@1`.
public enum ADETypographyArea: String, Codable, Sendable, Equatable, Hashable, CaseIterable, Identifiable {
    case application
    case chat
    case composer
    case code
    case headers

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .application: "Application UI"
        case .chat: "Assistant Chat"
        case .composer: "Chat Composer"
        case .code: "Code & Terminal"
        case .headers: "Headers & Titles"
        }
    }

    public var detail: String {
        switch self {
        case .application: "Menus, sidebars, settings, badges, and workbench controls"
        case .chat: "Assistant replies, lists, tables, thoughts, and sent prompts"
        case .composer: "Rich Markdown chat input editor"
        case .code: "Code blocks, inline code spans, and terminal telemetry"
        case .headers: "Page titles, section headings, and breadcrumbs"
        }
    }
}

/// Canonical font weight choices across `ade/typography@1`.
public enum ADETypographyWeight: String, Codable, Sendable, Equatable, Hashable, CaseIterable, Identifiable {
    case regular
    case medium
    case semibold
    case bold

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .regular: "Regular"
        case .medium: "Medium"
        case .semibold: "Semibold"
        case .bold: "Bold"
        }
    }
}

/// Canonical font family / design choice across `ade/typography@1`.
public enum ADETypographyFamily: String, Codable, Sendable, Equatable, Hashable, CaseIterable, Identifiable {
    case systemSans
    case systemRounded
    case systemMono
    case systemSerif
    case avenirNext
    case helveticaNeue
    case menlo
    case sfMono

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .systemSans: "SF Pro (System)"
        case .systemRounded: "SF Pro Rounded"
        case .systemMono: "SF Mono (System)"
        case .systemSerif: "New York (Serif)"
        case .avenirNext: "Avenir Next"
        case .helveticaNeue: "Helvetica Neue"
        case .menlo: "Menlo"
        case .sfMono: "SF Mono"
        }
    }

    /// Custom PostScript/family name when using an explicit named font, or `nil` for system designs.
    public var customFontName: String? {
        switch self {
        case .systemSans, .systemRounded, .systemMono, .systemSerif:
            return nil
        case .avenirNext: return "Avenir Next"
        case .helveticaNeue: return "Helvetica Neue"
        case .menlo: return "Menlo"
        case .sfMono: return "SFMono-Regular"
        }
    }
}

/// Typography configuration for a single Workshop region.
public struct ADEAreaTypography: Codable, Sendable, Equatable, Hashable {
    public var family: ADETypographyFamily
    public var weight: ADETypographyWeight
    /// Point delta applied to the theme's base size (`-2.0 ... +6.0`).
    public var sizeDelta: Double
    /// Extra line spacing in points (`0.0 ... 10.0`).
    public var lineSpacing: Double

    public init(
        family: ADETypographyFamily = .systemSans,
        weight: ADETypographyWeight = .medium,
        sizeDelta: Double = 0,
        lineSpacing: Double = 3.5
    ) {
        self.family = family
        self.weight = weight
        self.sizeDelta = min(6, max(-2, sizeDelta))
        self.lineSpacing = min(10, max(0, lineSpacing))
    }
}

/// Full per-area typography token set injected into SwiftUI `@Environment(\.workshopTypography)`
/// and `@Environment(\.adeTypography)` by the active `ade/typography@1` Harness SPI provider.
public struct ADETypographyTokens: Codable, Sendable, Equatable, Hashable {
    public var application: ADEAreaTypography
    public var chat: ADEAreaTypography
    public var composer: ADEAreaTypography
    public var code: ADEAreaTypography
    public var headers: ADEAreaTypography

    public init(
        application: ADEAreaTypography = ADEAreaTypography(family: .systemSans, weight: .regular, sizeDelta: 0, lineSpacing: 2.0),
        chat: ADEAreaTypography = ADEAreaTypography(family: .systemSans, weight: .medium, sizeDelta: 0.5, lineSpacing: 4.0),
        composer: ADEAreaTypography = ADEAreaTypography(family: .systemSans, weight: .medium, sizeDelta: 0.5, lineSpacing: 3.5),
        code: ADEAreaTypography = ADEAreaTypography(family: .systemMono, weight: .medium, sizeDelta: 0, lineSpacing: 3.0),
        headers: ADEAreaTypography = ADEAreaTypography(family: .systemSans, weight: .semibold, sizeDelta: 0, lineSpacing: 2.0)
    ) {
        self.application = application
        self.chat = chat
        self.composer = composer
        self.code = code
        self.headers = headers
    }

    public subscript(area: ADETypographyArea) -> ADEAreaTypography {
        get {
            switch area {
            case .application: application
            case .chat: chat
            case .composer: composer
            case .code: code
            case .headers: headers
            }
        }
        set {
            switch area {
            case .application: application = newValue
            case .chat: chat = newValue
            case .composer: composer = newValue
            case .code: code = newValue
            case .headers: headers = newValue
            }
        }
    }

    /// Clear medium-weight chat & composer typography — crisp, legible, and balanced.
    public static let helmsDefault = ADETypographyTokens()

    /// Slightly larger, relaxed reading comfort preset.
    public static let largeReadable = ADETypographyTokens(
        application: ADEAreaTypography(family: .systemSans, weight: .medium, sizeDelta: 1.0, lineSpacing: 3.0),
        chat: ADEAreaTypography(family: .systemSans, weight: .medium, sizeDelta: 2.0, lineSpacing: 5.5),
        composer: ADEAreaTypography(family: .systemSans, weight: .medium, sizeDelta: 1.5, lineSpacing: 4.5),
        code: ADEAreaTypography(family: .systemMono, weight: .medium, sizeDelta: 1.0, lineSpacing: 4.0),
        headers: ADEAreaTypography(family: .systemSans, weight: .bold, sizeDelta: 1.5, lineSpacing: 3.0)
    )

    /// Compact high-density engineering preset.
    public static let compactPro = ADETypographyTokens(
        application: ADEAreaTypography(family: .systemSans, weight: .regular, sizeDelta: -0.5, lineSpacing: 1.5),
        chat: ADEAreaTypography(family: .systemSans, weight: .medium, sizeDelta: 0.0, lineSpacing: 3.0),
        composer: ADEAreaTypography(family: .systemSans, weight: .medium, sizeDelta: 0.0, lineSpacing: 2.5),
        code: ADEAreaTypography(family: .systemMono, weight: .medium, sizeDelta: -0.5, lineSpacing: 2.0),
        headers: ADEAreaTypography(family: .systemSans, weight: .semibold, sizeDelta: -0.5, lineSpacing: 1.5)
    )

    /// Rounded friendly studio preset.
    public static let roundedStudio = ADETypographyTokens(
        application: ADEAreaTypography(family: .systemRounded, weight: .medium, sizeDelta: 0, lineSpacing: 2.5),
        chat: ADEAreaTypography(family: .systemRounded, weight: .medium, sizeDelta: 0.5, lineSpacing: 4.5),
        composer: ADEAreaTypography(family: .systemRounded, weight: .medium, sizeDelta: 0.5, lineSpacing: 3.5),
        code: ADEAreaTypography(family: .systemMono, weight: .medium, sizeDelta: 0, lineSpacing: 3.0),
        headers: ADEAreaTypography(family: .systemRounded, weight: .semibold, sizeDelta: 0.5, lineSpacing: 2.5)
    )
}

// MARK: - Prefix-free Workshop aliases

public typealias TypographyArea = ADETypographyArea
public typealias TypographyWeight = ADETypographyWeight
public typealias TypographyFamily = ADETypographyFamily
public typealias AreaTypography = ADEAreaTypography
public typealias TypographyTokens = ADETypographyTokens
