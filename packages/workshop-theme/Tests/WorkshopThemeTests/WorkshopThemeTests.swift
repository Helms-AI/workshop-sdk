import Foundation
#if canImport(AppKit)
import AppKit
#endif
import SwiftUI
import Testing
import WorkshopTheme

@Suite("WorkshopTheme")
struct WorkshopThemeTests {
    // MARK: - Shipped Themes & Lookup

    @Test("All shipped themes are present in canonical order")
    func shippedThemesOrder() {
        #expect(ThemeTokens.all.count == 6)
        #expect(ThemeTokens.all.map(\.id) == ["helms", "helms-dark", "helms-light", "ink", "workshop-day", "workshop-night"])
        #expect(ThemeTokens.all[0] == .helms)
        #expect(ThemeTokens.all[1] == .helmsDark)
        #expect(ThemeTokens.all[2] == .helmsLight)
        #expect(ThemeTokens.all[3] == .ink)
        #expect(ThemeTokens.all[4] == .workshopDay)
        #expect(ThemeTokens.all[5] == .workshopNight)
    }

    @Test(
        "Shipped theme metadata, scheme, and named lookup",
        arguments: [
            ("helms", "Helms Default", "default", ThemeScheme.dark, ColorScheme.dark),
            ("helms-dark", "Helms Dark", "dark", ThemeScheme.dark, ColorScheme.dark),
            ("helms-light", "Helms Light", "light", ThemeScheme.light, ColorScheme.light),
            ("ink", "Ink Studio", "ink", ThemeScheme.light, ColorScheme.light),
            ("workshop-day", "Workshop Day", "workshop-day", ThemeScheme.light, ColorScheme.light),
            ("workshop-night", "Workshop Night", "workshop-night", ThemeScheme.dark, ColorScheme.dark),
        ]
    )
    func shippedThemeLookupAndMetadata(
        id: String,
        expectedName: String,
        expectedTheme: String,
        expectedScheme: ThemeScheme,
        expectedColorScheme: ColorScheme
    ) throws {
        let resolved = try #require(ThemeTokens.named(id))
        #expect(resolved.id == id)
        #expect(resolved.name == expectedName)
        #expect(resolved.theme == expectedTheme)
        #expect(resolved.scheme == expectedScheme)
        #expect(resolved.scheme.colorScheme == expectedColorScheme)
        #expect(resolved.contract == ThemeTokens.contractVersion)
        #expect(resolved.contract == "ade/theme-tokens@0.1")
    }

    @Test("Workshop themes are square and dense. Earlier themes keep their look through the role defaults")
    func designRoles() {
        for theme in [ThemeTokens.workshopDay, .workshopNight] {
            let radius = theme.radius
            let corners = [radius.xs, radius.sm, radius.md, radius.lg, radius.xl, radius.control, radius.panel, radius.window]
            #expect(corners.allSatisfy { $0 == 0 })
            #expect(theme.size.row == 24)
            #expect(theme.colors.signalFill != theme.colors.selectFill)
            #expect(theme.colors.requestFill == theme.colors.signalFill)
        }
        for theme in [ThemeTokens.helms, .helmsDark, .helmsLight, .ink] {
            #expect(theme.colors.select == theme.colors.accentText)
            #expect(theme.colors.signalFill == theme.colors.signal)
            #expect(theme.colors.request == theme.colors.accentText)
            #expect(theme.colors.requestFill == theme.colors.accent)
            #expect(theme.colors.onRequest == theme.colors.onAccent)
            #expect(theme.colors.panelSolid == theme.colors.bg200)
            #expect(theme.duration.panel == theme.duration.base)
        }
    }

    @Test("Unknown theme id resolves to nil")
    func unknownThemeReturnsNil() {
        #expect(ThemeTokens.named("nonexistent") == nil)
        #expect(ThemeTokens.named("") == nil)
        #expect(ThemeTokens.named("HELMS") == nil)
    }

    @Test("ThemeTokens Codable round-trip for every shipped theme", arguments: ThemeTokens.all)
    func themeTokensCodableRoundTrip(theme: ThemeTokens) throws {
        let data = try JSONEncoder().encode(theme)
        let decoded = try JSONDecoder().decode(ThemeTokens.self, from: data)
        #expect(decoded == theme)
    }

    @Test("ThemeColor default alpha, hashing, and SwiftUI Color conversion")
    func themeColorBehavior() {
        let opaque = ThemeColor(red: 0.25, green: 0.5, blue: 0.75)
        #expect(opaque.alpha == 1.0)
        #expect(opaque == ThemeColor(red: 0.25, green: 0.5, blue: 0.75, alpha: 1.0))

        let translucent = ThemeColor(red: 0.25, green: 0.5, blue: 0.75, alpha: 0.5)
        #expect(opaque != translucent)

        let set: Set<ThemeColor> = [opaque, translucent, opaque]
        #expect(set.count == 2)

        #expect(opaque.color == Color(.sRGB, red: 0.25, green: 0.5, blue: 0.75, opacity: 1.0))
        #expect(ThemeTokens.helms.color(\.accent) == ThemeTokens.helms.colors.accent.color)
    }

