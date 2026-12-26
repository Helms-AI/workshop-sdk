import Foundation
import SwiftUI
#if canImport(AppKit)
import AppKit
#endif

extension ThemeColor {
    /// Converts linear-light sRGB channels (`0...1`) to standard gamma-encoded sRGB `ThemeColor`.
    public static func linearSRGB(red: Double, green: Double, blue: Double, alpha: Double = 1) -> ThemeColor {
        func encode(_ linear: Double) -> Double {
            let clamped = min(max(linear, 0), 1)
            if clamped <= 0.0031308 {
                return 12.92 * clamped
            }
            return 1.055 * pow(clamped, 1.0 / 2.4) - 0.055
        }
        return ThemeColor(
            red: encode(red),
            green: encode(green),
            blue: encode(blue),
            alpha: min(max(alpha, 0), 1)
        )
    }
}

@available(macOS 14, *)
extension ThemeTokens {
    /// A SwiftUI system symbol font sized from one of the theme's `Size` tokens.
    public func symbolFont(_ size: KeyPath<Size, Double>, weight: Font.Weight = .regular) -> Font {
        .system(size: self.size[keyPath: size], weight: weight)
    }

    /// A SwiftUI system symbol font at an explicit point size (e.g. avatar or toolbar glyph scale).
    public static func symbolFont(points: CGFloat, weight: Font.Weight = .regular) -> Font {
        .system(size: points, weight: weight)
    }
}

#if canImport(AppKit)
@available(macOS 14, *)
extension ThemeColor {
    /// The colour as an AppKit `NSColor` in sRGB.
    public var nsColor: NSColor {
        NSColor(srgbRed: red, green: green, blue: blue, alpha: alpha)
    }

    /// The colour as an AppKit `NSColor` in sRGB with an explicit alpha multiplier.
    public func nsColor(alpha: Double) -> NSColor {
        NSColor(srgbRed: red, green: green, blue: blue, alpha: min(max(alpha, 0), 1))
    }
}

@available(macOS 14, *)
extension ADETypographyWeight {
    /// The matching AppKit `NSFont.Weight`.
    public var nsFontWeight: NSFont.Weight {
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
    /// Resolves an AppKit `NSFont` matching this area's family, weight, and size delta.
    public func resolvedNSFont(baseSize: Double, overrideWeight: NSFont.Weight? = nil) -> NSFont {
        let finalSize = CGFloat(max(9, baseSize + sizeDelta))
        let resolvedWeight = overrideWeight ?? weight.nsFontWeight
        if let customName = family.customFontName, let custom = NSFont(name: customName, size: finalSize) {
            return custom
        }
        switch family {
        case .systemMono:
            return NSFont.monospacedSystemFont(ofSize: finalSize, weight: resolvedWeight)
        case .systemSans, .systemRounded, .systemSerif, .avenirNext, .helveticaNeue, .menlo, .sfMono:
            return NSFont.systemFont(ofSize: finalSize, weight: resolvedWeight)
        }
    }
}

@available(macOS 14, *)
extension ThemeTokens {
    /// One colour role as an AppKit `NSColor` in sRGB.
    public func nsColor(_ role: KeyPath<Colors, ThemeColor>) -> NSColor {
        colors[keyPath: role].nsColor
    }

    /// One colour role as an AppKit `NSColor` in sRGB with an explicit alpha override.
    public func nsColor(_ role: KeyPath<Colors, ThemeColor>, alpha: Double) -> NSColor {
        colors[keyPath: role].nsColor(alpha: alpha)
    }

    /// The system AppKit `NSFont` at one of the theme's type sizes.
    public func nsFont(_ size: KeyPath<FontSize, Double>, weight: NSFont.Weight = .regular) -> NSFont {
        NSFont.systemFont(ofSize: CGFloat(fontSize[keyPath: size]), weight: weight)
    }

    /// The monospaced AppKit `NSFont` at one of the theme's type sizes.
    public func monospacedNSFont(_ size: KeyPath<FontSize, Double>, weight: NSFont.Weight = .regular) -> NSFont {
        NSFont.monospacedSystemFont(ofSize: CGFloat(fontSize[keyPath: size]), weight: weight)
    }

    /// A system AppKit `NSFont` at a computed point size (e.g. dynamic heading or zoom scale).
    public static func systemNSFont(size: CGFloat, weight: NSFont.Weight = .regular) -> NSFont {
        NSFont.systemFont(ofSize: size, weight: weight)
    }

    /// A monospaced AppKit `NSFont` at a computed point size (e.g. zoomed terminal or code metrics).
    public static func monospacedNSFont(size: CGFloat, weight: NSFont.Weight = .regular) -> NSFont {
        NSFont.monospacedSystemFont(ofSize: size, weight: weight)
    }
}
#endif
