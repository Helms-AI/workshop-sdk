import AppKit
import SwiftUI
import Testing
import UIBase
import WorkshopTheme
@testable import WorkshopUI

@MainActor
@Suite("WorkshopUI Templates")
struct TemplatesTests {
    // MARK: - ComponentDescriptor Conformance

    @Test func componentDescriptorsReportExpectedAtomicLevelsAndKinds() {
        let divider = ResizeDivider(width: 320, defaultWidth: 300) { _ in }
        #expect(divider.componentDescriptor.atomicLevel == .atom)
        #expect(divider.componentDescriptor.kind == .control)
        #expect(divider.componentDescriptor.name == "Resize Divider")

        let resizable = ResizableSplit(
            secondaryWidth: 320,
            onResize: { _, _ in },
            primary: { Text("Primary") },
            secondary: { Text("Secondary") }
        )
        #expect(resizable.componentDescriptor.atomicLevel == .template)
        #expect(resizable.componentDescriptor.kind == .panel)

        let responsive = ResponsiveSplit(
            leading: { Text("Leading") },
            trailing: { Text("Trailing") }
        )
        #expect(responsive.componentDescriptor.atomicLevel == .template)
        #expect(responsive.componentDescriptor.kind == .panel)

        let shell = WindowShell(
            bar: { Text("Bar") },
            content: { Text("Content") },
            footer: { Text("Footer") }
        )
        #expect(shell.componentDescriptor.atomicLevel == .page)
        #expect(shell.componentDescriptor.kind == .surface)

        let footerBar = StatusFooterBar(
            leading: { Text("Ready") },
            trailing: { Text("v1") }
        )
        #expect(footerBar.componentDescriptor.atomicLevel == .template)
        #expect(footerBar.componentDescriptor.kind == .surface)

        let sheet = SheetFrame(title: "Workspace Settings", onDone: {}) {
            Text("Body")
        }
        #expect(sheet.componentDescriptor.atomicLevel == .template)
        #expect(sheet.componentDescriptor.kind == .surface)
        #expect(sheet.componentDescriptor.name == "Workspace Settings")

        let wizard = WizardFrame(
            title: "Connect Provider",
            steps: ["Select", "Verify", "Finish"],
            currentStep: 0,
            primaryTitle: "Continue",
            onBack: {},
            onPrimary: {},
            onCancel: {}
        ) {
            Text("Step 1")
        }
        #expect(wizard.componentDescriptor.atomicLevel == .template)
        #expect(wizard.componentDescriptor.kind == .surface)

        let popover = PopoverFrame(title: "Quick Actions") {
            Text("Details")
        }
        #expect(popover.componentDescriptor.atomicLevel == .template)
        #expect(popover.componentDescriptor.kind == .surface)
        #expect(popover.componentDescriptor.name == "Quick Actions")
    }

    // MARK: - ResizableSplit Logic

    @Test func resizableSplitCollapseAndWidthClampingPreservePrimaryMinimum() {
        let split = ResizableSplit(
            secondaryWidth: 360,
            isSecondaryVisible: true,
            minimumSecondaryWidth: 260,
            maximumSecondaryWidth: 520,
            mainMinimumWidth: 480,
            collapseThreshold: 700,
            onResize: { _, _ in },
            primary: { Text("Primary") },
            secondary: { Text("Secondary") }
        )

        #expect(!split.showsSecondary(for: 699))
        #expect(split.showsSecondary(for: 700))
        #expect(split.showsSecondary(for: 1200))

        // Available 900 with mainMinimum 480 leaves at most 420 for secondary.
        #expect(split.resolvedSecondaryWidth(proposed: 500, availableWidth: 900) == 420)
        // Never drops below minimumSecondaryWidth.
        #expect(split.resolvedSecondaryWidth(proposed: 120, availableWidth: 1200) == 260)
        // Never exceeds maximumSecondaryWidth.
        #expect(split.resolvedSecondaryWidth(proposed: 700, availableWidth: 1600) == 520)

        let hiddenSplit = ResizableSplit(
            secondaryWidth: 320,
            isSecondaryVisible: false,
            onResize: { _, _ in },
            primary: { Text("Primary") },
            secondary: { Text("Secondary") }
        )
        #expect(!hiddenSplit.showsSecondary(for: 1400))
    }

