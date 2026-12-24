import AppKit
import SwiftUI
import Testing
import UIBase
import WorkshopTheme
@testable import WorkshopUI

/// Renders every component sample in every shipped theme and checks the result is drawn on that theme.
@MainActor
struct SnapshotTests {
    struct Case: CustomTestStringConvertible, Sendable {
        let gallery: ComponentGallery
        let theme: ThemeTokens
        var testDescription: String { "\(gallery.rawValue) in \(theme.name)" }
    }

    nonisolated static let cases: [Case] = ComponentGallery.allCases.flatMap { gallery in
        ThemeTokens.all.map { Case(gallery: gallery, theme: $0) }
    }

    private static func render(_ view: some View, width: Double = 640) throws -> NSBitmapImageRep {
        let renderer = ImageRenderer(content: view.frame(width: width))
        renderer.scale = 1
        let image = try #require(renderer.cgImage)
        return NSBitmapImageRep(cgImage: image)
    }

    /// The colour a theme role becomes after ImageRenderer's colour management, from a rendered swatch.
    private static func reference(_ expected: ThemeColor) -> NSColor? {
        let renderer = ImageRenderer(content: Rectangle().fill(expected.color).frame(width: 2, height: 2))
        renderer.scale = 1
        return renderer.cgImage.flatMap { NSBitmapImageRep(cgImage: $0).colorAt(x: 0, y: 0) }
    }

    private static func matches(_ color: NSColor?, _ expected: ThemeColor) -> Bool {
        guard let color = color?.usingColorSpace(.sRGB),
              let target = reference(expected)?.usingColorSpace(.sRGB) else { return false }
        let tolerance = 0.02
        return abs(color.redComponent - target.redComponent) < tolerance
            && abs(color.greenComponent - target.greenComponent) < tolerance
            && abs(color.blueComponent - target.blueComponent) < tolerance
            && abs(color.alphaComponent - target.alphaComponent) < tolerance
    }

    private static func same(_ color: NSColor?, _ target: NSColor) -> Bool {
        guard let color = color?.usingColorSpace(.sRGB) else { return false }
        return abs(color.redComponent - target.redComponent) < 0.02
            && abs(color.greenComponent - target.greenComponent) < 0.02
            && abs(color.blueComponent - target.blueComponent) < 0.02
            && abs(color.alphaComponent - target.alphaComponent) < 0.02
    }

    /// Counts pixels that differ from the ground, so an empty render fails.
    private static func inkedPixels(_ bitmap: NSBitmapImageRep, ground: ThemeColor) -> Int {
        guard let target = reference(ground)?.usingColorSpace(.sRGB) else { return 0 }
        var count = 0
        for y in stride(from: 0, to: bitmap.pixelsHigh, by: 2) {
            for x in stride(from: 0, to: bitmap.pixelsWide, by: 2) where !same(bitmap.colorAt(x: x, y: y), target) {
                count += 1
            }
        }
        return count
    }

    @Test(arguments: cases)
    func rendersOnItsThemeGround(_ sample: Case) throws {
        let view = ThemedSample(theme: sample.theme) { sample.gallery.sample }
        let bitmap = try Self.render(view)
        #expect(bitmap.pixelsWide == 640)
        #expect(bitmap.pixelsHigh > Int(sample.theme.space.s4 * 2))
        #expect(Self.matches(bitmap.colorAt(x: 1, y: 1), sample.theme.colors.bg100))
        #expect(Self.inkedPixels(bitmap, ground: sample.theme.colors.bg100) > 0)
    }

    @Test(arguments: ComponentGallery.allCases)
    func themesProduceDifferentPixels(_ gallery: ComponentGallery) throws {
        let dark = try Self.render(ThemedSample(theme: .helms) { gallery.sample })
        let light = try Self.render(ThemedSample(theme: .helmsLight) { gallery.sample })
        #expect(dark.pixelsHigh == light.pixelsHigh)
        #expect(dark.tiffRepresentation != light.tiffRepresentation)
    }

    @Test func themeGalleryStacksEveryTheme() throws {
        let all = try Self.render(ThemeGallery { ComponentGallery.tag.sample })
        // Themes differ in density, so each one has its own height.
        var top = 0
        for theme in ThemeTokens.all {
            #expect(Self.matches(all.colorAt(x: 1, y: top + 1), theme.colors.bg100), "\(theme.name)")
            top += try Self.render(ThemedSample(theme: theme) { ComponentGallery.tag.sample }).pixelsHigh
        }
        #expect(all.pixelsHigh == top)
    }

    @Test func emptyStateErrorFramesInRose() throws {
        let theme = ThemeTokens.ink
        let view = EmptyState(.error, title: "Couldn’t load", message: "Try again.")
            .environment(\.workshopTheme, theme)
        let bitmap = try Self.render(view, width: 200)
        #expect(Self.matches(bitmap.colorAt(x: 0, y: 0), theme.colors.rose))
        #expect(Self.matches(bitmap.colorAt(x: 4, y: 4), theme.colors.roseSoft))
    }