    // MARK: - Animation & Reduce Motion

    @Test("ThemeTokens.animation returns nil when reduceMotion is true and Animation when false")
    func animationRespectsReduceMotion() {
        let theme = ThemeTokens.helms
        #expect(theme.animation(\.fast, reduceMotion: true) == nil)
        #expect(theme.animation(\.base, reduceMotion: true) == nil)
        #expect(theme.animation(\.slow, reduceMotion: true) == nil)

        let fastAnimation = theme.animation(\.fast, reduceMotion: false)
        #expect(fastAnimation == .easeOut(duration: theme.duration.fast))

        let baseAnimation = theme.animation(\.base, reduceMotion: false)
        #expect(baseAnimation == .easeOut(duration: theme.duration.base))
    }

    // MARK: - Typography Presets, Subscripting & Clamping

    @Test("Typography presets expose expected distinct configurations")
    func typographyPresets() {
        let defaults = TypographyTokens.helmsDefault
        let large = TypographyTokens.largeReadable
        let compact = TypographyTokens.compactPro
        let rounded = TypographyTokens.roundedStudio

        #expect(defaults.application.family == .systemSans)
        #expect(defaults.application.weight == .regular)
        #expect(defaults.code.family == .systemMono)
        #expect(defaults.headers.weight == .semibold)

        #expect(large.chat.sizeDelta == 2.0)
        #expect(large.chat.lineSpacing == 5.5)
        #expect(large.headers.weight == .bold)

        #expect(compact.application.sizeDelta == -0.5)
        #expect(compact.code.sizeDelta == -0.5)
        #expect(compact.headers.lineSpacing == 1.5)

        #expect(rounded.application.family == .systemRounded)
        #expect(rounded.chat.family == .systemRounded)
        #expect(rounded.code.family == .systemMono)

        let uniquePresets: Set<TypographyTokens> = [defaults, large, compact, rounded]
        #expect(uniquePresets.count == 4)
    }

    @Test("TypographyTokens subscripting reads and writes every TypographyArea", arguments: TypographyArea.allCases)
    func typographySubscriptGetSet(area: TypographyArea) {
        var tokens = TypographyTokens.helmsDefault
        let replacement = AreaTypography(family: .menlo, weight: .bold, sizeDelta: 3.0, lineSpacing: 6.0)

        tokens[area] = replacement
        #expect(tokens[area] == replacement)

        switch area {
        case .application: #expect(tokens.application == replacement)
        case .chat: #expect(tokens.chat == replacement)
        case .composer: #expect(tokens.composer == replacement)
        case .code: #expect(tokens.code == replacement)
        case .headers: #expect(tokens.headers == replacement)
        }
    }

    @Test("AreaTypography clamps sizeDelta to -2...6 and lineSpacing to 0...10")
    func typographyClamping() {
        let tooLow = AreaTypography(sizeDelta: -100, lineSpacing: -5)
        #expect(tooLow.sizeDelta == -2.0)
        #expect(tooLow.lineSpacing == 0.0)

        let tooHigh = AreaTypography(sizeDelta: 42, lineSpacing: 99)
        #expect(tooHigh.sizeDelta == 6.0)
        #expect(tooHigh.lineSpacing == 10.0)

        let boundaries = AreaTypography(sizeDelta: -2.0, lineSpacing: 10.0)
        #expect(boundaries.sizeDelta == -2.0)
        #expect(boundaries.lineSpacing == 10.0)

        let inRange = AreaTypography(sizeDelta: 1.5, lineSpacing: 4.5)
        #expect(inRange.sizeDelta == 1.5)
        #expect(inRange.lineSpacing == 4.5)
    }

    @Test(
        "TypographyTokens Codable round-trip for every preset",
        arguments: [
            TypographyTokens.helmsDefault,
            TypographyTokens.largeReadable,
            TypographyTokens.compactPro,
            TypographyTokens.roundedStudio,
        ]
    )
    func typographyTokensCodableRoundTrip(preset: TypographyTokens) throws {
        let data = try JSONEncoder().encode(preset)
        let decoded = try JSONDecoder().decode(TypographyTokens.self, from: data)
        #expect(decoded == preset)
    }

