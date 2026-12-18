import AppKit
import SwiftUI
import Testing
import UIBase
import WorkshopTheme
@testable import WorkshopUI

@MainActor
@Suite("Atoms")
struct AtomsTests {
    private static func render(_ view: some View, theme: ThemeTokens, width: Double = 360) throws -> NSBitmapImageRep {
        let content = ThemedSample(theme: theme) { view }
            .frame(width: width)
        let renderer = ImageRenderer(content: content)
        renderer.scale = 1
        let image = try #require(renderer.cgImage)
        return NSBitmapImageRep(cgImage: image)
    }

    @Test func allNewAtomsDeclareAtomControlDescriptors() {
        let textInput = TextInput("Search plugins…", text: .constant(""), leadingSymbol: "magnifyingglass", isClearable: true)
        #expect(textInput.componentDescriptor.atomicLevel == .atom)
        #expect(textInput.componentDescriptor.kind == .control)
        #expect(textInput.componentDescriptor.name == "Search plugins…")

        let secureInput = SecureInput("API token…", text: .constant("tok"), accessibilityLabel: "API Token")
        #expect(secureInput.componentDescriptor.atomicLevel == .atom)
        #expect(secureInput.componentDescriptor.kind == .control)
        #expect(secureInput.componentDescriptor.name == "API Token")

        let textArea = TextArea("Notes…", text: .constant("Hello"), accessibilityLabel: "Workspace Notes")
        #expect(textArea.componentDescriptor.atomicLevel == .atom)
        #expect(textArea.componentDescriptor.kind == .control)
        #expect(textArea.componentDescriptor.name == "Workspace Notes")

        let toggleRow = ToggleRow("Auto-save", isOn: .constant(true))
        #expect(toggleRow.componentDescriptor.atomicLevel == .atom)
        #expect(toggleRow.componentDescriptor.kind == .control)
        #expect(toggleRow.componentDescriptor.name == "Auto-save")

        let protectedRow = ProtectedCapabilityRow(
            title: "Host Sandbox",
            state: ProtectedCapabilityState(isEnabled: true, isProtected: true, reason: "Enforced by kernel.")
        )
        #expect(protectedRow.componentDescriptor.atomicLevel == .atom)
        #expect(protectedRow.componentDescriptor.kind == .control)
        #expect(protectedRow.componentDescriptor.name == "Host Sandbox")
        #expect(protectedRow.statusText == "On · Protected")

        let iconButton = IconButton(systemName: "arrow.clockwise", accessibilityLabel: "Refresh") {}
        #expect(iconButton.componentDescriptor.atomicLevel == .atom)
        #expect(iconButton.componentDescriptor.kind == .control)
        #expect(iconButton.componentDescriptor.name == "Refresh")

        let progressBar = ProgressBar(value: 1.5, tone: .success, accessibilityLabel: "Build")
        #expect(progressBar.componentDescriptor.atomicLevel == .atom)
        #expect(progressBar.componentDescriptor.kind == .control)
        #expect(progressBar.value == 1.0)

        let clampedLow = ProgressBar(value: -0.25, accessibilityLabel: "Low")
        #expect(clampedLow.value == 0.0)

        let spinner = ActivitySpinner(tone: .accent, accessibilityLabel: "Syncing")
        #expect(spinner.componentDescriptor.atomicLevel == .atom)
        #expect(spinner.componentDescriptor.kind == .control)
        #expect(spinner.componentDescriptor.name == "Syncing")

        let skeletonBlock = SkeletonBlock(width: 80, accessibilityLabel: "Title placeholder")
        #expect(skeletonBlock.componentDescriptor.atomicLevel == .atom)
        #expect(skeletonBlock.componentDescriptor.kind == .control)

        let skeletonRows = SkeletonRows(label: "Loading plugins", count: 4)
        #expect(skeletonRows.componentDescriptor.atomicLevel == .atom)
        #expect(skeletonRows.componentDescriptor.kind == .control)
        #expect(skeletonRows.count == 4)

        let keycap = Keycap("⌘K")
        #expect(keycap.componentDescriptor.atomicLevel == .atom)
        #expect(keycap.componentDescriptor.kind == .control)
        #expect(keycap.keys == "⌘K")

        let disclosure = DisclosureSection("Details", isExpanded: .constant(true)) {
            Text("Body")
        }
        #expect(disclosure.componentDescriptor.atomicLevel == .atom)
        #expect(disclosure.componentDescriptor.kind == .control)
        #expect(disclosure.componentDescriptor.name == "Details")

        let menuRow = MenuRow("Open Palette", systemName: "command", shortcut: "⌘K", isSelected: true) {}
        #expect(menuRow.componentDescriptor.atomicLevel == .atom)
        #expect(menuRow.componentDescriptor.kind == .control)
        #expect(menuRow.componentDescriptor.name == "Open Palette")
    }