    // MARK: - ResponsiveSplit Logic

    @Test func responsiveSplitSwitchesOrientationAtBreakpointAndClampsLeadingWidth() {
        let split = ResponsiveSplit(
            breakpoint: 760,
            leadingFraction: 0.48,
            leadingMinWidth: 340,
            leadingMaxWidth: 470,
            showsDivider: true,
            leading: { Text("Leading") },
            trailing: { Text("Trailing") }
        )

        #expect(split.orientation(for: 759) == .vertical)
        #expect(split.orientation(for: 760) == .horizontal)
        #expect(split.orientation(for: 1200) == .horizontal)

        // At 1200 * 0.48 = 576 -> clamped to leadingMaxWidth (470).
        #expect(split.resolvedLeadingWidth(for: 1200, gap: 16) == 470)
        // At 760 * 0.48 = 364.8 -> within [340, 470].
        #expect(split.resolvedLeadingWidth(for: 760, gap: 16) == 364.8)
        // Narrow budget where 340 is still above 0.48 * 700 = 336 -> clamped to 340.
        #expect(split.resolvedLeadingWidth(for: 700, gap: 16) == 340)
    }

    // MARK: - WizardFrame Anti-AI-Slop Invariants

    @Test func wizardFrameHidesPreviousOnFirstStepAndShowsDisabledReasonOnlyWhenDisabled() {
        let step0Disabled = WizardFrame(
            title: "Setup",
            steps: ["Account", "Repository", "Confirm"],
            currentStep: 0,
            primaryTitle: "Next",
            isPrimaryEnabled: false,
            disabledReason: "Choose a provider to continue",
            onBack: {},
            onPrimary: {},
            onCancel: {}
        ) {
            Text("Account step")
        }

        #expect(step0Disabled.clampedStep == 0)
        #expect(!step0Disabled.showsPreviousButton)
        #expect(step0Disabled.stepProgressLabel == "Step 1 of 3")
        #expect(step0Disabled.visibleDisabledReason == "Choose a provider to continue")

        let step1Enabled = WizardFrame(
            title: "Setup",
            steps: ["Account", "Repository", "Confirm"],
            currentStep: 1,
            primaryTitle: "Next",
            isPrimaryEnabled: true,
            disabledReason: "Should stay hidden when enabled",
            onBack: {},
            onPrimary: {},
            onCancel: {}
        ) {
            Text("Repository step")
        }

        #expect(step1Enabled.clampedStep == 1)
        #expect(step1Enabled.showsPreviousButton)
        #expect(step1Enabled.stepProgressLabel == "Step 2 of 3")
        #expect(step1Enabled.visibleDisabledReason == nil)

        let outOfRange = WizardFrame(
            title: "Setup",
            steps: ["Account", "Confirm"],
            currentStep: 99,
            primaryTitle: "Finish",
            isPrimaryEnabled: false,
            disabledReason: "   ",
            onBack: {},
            onPrimary: {},
            onCancel: {}
        ) {
            Text("Confirm step")
        }

        #expect(outOfRange.clampedStep == 1)
        #expect(outOfRange.showsPreviousButton)
        #expect(outOfRange.stepProgressLabel == "Step 2 of 2")
        #expect(outOfRange.visibleDisabledReason == nil)
    }

    // MARK: - Rendering Verification