    @Test func primaryButtonFillsWithAccent() throws {
        let theme = ThemeTokens.ink
        let view = Button("Save tags") {}.buttonStyle(.workshop(.primary)).environment(\.workshopTheme, theme)
        let bitmap = try Self.render(view.fixedSize(), width: 120)
        let center = bitmap.colorAt(x: bitmap.pixelsWide / 2, y: 2)
        #expect(Self.matches(center, theme.colors.accent))
    }

    /// Night and Day have request colors of their own. The older themes keep the accent.
    @Test(arguments: ThemeTokens.all)
    func primaryButtonOnARequestCardFillsWithTheRequestColor(theme: ThemeTokens) throws {
        let view = Button("Allow once") {}.buttonStyle(.workshop(.primary)).requestColors().environment(\.workshopTheme, theme)
        let bitmap = try Self.render(view.fixedSize(), width: 120)
        #expect(Self.matches(bitmap.colorAt(x: bitmap.pixelsWide / 2, y: 2), theme.colors.requestFill))
    }

    @Test func streamingTextDrawsReleasedWordsOnly() throws {
        var pacer = StreamPacer()
        pacer.append("first second third fourth ")
        pacer.flush(at: 0)
        let full = try Self.render(StreamingText(text: pacer.received, phase: .finished, pacer: pacer, now: 5))
        let empty = try Self.render(StreamingText(text: "", phase: .streaming))
        #expect(Self.inkedPixels(full, ground: ThemeColor(red: 0, green: 0, blue: 0, alpha: 0)) > 0)
        #expect(full.pixelsHigh >= empty.pixelsHigh)
        let attributed = StreamingText.attributed(
            [StreamingTextRun(text: "a", opacity: 1), StreamingTextRun(text: " b", opacity: 0.5)], theme: .helms)
        #expect(String(attributed.characters) == "a b")
        #expect(attributed.runs.count == 2)
    }

    /// The size SwiftUI gives a view when its parent offers `width`.
    private static func fitted(_ view: some View, width: Double) -> CGSize {
        NSHostingController(rootView: view.environment(\.workshopTheme, .helms))
            .sizeThatFits(in: CGSize(width: width, height: 10_000))
    }

    /// A button keeps its whole label when its row runs out of room. A row that is too narrow must lay out
    /// differently; it may not cut the label to "Can…".
    @Test(arguments: ButtonVariant.allCases)
    func buttonsNeverShrinkBelowTheirLabel(_ variant: ButtonVariant) {
        let button = Button("Cancel") {}.buttonStyle(.workshop(variant, size: .small))
        #expect(Self.fitted(button, width: 8).width >= Self.fitted(button, width: 400).width)
    }

    /// The live select takes the control height and the full width it is offered.
    @Test func selectFillsItsRowAtControlHeight() {
        let select = Select("Connection", selection: .constant("sdk"),
                            options: [SelectOption("sdk", title: "Sample workspace")])
        let size = Self.fitted(select, width: 300)
        #expect(size.width == 300)
        #expect(size.height >= ThemeTokens.helms.size.controlSm)
    }

    @Test func confirmingDestructiveActionFitsANarrowRow() {
        let text = DestructiveActionText(trigger: "Decline…", question: "Decline this invite from Bob (Decline Test)?",
                                         confirm: "Decline")
        let row = HStack(spacing: ThemeTokens.helms.space.s2) {
            Button("Details") {}.buttonStyle(.workshop(.quiet, size: .small))
            Spacer()
            DestructiveAction(text, state: DestructiveActionState(phase: .confirming)) {}
            Button("Accept & connect") {}.buttonStyle(.workshop(.default, size: .small))
        }
        let theme = ThemeTokens.helms
        let twoRows = theme.size.controlSm * 2 + theme.space.s2
        #expect(Self.fitted(row, width: 435).height <= twoRows + 4)
    }

    @Test func publicInitializersRender() throws {
        var pacer = StreamPacer()
        pacer.append("x")
        let views: [AnyView] = [
            AnyView(StreamingText(text: "Hello there", phase: .stopped)),
            AnyView(CopyButton(value: "v", accessibilityName: "value", clipboard: DiscardingClipboard())),
            AnyView(DetailsPopover(title: "Details", fields: ComponentGallery.fields,
                                   clipboard: DiscardingClipboard()) { Text("Details") }),
            AnyView(DestructiveAction(ComponentGallery.uninstall) {}),
            AnyView(Select("Connection", selection: .constant("sdk"),
                           options: [SelectOption("sdk", title: "Sample workspace")])),
            AnyView(SelectableRow(isSelected: false, accessibilityName: "Row", action: {}) { Text("Row") }),
            AnyView(TagChips(chips: [], draft: .constant(""), onAdd: { _ in }, onRemove: { _ in })),
            AnyView(StatusLightMark(state: .busy)),
        ]
        for view in views {
            let bitmap = try Self.render(view.environment(\.workshopTheme, .helmsDark), width: 240)
            #expect(bitmap.pixelsHigh > 0)
        }
    }
}