    @Test func protectedCapabilityRowStatusTextCoversAllStates() {
        let onProtected = ProtectedCapabilityRow(
            title: "A",
            state: ProtectedCapabilityState(isEnabled: true, isProtected: true)
        )
        let offProtected = ProtectedCapabilityRow(
            title: "B",
            state: ProtectedCapabilityState(isEnabled: false, isProtected: true)
        )
        let onEditable = ProtectedCapabilityRow(
            title: "C",
            state: ProtectedCapabilityState(isEnabled: true, isProtected: false)
        )
        let offEditable = ProtectedCapabilityRow(
            title: "D",
            state: ProtectedCapabilityState(isEnabled: false, isProtected: false)
        )

        #expect(onProtected.statusText == "On · Protected")
        #expect(offProtected.statusText == "Off · Protected")
        #expect(onEditable.statusText == "On")
        #expect(offEditable.statusText == "Off")
    }

    @Test(arguments: ThemeTokens.all)
    func textInputsRenderAcrossThemes(_ theme: ThemeTokens) throws {
        let sample = VStack(alignment: .leading, spacing: theme.space.s2) {
            TextField("Direct", text: .constant("value"))
                .textFieldStyle(.surface(isInvalid: false, isMonospaced: true))
            TextInput("Search plugins…", text: .constant(""), leadingSymbol: "magnifyingglass", isClearable: true)
            TextInput("Branch", text: .constant("main"), isInvalid: true, isMonospaced: true)
            SecureInput("API token…", text: .constant("secret"), leadingSymbol: "key")
            TextArea("Add notes…", text: .constant(""), accessibilityLabel: "Notes")
        }
        let bitmap = try Self.render(sample, theme: theme)
        #expect(bitmap.pixelsWide == 360)
        #expect(bitmap.pixelsHigh > 160)
    }

    @Test(arguments: ThemeTokens.all)
    func toggleControlsRenderAcrossThemes(_ theme: ThemeTokens) throws {
        let sample = VStack(alignment: .leading, spacing: theme.space.s2) {
            Toggle("Direct Switch", isOn: .constant(true)).toggleStyle(.switchControl)
            Toggle("Direct Checkbox", isOn: .constant(true)).toggleStyle(.checkboxControl)
            ToggleRow("Auto-save", subtitle: "Persist workspace layout", isOn: .constant(true))
            ToggleRow("Show hidden", isOn: .constant(false), style: .checkbox)
            ToggleRow("Remote sync", isOn: .constant(false), disabledReason: "Sign in to enable sync.")
            ProtectedCapabilityRow(
                title: "Sandbox confinement",
                subtitle: "Restricts filesystem access",
                state: ProtectedCapabilityState(
                    isEnabled: true,
                    isProtected: true,
                    reason: "Managed by the Workshop host kernel."
                )
            )
        }
        let bitmap = try Self.render(sample, theme: theme)
        #expect(bitmap.pixelsWide == 360)
        #expect(bitmap.pixelsHigh > 140)
    }

    @Test(arguments: ThemeTokens.all)
    func iconButtonKeycapDisclosureAndMenuRowRenderAcrossThemes(_ theme: ThemeTokens) throws {
        let sample = VStack(alignment: .leading, spacing: theme.space.s2) {
            HStack(spacing: theme.space.s2) {
                IconButton(systemName: "arrow.clockwise", accessibilityLabel: "Refresh") {}
                IconButton(systemName: "sidebar.left", accessibilityLabel: "Sidebar", isSelected: true) {}
                IconButton(systemName: "gearshape", accessibilityLabel: "Settings", size: .regular) {}
                Keycap("⌘K")
                Keycap("⇧⌘P")
            }
            DisclosureSection("Expanded", isExpanded: .constant(true)) {
                Tag("1 item", tone: .neutral)
            } content: {
                Text("Body")
            }
            DisclosureSection("Collapsed", isExpanded: .constant(false)) {
                Text("Hidden")
            }
            MenuRow("Command Palette", systemName: "command", shortcut: "⌘K") {}
            MenuRow("Helms Default", systemName: "paintpalette", isSelected: true) {} trailing: {
                Tag("ACTIVE", tone: .success)
            }
        }
        let bitmap = try Self.render(sample, theme: theme)
        #expect(bitmap.pixelsWide == 360)
        #expect(bitmap.pixelsHigh > 120)
    }

    @Test(arguments: ThemeTokens.all)
    func progressIndicatorsRenderAcrossThemes(_ theme: ThemeTokens) throws {
        let sample = VStack(alignment: .leading, spacing: theme.space.s2) {
            ProgressBar(value: 0.65, tone: .accent, accessibilityLabel: "Build")
            ProgressBar(value: nil, tone: .signal, accessibilityLabel: "Syncing")
            HStack(spacing: theme.space.s2) {
                ActivitySpinner(tone: .accent)
                SkeletonBlock(width: 120)
            }
            SkeletonRows(label: "Loading items", count: 2)
        }
        let bitmap = try Self.render(sample, theme: theme)
        #expect(bitmap.pixelsWide == 360)
        #expect(bitmap.pixelsHigh > 100)
    }
}