    @Test("Typography enums expose stable ids, labels, details, weights, and customFontName")
    func typographyEnumMetadata() {
        for area in TypographyArea.allCases {
            #expect(area.id == area.rawValue)
            #expect(!area.label.isEmpty)
            #expect(!area.detail.isEmpty)
        }

        let expectedWeights: [(TypographyWeight, Font.Weight)] = [
            (.regular, .regular),
            (.medium, .medium),
            (.semibold, .semibold),
            (.bold, .bold),
        ]
        for (weight, expectedSwiftUI) in expectedWeights {
            #expect(weight.id == weight.rawValue)
            #expect(!weight.label.isEmpty)
            #expect(weight.swiftUIWeight == expectedSwiftUI)
        }

        for family in TypographyFamily.allCases {
            #expect(family.id == family.rawValue)
            #expect(!family.label.isEmpty)
        }
        #expect(TypographyFamily.systemSans.customFontName == nil)
        #expect(TypographyFamily.systemRounded.customFontName == nil)
        #expect(TypographyFamily.systemMono.customFontName == nil)
        #expect(TypographyFamily.systemSerif.customFontName == nil)
        #expect(TypographyFamily.avenirNext.customFontName == "Avenir Next")
        #expect(TypographyFamily.helveticaNeue.customFontName == "Helvetica Neue")
        #expect(TypographyFamily.menlo.customFontName == "Menlo")
        #expect(TypographyFamily.sfMono.customFontName == "SFMono-Regular")
    }

    @Test("Font resolution helpers produce expected SwiftUI Fonts across families and weights")
    func fontResolutionHelpers() {
        let theme = ThemeTokens.helms
        #expect(theme.font(\.body, weight: .semibold) == .system(size: theme.fontSize.body, weight: .semibold))
        #expect(
            theme.monospaced(\.caption, weight: .medium)
                == .system(size: theme.fontSize.caption, weight: .medium, design: .monospaced)
        )

        let systemExpected: [(TypographyFamily, Font.Design)] = [
            (.systemSans, .default),
            (.systemRounded, .rounded),
            (.systemMono, .monospaced),
            (.systemSerif, .serif),
        ]
        for (family, design) in systemExpected {
            let area = AreaTypography(family: family, weight: .medium, sizeDelta: 1.0)
            #expect(area.resolvedFont(baseSize: 14) == .system(size: 15, weight: .medium, design: design))
        }

        // Minimum size clamp to 9pt.
        let tiny = AreaTypography(family: .systemSans, weight: .regular, sizeDelta: -2.0)
        #expect(tiny.resolvedFont(baseSize: 8) == .system(size: 9, weight: .regular, design: .default))

        // Custom font family and overrideWeight.
        let custom = AreaTypography(family: .menlo, weight: .regular, sizeDelta: 0)
        #expect(custom.resolvedFont(baseSize: 13, overrideWeight: .bold) == .custom("Menlo", size: 13).weight(.bold))

