import AppKit
import SwiftUI
import Testing
import WorkshopTheme
@testable import WorkshopUI

/// A locked control must still show whether it is on.
@MainActor
struct LockedToggleContrastTests {
    /// WCAG contrast between the lightest and darkest pixel well inside the control.
    private func innerContrast(_ content: some View, inset: Int) throws -> Double {
        let renderer = ImageRenderer(content: content)
        renderer.scale = 4
        let image = try #require(renderer.cgImage)
        let bitmap = NSBitmapImageRep(cgImage: image)
        var lightest = 0.0
        var darkest = 1.0
        for y in inset..<(bitmap.pixelsHigh - inset) {
            for x in inset..<(bitmap.pixelsWide - inset) {
                let color = try #require(bitmap.colorAt(x: x, y: y)?.usingColorSpace(.sRGB))
                let value = luminance(color)
                lightest = max(lightest, value)
                darkest = min(darkest, value)
            }
        }
        return (lightest + 0.05) / (darkest + 0.05)
    }

    private func luminance(_ color: NSColor) -> Double {
        func linear(_ channel: CGFloat) -> Double {
            let value = Double(channel)
            return value <= 0.03928 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linear(color.redComponent)
            + 0.7152 * linear(color.greenComponent)
            + 0.0722 * linear(color.blueComponent)
    }

    private func locked(_ isOn: Bool, _ style: some ToggleStyle, theme: ThemeTokens) -> some View {
        Toggle(isOn: .constant(isOn)) { EmptyView() }
            .toggleStyle(style)
            .disabled(true)
            .background(theme.color(\.bg100))
            .environment(\.adeTheme, theme)
    }

    @Test(arguments: ThemeTokens.all.map(\.id))
    func aLockedCheckedBoxShowsItsCheckMark(themeID: String) throws {
        let theme = try #require(ThemeTokens.named(themeID))
        #expect(try innerContrast(locked(true, .checkboxControl, theme: theme), inset: 10) >= 3)
        // The measurement sees only the mark: an empty box is one flat colour.
        #expect(try innerContrast(locked(false, .checkboxControl, theme: theme), inset: 10) < 1.1)
    }

    @Test(arguments: ThemeTokens.all.map(\.id))
    func aLockedSwitchShowsItsThumb(themeID: String) throws {
        let theme = try #require(ThemeTokens.named(themeID))
        #expect(try innerContrast(locked(true, .switchControl, theme: theme), inset: 10) >= 3)
    }
}
