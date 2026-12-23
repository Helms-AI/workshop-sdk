import AppKit
import SwiftUI
import Testing
import WorkshopTheme
@testable import WorkshopUI

/// A locked control must still show whether it is on.
@MainActor
struct LockedToggleContrastTests {
    /// Runs `body` with the content in a real window, so its button styles apply.
    private func withHost<Result>(_ content: some View, _ body: (NSView) throws -> Result) throws -> Result {
        _ = NSApplication.shared
        let host = NSHostingView(rootView: content.environment(\.accessibilityEnabled, true))
        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: host.fittingSize),
            styleMask: .borderless,
            backing: .buffered,
            defer: false
        )
        window.isReleasedWhenClosed = false
        defer {
            window.contentView = nil
            window.close()
        }
        window.contentView = host
        host.layoutSubtreeIfNeeded()
        host.displayIfNeeded()
        return try body(host)
    }

    /// Draws the content at four pixels per point.
    private func draw(_ content: some View) throws -> NSBitmapImageRep {
        try withHost(content) { host in
            let bitmap = try #require(NSBitmapImageRep(
                bitmapDataPlanes: nil,
                pixelsWide: Int(host.bounds.width * 4),
                pixelsHigh: Int(host.bounds.height * 4),
                bitsPerSample: 8,
                samplesPerPixel: 4,
                hasAlpha: true,
                isPlanar: false,
                colorSpaceName: .deviceRGB,
                bytesPerRow: 0,
                bitsPerPixel: 0
            ))
            bitmap.size = host.bounds.size
            host.cacheDisplay(in: host.bounds, to: bitmap)
            return bitmap
        }
    }

    /// WCAG contrast between the lightest and darkest pixel well inside the control.
    private func innerContrast(_ content: some View, inset: Int) throws -> Double {
        let bitmap = try draw(content)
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

    @Test func theToggleButtonStyleDoesNotDimADisabledLabel() throws {
        func mark(_ style: some ButtonStyle) -> some View {
            Button {} label: { Rectangle().fill(.black).frame(width: 8, height: 8) }
                .buttonStyle(style)
                .disabled(true)
                .padding(8)
                .background(.white)
        }
        // Black on white is 21:1 only when nothing dims it.
        #expect(try innerContrast(mark(ToggleButtonStyle()), inset: 4) > 20)
    }

    // SwiftUI accessibility nodes expose AppKit selectors without protocol conformance.
    private func pressFirstToggle(in node: NSObject) -> Bool {
        let element: AnyObject = node
        if element.accessibilityRole?() == .checkBox, element.accessibilityPerformPress?() == true {
            return true
        }
        for case let child as NSObject in element.accessibilityChildren?() ?? [] where pressFirstToggle(in: child) {
            return true
        }
        return false
    }

    @Test func pressingAnUnlockedControlChangesIt() throws {
        func press(_ style: some ToggleStyle) throws -> Bool {
            var isOn = false
            let toggle = Toggle("Restore", isOn: Binding(get: { isOn }, set: { isOn = $0 }))
                .toggleStyle(style)
                .environment(\.adeTheme, .helms)
            #expect(try withHost(toggle) { pressFirstToggle(in: $0) })
            return isOn
        }
        #expect(try press(.checkboxControl))
        #expect(try press(.switchControl))
    }
}