        // ThemeTokens area-aware font resolution.
        let chatFont = theme.font(\.body, for: .chat, typography: .largeReadable)
        #expect(chatFont == TypographyTokens.largeReadable.chat.resolvedFont(baseSize: theme.fontSize.body))
    }

    // MARK: - Prefix-Free Aliases & EnvironmentValues Sync

    @Test("Prefix-free typealiases match compatibility types identically")
    func prefixFreeTypealiases() {
        #expect(TypographyArea.self == ADETypographyArea.self)
        #expect(TypographyWeight.self == ADETypographyWeight.self)
        #expect(TypographyFamily.self == ADETypographyFamily.self)
        #expect(AreaTypography.self == ADEAreaTypography.self)
        #expect(TypographyTokens.self == ADETypographyTokens.self)
    }

    @Test("EnvironmentValues workshopTheme/workshopTypography stay synchronized with adeTheme/adeTypography")
    func environmentValuesBidirectionalSync() {
        var env = EnvironmentValues()

        // Defaults match Helms Default.
        #expect(env.adeTheme == .helms)
        #expect(env.workshopTheme == .helms)
        #expect(env.adeTypography == .helmsDefault)
        #expect(env.workshopTypography == .helmsDefault)

        // Writing via workshop* updates ade*.
        env.workshopTheme = .ink
        #expect(env.adeTheme == .ink)
        #expect(env.workshopTheme == .ink)

        env.workshopTypography = .largeReadable
        #expect(env.adeTypography == .largeReadable)
        #expect(env.workshopTypography == .largeReadable)

        // Writing via ade* updates workshop*.
        env.adeTheme = .helmsLight
        #expect(env.workshopTheme == .helmsLight)
        #expect(env.adeTheme == .helmsLight)

        env.adeTypography = .roundedStudio
        #expect(env.workshopTypography == .roundedStudio)
        #expect(env.adeTypography == .roundedStudio)
    }

    // MARK: - Linear sRGB & Symbol Font Helpers

    @Test("ThemeColor.linearSRGB converts linear channels into valid sRGB channels")
    func linearSRGBConversion() {
        let black = ThemeColor.linearSRGB(red: 0, green: 0, blue: 0)
        #expect(black == ThemeColor(red: 0, green: 0, blue: 0, alpha: 1))

        let white = ThemeColor.linearSRGB(red: 1, green: 1, blue: 1, alpha: 0.75)
        #expect(abs(white.red - 1.0) < 0.0001)
        #expect(abs(white.green - 1.0) < 0.0001)
        #expect(abs(white.blue - 1.0) < 0.0001)
        #expect(white.alpha == 0.75)

        // Mid-grey linear 0.5 maps to ~0.73536 in sRGB.
        let mid = ThemeColor.linearSRGB(red: 0.5, green: 0.5, blue: 0.5)
        #expect(abs(mid.red - 0.73536) < 0.001)
        #expect(abs(mid.green - 0.73536) < 0.001)
        #expect(abs(mid.blue - 0.73536) < 0.001)
    }

    @Test("ThemeTokens.symbolFont resolves SwiftUI fonts from Size tokens and point sizes")
    func symbolFontHelpers() {
        let theme = ThemeTokens.helms
        #expect(theme.symbolFont(\.avatar) == .system(size: theme.size.avatar, weight: .regular))
        #expect(theme.symbolFont(\.icon, weight: .semibold) == .system(size: theme.size.icon, weight: .semibold))
        #expect(ThemeTokens.symbolFont(points: 20, weight: .medium) == .system(size: 20, weight: .medium))
    }

    #if canImport(AppKit)
    // MARK: - AppKit Bridges (NSColor & NSFont)

    @Test("ThemeColor and ThemeTokens convert to sRGB NSColor with optional alpha override")
    func appKitNSColorBridge() throws {
        let token = ThemeColor(red: 0.2, green: 0.4, blue: 0.8, alpha: 0.9)
        let ns = try #require(token.nsColor.usingColorSpace(.sRGB))
        #expect(abs(Double(ns.redComponent) - 0.2) < 0.001)
        #expect(abs(Double(ns.greenComponent) - 0.4) < 0.001)
        #expect(abs(Double(ns.blueComponent) - 0.8) < 0.001)
        #expect(abs(Double(ns.alphaComponent) - 0.9) < 0.001)

        for theme in [ThemeTokens.helms, .helmsLight, .helmsDark, .ink] {
            let accent = try #require(theme.nsColor(\.accent).usingColorSpace(.sRGB))
            #expect(abs(Double(accent.redComponent) - theme.colors.accent.red) < 0.001)
            #expect(abs(Double(accent.greenComponent) - theme.colors.accent.green) < 0.001)
            #expect(abs(Double(accent.blueComponent) - theme.colors.accent.blue) < 0.001)

            let tinted = try #require(theme.nsColor(\.accent, alpha: 0.35).usingColorSpace(.sRGB))
            #expect(abs(Double(tinted.alphaComponent) - 0.35) < 0.001)
        }
    }

    @Test("TypographyWeight and ThemeTokens resolve AppKit NSFont helpers")
    func appKitNSFontBridge() {
        #expect(TypographyWeight.regular.nsFontWeight == .regular)
        #expect(TypographyWeight.medium.nsFontWeight == .medium)
        #expect(TypographyWeight.semibold.nsFontWeight == .semibold)
        #expect(TypographyWeight.bold.nsFontWeight == .bold)

        let theme = ThemeTokens.helms
        let smallFont = theme.nsFont(\.small, weight: .medium)
        #expect(smallFont.pointSize == CGFloat(theme.fontSize.small))

        let monoLabel = theme.monospacedNSFont(\.label, weight: .medium)
        #expect(monoLabel.pointSize == CGFloat(theme.fontSize.label))
        #expect(monoLabel.fontDescriptor.symbolicTraits.contains(.monoSpace))

        let customSize = ThemeTokens.systemNSFont(size: 17, weight: .bold)
        #expect(customSize.pointSize == 17)

        let customMono = ThemeTokens.monospacedNSFont(size: 13, weight: .semibold)
        #expect(customMono.pointSize == 13)
        #expect(customMono.fontDescriptor.symbolicTraits.contains(.monoSpace))

        let area = AreaTypography(family: .systemSans, weight: .medium, sizeDelta: 1.0)
        let resolvedArea = area.resolvedNSFont(baseSize: 14)
        #expect(resolvedArea.pointSize == 15)

        let monoArea = AreaTypography(family: .systemMono, weight: .regular, sizeDelta: 0)
        let resolvedMono = monoArea.resolvedNSFont(baseSize: 12)
        #expect(resolvedMono.pointSize == 12)
        #expect(resolvedMono.fontDescriptor.symbolicTraits.contains(.monoSpace))
    }
    #endif
}
