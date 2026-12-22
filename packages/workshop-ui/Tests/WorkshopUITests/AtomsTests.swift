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

        let stepper = StepperField("Cooldown", value: .constant(8), in: 1...30, step: 1, unit: "s")
        #expect(stepper.componentDescriptor.atomicLevel == .atom)
        #expect(stepper.componentDescriptor.kind == .control)
        #expect(stepper.componentDescriptor.name == "Cooldown")
    }

    @Test(arguments: ThemeTokens.all)
    func stepperFieldAndAccentedCardRenderAcrossThemes(_ theme: ThemeTokens) throws {
        var current = 2.0
        let binding = Binding<Double>(get: { current }, set: { current = $0 })
        let stepper = StepperField("Size Delta", value: binding, in: -2...6, step: 0.5, unit: "pt", signed: true)
        stepper.stepBy(1)
        #expect(current == 2.5)
        stepper.stepBy(-2)
        #expect(current == 1.5)

        let accentedCard = Card(accent: .accent) {
            Text("Accented surface").padding(theme.space.s2)
        }
        #expect(accentedCard.componentDescriptor.properties.contains(ComponentProperty(name: "accent", value: "accent", group: "style")))
        let plainCard = Card {
            Text("Plain surface").padding(theme.space.s2)
        }
        #expect(plainCard.componentDescriptor.properties.isEmpty)

        // Mount StepperField inside an NSWindow to exercise button press and accessibility adjustable closures.
        _ = NSApplication.shared
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 220, height: 60),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.isReleasedWhenClosed = false
        let host = NSHostingView(
            rootView: stepper
                .environment(\.workshopTheme, theme)
                .environment(\.accessibilityEnabled, true)
        )
        window.contentView = host
        host.layoutSubtreeIfNeeded()
        host.displayIfNeeded()
        func pressAccessible(in node: NSObject) {
            let ax: AnyObject = node
            if ax.accessibilityRole?() == .button,
               let label = ax.accessibilityLabel?(),
               label.contains("Size Delta") {
                _ = ax.accessibilityPerformPress?()
            }
            if ax.accessibilityLabel?() == "Size Delta" {
                _ = ax.accessibilityPerformIncrement?()
                _ = ax.accessibilityPerformDecrement?()
            }
            for case let child as NSObject in ax.accessibilityChildren?() ?? [] {
                pressAccessible(in: child)
            }
        }
        pressAccessible(in: host)
        window.contentView = nil
        window.close()

        let sample = VStack(alignment: .leading, spacing: theme.space.s2) {
            stepper
            StepperField("Opacity", value: .constant(0.85), in: 0...1, step: 0.05)
                .disabled(true)
            accentedCard
            Card(accent: .signal) {
                Text("Active signal surface").padding(theme.space.s2)
            }
            Button("Selected Default") {}
                .buttonStyle(.workshop(.default, size: .small, isSelected: true))
        }
        let bitmap = try Self.render(sample, theme: theme)
        #expect(bitmap.pixelsWide == 360)
        #expect(bitmap.pixelsHigh > 100)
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

    @Test(arguments: ThemeTokens.all)
    func selectPreservesTrailingIndicatorZoneInLiveAppKitHostingView(_ theme: ThemeTokens) throws {
        _ = NSApplication.shared
        let width = 180
        let height = Int(theme.size.controlSm)
        let host = NSHostingView(
            rootView: Select(
                "Filter harnesses",
                selection: .constant("All States"),
                options: [
                    SelectOption("All States", title: "All States"),
                    SelectOption("Ready", title: "Ready"),
                ]
            )
            .frame(width: CGFloat(width), height: CGFloat(height))
            .environment(\.workshopTheme, theme)
            .environment(\.accessibilityEnabled, true)
        )
        host.frame = NSRect(x: 0, y: 0, width: width, height: height)
        let window = NSWindow(
            contentRect: host.frame,
            styleMask: [.borderless],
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

        // Verify AnyObject accessibilityLabel() and accessibilityTitle() bridge cleanly as String without NSAttributedString crashes.
        var foundLabels: [String] = []
        var selectA11yButton: AnyObject?
        func walkA11y(_ node: AnyObject) {
            if let label = node.accessibilityLabel?(), !label.isEmpty {
                foundLabels.append(label)
                if label == "Filter harnesses" {
                    selectA11yButton = node
                }
            }
            if let title = node.accessibilityTitle?(), !title.isEmpty {
                foundLabels.append(title)
            }
            if let children = node.accessibilityChildren?() {
                for child in children {
                    walkA11y(child as AnyObject)
                }
            }
        }
        walkA11y(host)
        #expect(foundLabels.contains("Filter harnesses"))

        let rep = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        host.cacheDisplay(in: host.bounds, to: rep)

        let scaleX = Double(rep.pixelsWide) / Double(width)
        let scaleY = Double(rep.pixelsHigh) / Double(height)
        let midY = Int((Double(height) * 0.5) * scaleY)
        // Sample quiet interior field ground vs trailing disclosure indicator ground (avoiding center chevron strokes).
        let fieldX = Int((Double(width) - Double(theme.size.controlXs) - 18.0) * scaleX)
        let indicatorCornerX = Int((Double(width) - 3.0) * scaleX)
        let indicatorCornerY = Int(3.0 * scaleY)

        let fieldColor = try #require(rep.colorAt(x: fieldX, y: midY)?.usingColorSpace(.sRGB))
        let indicatorColor = try #require(rep.colorAt(x: indicatorCornerX, y: indicatorCornerY)?.usingColorSpace(.sRGB))

        let delta = abs(fieldColor.redComponent - indicatorColor.redComponent)
            + abs(fieldColor.greenComponent - indicatorColor.greenComponent)
            + abs(fieldColor.blueComponent - indicatorColor.blueComponent)
        #expect(
            delta > 0.015,
            "Live NSHostingView Select must preserve SelectFace's distinct trailing indicator zone rather than collapsing into an AppKit borderless NSPopUpButton"
        )

        // Exercise SelectMenuAnchor menu construction, checkmark state, and option dispatch without blocking on modal NSMenu popUp.
        var pickedValue = "All States"
        let pickedBinding = Binding(get: { pickedValue }, set: { pickedValue = $0 })
        var capturedMenu: NSMenu?
        var capturedSelected: NSMenuItem?
        let options = [
            SelectOption("All States", title: "All States"),
            SelectOption("Ready", title: "Ready"),
        ]
        let coordinator = SelectMenuAnchor<String>.Coordinator(
            trigger: 0,
            options: options,
            selection: pickedBinding
        )
        let anchorView = NSView(frame: NSRect(x: 0, y: 0, width: 180, height: 28))
        window.contentView?.addSubview(anchorView)
        let triggeredAnchor = SelectMenuAnchor(
            trigger: 1,
            options: options,
            selection: pickedBinding,
            customPresenter: { menu, selected, _ in
                capturedMenu = menu
                capturedSelected = selected
            }
        )
        triggeredAnchor.dispatchTriggerIfNeeded(on: anchorView, coordinator: coordinator)
        #expect(capturedMenu == nil, "The menu must not open inside the view update that asks for it")
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.05))
        let menu = try #require(capturedMenu)
        #expect(menu.items.count == 2)
        #expect(capturedSelected?.title == "All States")
        #expect(capturedSelected?.state == .on)
        coordinator.pickOption(menu.items[1])
        #expect(pickedValue == "Ready")

        // Exercise the Select button's live AXPress action while attached to NSWindow using empty options (skips modal NSMenu popUp).
        let emptySelectHost = NSHostingView(
            rootView: VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    Select("Empty select", selection: .constant("All"), options: [SelectOption<String>]())
                        .frame(width: 148)
                    Spacer()
                }
                Spacer(minLength: 0)
            }
            .frame(width: 400, height: 320)
            .environment(\.workshopTheme, theme)
            .environment(\.accessibilityEnabled, true)
        )
        emptySelectHost.frame = NSRect(x: 0, y: 0, width: 400, height: 320)
        window.setContentSize(NSSize(width: 400, height: 320))
        window.contentView = emptySelectHost
        emptySelectHost.layoutSubtreeIfNeeded()
        selectA11yButton = nil
        func findEmptySelect(_ node: AnyObject) {
            if node.accessibilityLabel?() == "Empty select" {
                selectA11yButton = node
            }
            for child in node.accessibilityChildren?() ?? [] {
                findEmptySelect(child as AnyObject)
            }
        }
        findEmptySelect(emptySelectHost)
        let resolvedSelect = try #require(selectA11yButton)
        let selectFrame = try #require(resolvedSelect.accessibilityFrame?())
        #expect(
            selectFrame.height <= theme.size.controlSm + 2,
            "Select inside an unconstrained 320pt VStack must stay clamped to controlSm (\(theme.size.controlSm)pt), got \(selectFrame.height)pt"
        )
        #expect(resolvedSelect.accessibilityPerformPress?() == true)
        emptySelectHost.layoutSubtreeIfNeeded()
    }
}