    @Test func allTemplatesRenderCleanlyAcrossStatesAndThemes() throws {
        let views: [(String, CGSize, AnyView)] = [
            (
                "ResizeDivider",
                CGSize(width: 24, height: 120),
                AnyView(ResizeDivider(width: 320) { _ in })
            ),
            (
                "ResizableSplit-Expanded",
                CGSize(width: 960, height: 320),
                AnyView(
                    ResizableSplit(
                        secondaryWidth: 300,
                        isSecondaryVisible: true,
                        onResize: { _, _ in },
                        primary: { Text("Primary Stage") },
                        secondary: { Text("Inspector") }
                    )
                )
            ),
            (
                "ResizableSplit-Collapsed",
                CGSize(width: 600, height: 320),
                AnyView(
                    ResizableSplit(
                        secondaryWidth: 300,
                        isSecondaryVisible: true,
                        collapseThreshold: 700,
                        onResize: { _, _ in },
                        primary: { Text("Primary Stage") },
                        secondary: { Text("Inspector") }
                    )
                )
            ),
            (
                "ResponsiveSplit-Wide",
                CGSize(width: 900, height: 300),
                AnyView(
                    ResponsiveSplit(
                        leading: { Text("Leading Column") },
                        trailing: { Text("Trailing Column") }
                    )
                )
            ),
            (
                "ResponsiveSplit-Stacked",
                CGSize(width: 540, height: 300),
                AnyView(
                    ResponsiveSplit(
                        leading: { Text("Top Section") },
                        trailing: { Text("Bottom Section") }
                    )
                )
            ),
            (
                "WindowShell",
                CGSize(width: 1020, height: 680),
                AnyView(
                    WindowShell(
                        bar: { Text("Top Bar").padding(8) },
                        content: { Text("Workbench Stage") },
                        footer: {
                            StatusFooterBar(
                                leading: { Text("Connected") },
                                center: { Text("main") },
                                trailing: { Text("UTF-8") }
                            )
                        }
                    )
                )
            ),
            (
                "SheetFrame-WithFooter",
                CGSize(width: 520, height: 320),
                AnyView(
                    SheetFrame(
                        title: "Edit Connection",
                        subtitle: "Local workspace",
                        onDone: {},
                        content: { Text("Form body").padding() },
                        footer: {
                            HStack {
                                Spacer()
                                Button("Save") {}
                                    .buttonStyle(.workshop(.primary))
                            }
                        }
                    )
                )
            ),
            (
                "WizardFrame-Step0-Disabled",
                CGSize(width: 560, height: 360),
                AnyView(
                    WizardFrame(
                        title: "Add Provider",
                        subtitle: "Configure a harness account",
                        steps: ["Provider", "Credentials", "Review"],
                        currentStep: 0,
                        primaryTitle: "Continue",
                        isPrimaryEnabled: false,
                        disabledReason: "Select a provider first",
                        onBack: {},
                        onPrimary: {},
                        onCancel: {}
                    ) {
                        Text("Provider picker").padding()
                    }
                )
            ),
            (
                "WizardFrame-Step1-Enabled",
                CGSize(width: 560, height: 360),
                AnyView(
                    WizardFrame(
                        title: "Add Provider",
                        steps: ["Provider", "Credentials", "Review"],
                        currentStep: 1,
                        primaryTitle: "Continue",
                        isPrimaryEnabled: true,
                        onBack: {},
                        onPrimary: {},
                        onCancel: {}
                    ) {
                        Text("Credentials form").padding()
                    }
                )
            ),
            (
                "PopoverFrame",
                CGSize(width: 280, height: 140),
                AnyView(
                    PopoverFrame(title: "Run Info", onDismiss: {}) {
                        Text("Exit code 0")
                    }
                )
            ),
        ]

        for (label, size, view) in views {
            let renderer = ImageRenderer(
                content: view
                    .frame(width: size.width, height: size.height)
                    .environment(\.adeTheme, .helms)
            )
            renderer.scale = 1
            let image = try #require(renderer.cgImage, "Failed to render \(label)")
            #expect(image.width == Int(size.width))
            #expect(image.height == Int(size.height))
        }
    }
}
