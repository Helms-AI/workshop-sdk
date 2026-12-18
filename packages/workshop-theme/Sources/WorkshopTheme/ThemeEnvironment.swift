import SwiftUI

/// SwiftUI access to the host's ``ThemeTokens`` and ``TypographyTokens``.
///
/// The host sets `.environment(\.workshopTheme, active)` (or `.environment(\.adeTheme, active)`)
/// and `.environment(\.workshopTypography, activeTypography)` (or `.environment(\.adeTypography, activeTypography)`)
/// on every plugin slot and updates them when the theme or typography changes.
/// A view with no host, such as a preview or a test, reads Helms Default.
@available(macOS 14, *)
extension EnvironmentValues {
    @Entry public var adeTheme: ThemeTokens = .helms
    @Entry public var adeTypography: ADETypographyTokens = .helmsDefault

    /// Prefix-free alias backed by the same storage as ``adeTheme``.
    public var workshopTheme: ThemeTokens {
        get { adeTheme }
        set { adeTheme = newValue }
    }

    /// Prefix-free alias backed by the same storage as ``adeTypography``.
    public var workshopTypography: TypographyTokens {
        get { adeTypography }
        set { adeTypography = newValue }
    }
}

@available(macOS 14, *)
extension ADETypographyWeight {
    public var swiftUIWeight: Font.Weight {
        switch self {
        case .regular: .regular
        case .medium: .medium
        case .semibold: .semibold
        case .bold: .bold
        }
    }
}

@available(macOS 14, *)
extension ADEAreaTypography {
    public func resolvedFont(baseSize: Double, overrideWeight: Font.Weight? = nil) -> Font {
        let finalSize = max(9, baseSize + sizeDelta)
        let resolvedWeight = overrideWeight ?? weight.swiftUIWeight
        if let customName = family.customFontName {
            return .custom(customName, size: finalSize).weight(resolvedWeight)
        }
        let design: Font.Design = {
            switch family {
            case .systemSans: return .default
            case .systemRounded: return .rounded
            case .systemMono: return .monospaced
            case .systemSerif: return .serif
            default: return .default
            }
        }()
        return .system(size: finalSize, weight: resolvedWeight, design: design)
    }
}

@available(macOS 14, *)
extension ThemeColor {
    /// The colour as a SwiftUI `Color` in sRGB.
    public var color: Color { Color(.sRGB, red: red, green: green, blue: blue, opacity: alpha) }
}

@available(macOS 14, *)
extension ThemeScheme {
    /// The matching SwiftUI colour scheme.
    public var colorScheme: ColorScheme { self == .light ? .light : .dark }
}

@available(macOS 14, *)
extension ThemeTokens {
    /// The system font at one of the theme's type sizes.
    public func font(_ size: KeyPath<FontSize, Double>, weight: Font.Weight = .regular) -> Font {
        .system(size: fontSize[keyPath: size], weight: weight)
    }

    /// The theme's monospaced font at one of the theme's type sizes.
    public func monospaced(_ size: KeyPath<FontSize, Double>, weight: Font.Weight = .regular) -> Font {
        .system(size: fontSize[keyPath: size], weight: weight, design: .monospaced)
    }

    /// Resolves a typography-plugin-aware font for a specific Workshop area (chat, composer, code, headers, application).
    public func font(
        _ size: KeyPath<FontSize, Double>,
        for area: ADETypographyArea,
        typography: ADETypographyTokens,
        overrideWeight: Font.Weight? = nil
    ) -> Font {
        typography[area].resolvedFont(baseSize: fontSize[keyPath: size], overrideWeight: overrideWeight)
    }

    /// One colour role as a SwiftUI `Color`.
    public func color(_ role: KeyPath<Colors, ThemeColor>) -> Color { colors[keyPath: role].color }

    /// A theme duration as a SwiftUI animation, or nil when the person asked for reduced motion.
    public func animation(_ duration: KeyPath<Duration, Double>, reduceMotion: Bool) -> Animation? {
        reduceMotion ? nil : .easeOut(duration: self.duration[keyPath: duration])
    }
}
