import AppKit
import CoreGraphics
import Darwin
import Foundation
import ImageIO
import SwiftUI
import Testing
import UIBase
import UniformTypeIdentifiers
import WorkshopContracts
import WorkshopPanels
import WorkshopPanelsV4
import WorkshopTheme
import WorkshopUI

@Suite("Phase 3 + PR D — Full-Spectrum Native Primitives, Workspace Jail & 4-Theme Snapshots")
struct Phase3FullSpectrumAndSnapshotTests {

    // MARK: - Helpers for Disposable Local Fixtures & Bitmap Assertions

    private static func makeDirectory(at url: URL) throws {
        if Darwin.mkdir(url.path, 0o700) != 0 && errno != EEXIST {
            throw NSError(domain: NSPOSIXErrorDomain, code: Int(errno))
        }
    }

    private static func makeSymlink(at linkURL: URL, target targetURL: URL) throws {
        if Darwin.symlink(targetURL.path, linkURL.path) != 0 {
            throw NSError(domain: NSPOSIXErrorDomain, code: Int(errno))
        }
    }

    private static func removeTree(at url: URL) {
        let path = url.path
        var st = stat()
        guard lstat(path, &st) == 0 else { return }
        if (st.st_mode & S_IFMT) == S_IFDIR {
            if let dir = opendir(path) {
                defer { closedir(dir) }
                while let entry = readdir(dir) {
                    let name = withUnsafePointer(to: entry.pointee.d_name) { ptr in
                        ptr.withMemoryRebound(to: CChar.self, capacity: Int(NAME_MAX) + 1) {
                            String(cString: $0)
                        }
                    }
                    if name == "." || name == ".." { continue }
                    removeTree(at: url.appendingPathComponent(name))
                }
            }
            _ = Darwin.rmdir(path)
        } else {
            _ = Darwin.unlink(path)
        }
    }

    private static func makeScratchWorkspace() throws -> URL {
        let base = URL.temporaryDirectory
            .appendingPathComponent("workshop-phase3-tests-\(UUID().uuidString)", isDirectory: true)
        try makeDirectory(at: base)
        return base
    }

    private static func writeSolidPNG(to url: URL, width: Int = 96, height: Int = 64, red: CGFloat, green: CGFloat, blue: CGFloat) throws {
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            throw NSError(domain: "Phase3Tests", code: 1)
        }
        ctx.setFillColor(CGColor(srgbRed: red, green: green, blue: blue, alpha: 1))
        ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))
        ctx.setFillColor(CGColor(srgbRed: 1 - red, green: 1 - green, blue: 1 - blue, alpha: 1))
        ctx.fill(CGRect(x: 12, y: 12, width: width - 24, height: height - 24))
        guard let cgImage = ctx.makeImage(),
              let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else {
            throw NSError(domain: "Phase3Tests", code: 2)
        }
        CGImageDestinationAddImage(dest, cgImage, nil)
        guard CGImageDestinationFinalize(dest) else {
            throw NSError(domain: "Phase3Tests", code: 3)
        }
    }

    private static func writeTwoPagePDF(to url: URL) throws {
        var mediaBox = CGRect(x: 0, y: 0, width: 240, height: 320)
        guard let consumer = CGDataConsumer(url: url as CFURL),
              let ctx = CGContext(consumer: consumer, mediaBox: &mediaBox, nil) else {
            throw NSError(domain: "Phase3Tests", code: 4)
        }
        for page in 1...2 {
            ctx.beginPDFPage(nil)
            ctx.setFillColor(CGColor(srgbRed: 0.96, green: 0.96, blue: 0.98, alpha: 1))
            ctx.fill(mediaBox)
            ctx.setFillColor(CGColor(srgbRed: page == 1 ? 0.2 : 0.6, green: 0.35, blue: 0.75, alpha: 1))
            ctx.fill(CGRect(x: 24, y: 200, width: 192, height: 40))
            ctx.endPDFPage()
        }
        ctx.closePDF()
    }

    @MainActor
    private static func renderBitmap<V: View>(
        _ view: V,
        theme: ThemeTokens,
        width: CGFloat = 560,
        allowedRoots: [URL] = []
    ) throws -> NSBitmapImageRep {
        let wrapped = view
            .frame(width: width)
            .background(theme.colors.bg000.color)
            .environment(\.workshopTheme, theme)
            .environment(\.panelMediaAllowedRoots, allowedRoots)
        let renderer = ImageRenderer(content: wrapped)
        renderer.scale = 1
        let image = try #require(renderer.cgImage)
        return NSBitmapImageRep(cgImage: image)
    }

    @MainActor
    private static func nonGroundPixelCount(in bitmap: NSBitmapImageRep, theme: ThemeTokens) -> Int {
        let groundRenderer = ImageRenderer(content: Rectangle().fill(theme.colors.bg000.color).frame(width: 2, height: 2))
        groundRenderer.scale = 1
        guard let groundCG = groundRenderer.cgImage,
              let ground = NSBitmapImageRep(cgImage: groundCG).colorAt(x: 0, y: 0)?.usingColorSpace(.sRGB) else {
            return 0
        }
        var count = 0
        for y in stride(from: 0, to: bitmap.pixelsHigh, by: 3) {
            for x in stride(from: 0, to: bitmap.pixelsWide, by: 3) {
                guard let c = bitmap.colorAt(x: x, y: y)?.usingColorSpace(.sRGB) else { continue }
                if abs(c.redComponent - ground.redComponent) > 0.02
                    || abs(c.greenComponent - ground.greenComponent) > 0.02
                    || abs(c.blueComponent - ground.blueComponent) > 0.02 {
                    count += 1
                }
            }
        }
        return count
    }

    // MARK: - 1. Contract & Core Registry Locking

    @MainActor
    @Test("All 12 Phase 3 component kinds round-trip Codable, reject v0.3 downgrade, and stay locked in PanelNodeRendererRegistry")
    func phase3KindsContractAndCoreLocking() throws {
        let phase3Kinds: [PolyglotPanelComponentKind] = [
            .checklist, .stepper, .keyValue, .progress,
            .treeView, .kanban, .codeBlock, .markdown,
            .image, .beforeAfter, .carousel, .documentPreview,
        ]
        let registry = PanelNodeRendererRegistry()

        for kind in phase3Kinds {
            #expect(PolyglotPanelComponentKind.allCases.contains(kind))
            let encoded = try JSONEncoder().encode(kind)
            let decoded = try JSONDecoder().decode(PolyglotPanelComponentKind.self, from: encoded)
            #expect(decoded == kind)

            let v4Doc = PolyglotPanelDocument(
                contract: PolyglotPanelContractID.canonical,
                panelID: "phase3.\(kind.rawValue)",
                revision: 1,
                root: PolyglotPanelNode(id: "n-\(kind.rawValue)", kind: kind)
            )
            #expect(v4Doc.isValid, "v4 document should accept \(kind.rawValue)")

            let downgraded = PolyglotPanelDocument(
                contract: "ade/panel@0.3",
                panelID: "phase3.old.\(kind.rawValue)",
                revision: 1,
                root: PolyglotPanelNode(id: "n-\(kind.rawValue)", kind: kind)
            )
            #expect(!downgraded.isValid, "v0.3 document must reject \(kind.rawValue)")

            #expect(registry.hasRenderer(for: kind), "Missing built-in renderer for \(kind.rawValue)")
            let hijacked = registry.register(kind: kind, pluginID: "evil.thirdparty") { _ in AnyView(EmptyView()) }
            #expect(!hijacked, "Core kind \(kind.rawValue) must remain locked against third-party override")
            registry.unregister(kind: kind)
            #expect(registry.hasRenderer(for: kind), "Core kind \(kind.rawValue) must not be removable")
        }
    }

    // MARK: - 2. Swift Charts v2 Parsing & 8-Type Rendering

    @Test("PanelChartModel preserves v1 backward compatibility and parses all 8 Swift Charts v2 types + multi-series datasets")
    func chartV2ModelParsingAndAliases() throws {
        #expect(PanelChartType.parse("bar") == .bar)
        #expect(PanelChartType.parse("stacked_bar") == .stackedBar)
        #expect(PanelChartType.parse("stackedBar") == .stackedBar)
        #expect(PanelChartType.parse("line") == .line)
        #expect(PanelChartType.parse("area") == .area)
        #expect(PanelChartType.parse("pie") == .pie)
        #expect(PanelChartType.parse("doughnut") == .donut)
        #expect(PanelChartType.parse("scatter") == .scatter)
        #expect(PanelChartType.parse("spark") == .sparkline)

        // Legacy v1 syntax stays 100% compatible and defaults to .bar
        let legacyDoc = try #require(OpenUILangTranslator.translate(#"root = Chart("Burn-Down", [("S1", 137), ("S5", 94), ("S9", 42)])"#))
        let legacyModel = PanelChartModel.from(node: legacyDoc.root)
        #expect(legacyModel.chartType == .bar)
        #expect(legacyModel.points.count == 3)
        #expect(legacyModel.points[0].label == "S1")
        #expect(legacyModel.points[0].value == 137)
        #expect(!legacyModel.isMultiSeries)

        // Multi-series OpenUI syntax with explicit chartType & unit
        let multiSource = """
        root = Chart(
          "Latency Breakdown",
          chartType: "stackedBar",
          unit: "ms",
          showLegend: true,
          series: [
            { "name": "Parse", "tone": "accent", "points": [{ "label": "PR1", "value": 12 }, { "label": "PR3", "value": 8 }] },
            { "name": "Render", "tone": "success", "points": [{ "label": "PR1", "value": 18 }, { "label": "PR3", "value": 11 }] }
          ]
        )
        """
        let multiDoc = try #require(OpenUILangTranslator.translate(multiSource))
        let multiModel = PanelChartModel.from(node: multiDoc.root)
        #expect(multiModel.chartType == .stackedBar)
        #expect(multiModel.unit == "ms")
        #expect(multiModel.isMultiSeries)
        #expect(multiModel.seriesNames == ["Parse", "Render"])
        #expect(multiModel.points.count == 4)
    }

    @MainActor
    @Test("All 8 Apple Swift Charts v2 types render non-empty themed bitmaps across all 4 themes", arguments: ThemeTokens.all.map(\.id))
    func allEightChartTypesRenderAcrossFourThemes(themeID: String) throws {
        _ = NSApplication.shared
        let theme = try #require(ThemeTokens.named(themeID))

        for chartType in PanelChartType.allCases {
            let points: [PanelChartPoint] = [
                PanelChartPoint(id: "a1", label: "Q1", value: 24, xValue: 1, series: "Core"),
                PanelChartPoint(id: "a2", label: "Q2", value: 42, xValue: 2, series: "Core"),
                PanelChartPoint(id: "a3", label: "Q3", value: 36, xValue: 3, series: "Core"),
                PanelChartPoint(id: "b1", label: "Q1", value: 14, xValue: 1.5, series: "Plugins"),
                PanelChartPoint(id: "b2", label: "Q2", value: 28, xValue: 2.5, series: "Plugins"),
                PanelChartPoint(id: "b3", label: "Q3", value: 31, xValue: 3.5, series: "Plugins"),
            ]
            let model = PanelChartModel(
                title: "Metric (\(chartType.rawValue))",
                chartType: chartType,
                points: chartType == .pie || chartType == .donut || chartType == .sparkline ? Array(points.prefix(3)) : points,
                unit: "ms"
            )
            let view = PanelChartsV2View(nodeID: "chart-\(chartType.rawValue)", model: model)
            #expect(view.componentDescriptor.atomicLevel == .organism)
            let bitmap = try Self.renderBitmap(view, theme: theme, width: 420)
            #expect(bitmap.pixelsWide >= 420)
            #expect(bitmap.pixelsHigh >= 60, "Chart \(chartType.rawValue) collapsed in \(themeID)")
            #expect(Self.nonGroundPixelCount(in: bitmap, theme: theme) > 40, "Chart \(chartType.rawValue) drew empty frame in \(themeID)")
        }
    }

    // MARK: - 3. Workflows, Hierarchy, Code & Markdown Unit Logic

    @Test("PanelChecklistState tracks toggle, bulk select-all/clear, and progress cleanly")
    func checklistStateTransitions() {
        let items = [
            PanelChecklistItem(id: "c1", label: "Verify Charts allowlist", checked: true, categoryTag: "Go"),
            PanelChecklistItem(id: "c2", label: "Audit O_NOFOLLOW jail", checked: false, categoryTag: "Security"),
            PanelChecklistItem(id: "c3", label: "Snapshot all 4 themes", checked: false),
        ]
        var state = PanelChecklistState(items: items)
        #expect(state.completedCount == 1)
        #expect(state.totalCount == 3)
        #expect(!state.isAllSelected)
        #expect(!state.isEmptySelection)

        state.toggle("c2")
        #expect(state.completedCount == 2)
        state.selectAll()
        #expect(state.isAllSelected)
        #expect(state.progress == 1.0)
        state.clearAll()
        #expect(state.isEmptySelection)
        #expect(state.progress == 0.0)
    }

    @Test("PanelStepperState enforces Step 1 of N bounds, hides Previous Step on Step 1, and gates invalid advancement")
    func stepperWizardBoundsAndValidation() {
        var state = PanelStepperState(stepCount: 3, initialIndex: 0)
        #expect(state.stepPositionLabel == "Step 1 of 3")
        #expect(!state.canGoPrevious, "Previous Step MUST be hidden/disabled on Step 1 of N")
        #expect(!state.isLastStep)
        let prevOnFirst = state.goPrevious()
        #expect(!prevOnFirst)

        // Blocked while validation fails
        let blockedNext = state.goNext(isCurrentStepValid: false)
        #expect(!blockedNext)
        #expect(state.currentIndex == 0)

        // Valid advance to Step 2
        let toStep2 = state.goNext(isCurrentStepValid: true)
        #expect(toStep2)
        #expect(state.stepPositionLabel == "Step 2 of 3")
        #expect(state.canGoPrevious)

        // Back to Step 1
        let backToStep1 = state.goPrevious()
        #expect(backToStep1)
        #expect(state.stepPositionLabel == "Step 1 of 3")
        #expect(!state.canGoPrevious)

        // Advance to completion
        let step2Again = state.goNext(isCurrentStepValid: true)
        let step3 = state.goNext(isCurrentStepValid: true)
        #expect(step2Again)
        #expect(step3)
        #expect(state.isLastStep)
        #expect(state.stepPositionLabel == "Step 3 of 3")
        let completed = state.goNext(isCurrentStepValid: true)
        #expect(completed)
        #expect(state.isCompleted)
    }

    @Test("PanelProgressModel resolves fractions and warning/danger threshold tones accurately")
    func progressThresholdsAndClamping() {
        let model = PanelProgressModel(
            title: "Memory Budget",
            value: 82,
            total: 100,
            style: .radial,
            tone: .success,
            warningThreshold: 0.75,
            dangerThreshold: 0.90
        )
        #expect(model.resolvedFraction() == 0.82)
        #expect(model.resolvedTone(fraction: 0.50) == .success)
        #expect(model.resolvedTone(fraction: 0.82) == .warning)
        #expect(model.resolvedTone(fraction: 0.95) == .danger)
        #expect(model.resolvedFraction(boundValue: 150) == 1.0)
        #expect(model.resolvedFraction(boundValue: -10) == 0.0)

        let indeterminate = PanelProgressModel(title: "Indexing", value: nil)
        #expect(indeterminate.resolvedFraction() == nil)
    }

    @Test("PanelTreeFlattener expands lazily and preserves hierarchy depth and technical casing")
    func treeFlattenerLazyExpansion() {
        let items = [
            PanelTreeItem(
                id: "pkg",
                label: "packages/workshop-panels",
                expanded: true,
                children: [
                    PanelTreeItem(
                        id: "src",
                        label: "Sources/WorkshopPanelsV4",
                        expanded: false,
                        children: [
                            PanelTreeItem(id: "charts", label: "PanelChartsV2View.swift"),
                        ]
                    ),
                ]
            ),
            PanelTreeItem(id: "readme", label: "README.md"),
        ]

        let initialExpanded = PanelTreeFlattener.defaultExpandedIDs(in: items)
        #expect(initialExpanded == ["pkg"])

        let collapsedRows = PanelTreeFlattener.flatten(items, expandedIDs: initialExpanded)
        #expect(collapsedRows.map(\.id) == ["pkg", "src", "readme"])
        #expect(collapsedRows.map(\.depth) == [0, 1, 0])

        let fullyExpanded = PanelTreeFlattener.flatten(items, expandedIDs: ["pkg", "src"])
        #expect(fullyExpanded.map(\.id) == ["pkg", "src", "charts", "readme"])
        #expect(fullyExpanded[2].depth == 2)
        #expect(fullyExpanded[2].item.label == "PanelChartsV2View.swift")
    }

    @Test("PanelKanbanView collapses columns responsively and caps card badges at <= 2")
    func kanbanResponsiveCollapseAndBadgeCap() {
        #expect(PanelKanbanView.responsiveColumnCount(columnCount: 3, availableWidth: 720) == 3)
        #expect(PanelKanbanView.responsiveColumnCount(columnCount: 3, availableWidth: 460) == 2)
        #expect(PanelKanbanView.responsiveColumnCount(columnCount: 3, availableWidth: 320) == 1)

        let card = PanelKanbanCard(
            id: "k1",
            title: "Ship Phase 3",
            subtitle: "Native Swift Charts & Media",
            statusLabel: "In Progress",
            statusTone: .accent,
            categoryTag: "UI",
            assignee: "genui-p3"
        )
        #expect(card.badgeCount == 2)
        #expect(card.badgeCount <= 2)
    }

    @Test("PanelCodeHighlighterSupport highlights multi-line code across all 4 themes preserving exact text", arguments: ThemeTokens.all.map(\.id))
    func codeHighlighterLineSplittingAcrossThemes(themeID: String) throws {
        let theme = try #require(ThemeTokens.named(themeID))
        let code = """
        /* multi-line
           block comment */
        let target: String = "@helms-ai/panel@0.4"
        """
        let lines = PanelCodeHighlighterSupport.highlightedLines(code: code, language: "swift", theme: theme)
        #expect(lines.count == 3)
        #expect(String(lines[0].characters) == "/* multi-line")
        #expect(String(lines[1].characters) == "   block comment */")
        #expect(String(lines[2].characters) == #"let target: String = "@helms-ai/panel@0.4""#)
    }

    // MARK: - 4. Strict Workspace-Jailed Media & Zero-Execution Document Preview

    @Test("PanelLocalMediaJail blocks remote URLs, missing roots, traversal, and O_NOFOLLOW symlinks while permitting verified workspace assets")
    func mediaJailStrictSecurityEnforcement() throws {
        let workspace = try Self.makeScratchWorkspace()
        let outside = try Self.makeScratchWorkspace()
        defer {
            Self.removeTree(at: workspace)
            Self.removeTree(at: outside)
        }

        let assetsDir = workspace.appendingPathComponent("assets", isDirectory: true)
        try Self.makeDirectory(at: assetsDir)
        let validPNG = assetsDir.appendingPathComponent("chart.png")
        try Self.writeSolidPNG(to: validPNG, red: 0.2, green: 0.5, blue: 0.8)

        let secretPNG = outside.appendingPathComponent("secret.png")
        try Self.writeSolidPNG(to: secretPNG, red: 0.9, green: 0.1, blue: 0.1)

        // File symlink escaping workspace
        let escapingFileLink = assetsDir.appendingPathComponent("escape.png")
        try Self.makeSymlink(at: escapingFileLink, target: secretPNG)

        // Directory symlink escaping workspace
        let escapingDirLink = workspace.appendingPathComponent("linked-dir")
        try Self.makeSymlink(at: escapingDirLink, target: outside)

        // 1. Remote & non-local URLs unconditionally denied
        for remote in [
            "https://example.com/image.png",
            "http://127.0.0.1:8080/leak.png",
            "//cdn.example.com/asset.png",
            "data:image/png;base64,AAAA",
            "javascript:alert(1)",
            "file://evil.example/etc/passwd",
        ] {
            #expect(
                PanelLocalMediaJail.validatePath(remote, allowedRoots: [workspace]) == .denied(.remoteURLDenied),
                "Must deny remote URL: \(remote)"
            )
        }

        // 2. Empty roots fail closed
        #expect(PanelLocalMediaJail.validatePath(validPNG.path, allowedRoots: []) == .denied(.noAllowedRoots))

        // 3. Traversal & outside workspace denied
        #expect(PanelLocalMediaJail.validatePath("../\(outside.lastPathComponent)/secret.png", allowedRoots: [workspace]) == .denied(.outsideWorkspaceJail))
        #expect(PanelLocalMediaJail.validatePath(secretPNG.path, allowedRoots: [workspace]) == .denied(.outsideWorkspaceJail))
        #expect(PanelLocalMediaJail.validatePath("/etc/hosts", allowedRoots: [workspace]) == .denied(.outsideWorkspaceJail))

        // 4. Symlink file and symlink directory denied via O_NOFOLLOW
        #expect(PanelLocalMediaJail.validatePath(escapingFileLink.path, allowedRoots: [workspace]) == .denied(.symlinkDenied))
        #expect(PanelLocalMediaJail.validatePath("assets/escape.png", allowedRoots: [workspace]) == .denied(.symlinkDenied))
        #expect(PanelLocalMediaJail.validatePath("linked-dir/secret.png", allowedRoots: [workspace]) == .denied(.symlinkDenied))

        // 5. Directory target denied as non-regular file
        #expect(PanelLocalMediaJail.validatePath("assets", allowedRoots: [workspace]) == .denied(.notRegularFile))

        // 6. Verified local asset allowed via both relative and absolute paths
        if case .allowed(let canonical) = PanelLocalMediaJail.validatePath("assets/chart.png", allowedRoots: [workspace]) {
            #expect(canonical.lastPathComponent == "chart.png")
        } else {
            Issue.record("Expected relative workspace image to pass jail")
        }

        let thumb = PanelLocalMediaJail.loadVerifiedThumbnail(validPNG.path, allowedRoots: [workspace], maxPixelSize: 256)
        switch thumb {
        case .success(let image):
            #expect(image.size.width > 0 && image.size.height > 0)
        case .failure(let reason):
            Issue.record("Expected valid local thumbnail, got failure: \(reason)")
        }
    }

    @Test("PanelDocumentThumbnailRenderer renders local PDF, Markdown, and plain text without executing HTML or remote links")
    func documentPreviewZeroExecutionRendering() throws {
        let workspace = try Self.makeScratchWorkspace()
        defer { Self.removeTree(at: workspace) }

        let pdfURL = workspace.appendingPathComponent("spec.pdf")
        try Self.writeTwoPagePDF(to: pdfURL)

        let mdURL = workspace.appendingPathComponent("notes.md")
        try "# Architecture\n- Native Swift Charts\n- **O_NOFOLLOW** media jail\n".write(to: mdURL, atomically: true, encoding: .utf8)

        let txtURL = workspace.appendingPathComponent("summary.txt")
        try "Line 1: All checks passed.\nLine 2: Zero warnings.\n".write(to: txtURL, atomically: true, encoding: .utf8)

        let htmlURL = workspace.appendingPathComponent("active.html")
        try "<html><script>alert(1)</script></html>".write(to: htmlURL, atomically: true, encoding: .utf8)

        let pdfRes = try PanelDocumentThumbnailRenderer.render(rawPath: "spec.pdf", allowedRoots: [workspace], maxPixels: 240).get()
        #expect(pdfRes.kindLabel == "PDF")
        #expect(pdfRes.pageCount == 2)
        #expect(pdfRes.cgImage.width > 0 && pdfRes.cgImage.height > 0)

        let mdRes = try PanelDocumentThumbnailRenderer.render(rawPath: "notes.md", allowedRoots: [workspace], maxPixels: 240).get()
        #expect(mdRes.kindLabel == "Markdown")
        #expect(mdRes.pageCount == 1)
        #expect(mdRes.cgImage.width == 240 && mdRes.cgImage.height == 240)

        let txtRes = try PanelDocumentThumbnailRenderer.render(rawPath: "summary.txt", allowedRoots: [workspace], maxPixels: 240).get()
        #expect(txtRes.kindLabel == "Text")
        #expect(txtRes.cgImage.width == 240)

        // Active HTML & remote URLs must be rejected
        if case .success = PanelDocumentThumbnailRenderer.render(rawPath: "active.html", allowedRoots: [workspace]) {
            Issue.record("HTML files must not be rendered by PanelDocumentThumbnailRenderer")
        }
        if case .failure(let reason) = PanelDocumentThumbnailRenderer.render(rawPath: "https://evil.example/doc.pdf", allowedRoots: [workspace]) {
            #expect(reason == .remoteURLDenied)
        } else {
            Issue.record("Remote document URL must be denied")
        }
    }

    @Test("PanelBeforeAfterState clamps split ratio and steps cleanly for keyboard accessibility")
    func beforeAfterSplitRatioLogic() {
        var state = PanelBeforeAfterState(initialRatio: 0.5)
        #expect(state.percentageText == "50%")
        state.step(by: 0.1)
        #expect(state.percentageText == "60%")
        state.setRatio(2.0)
        #expect(state.ratio == PanelBeforeAfterState.maxRatio)
        state.setRatio(-1.0)
        #expect(state.ratio == PanelBeforeAfterState.minRatio)
    }

    // MARK: - 5. OpenUI Lang & A2UI Full-Spectrum Translation

    @Test("OpenUILangTranslator and A2UITranslator parse all 12 Phase 3 primitives cleanly")
    func translatorsSupportAllPhase3Primitives() throws {
        let openUI = """
        c1 = Checklist("Release Triage", [("Verify ratchet", true), ("Check snapshots", false)], actionLabel: "Approve")
        s1 = Stepper("Deploy Wizard", [
          { "id": "env", "title": "Environment", "fields": [{ "id": "target", "label": "Target", "kind": "text", "required": true }] },
          { "id": "confirm", "title": "Confirm", "summary": "Ready to roll out." }
        ])
        kv = KeyValue("Metadata", [("Contract", "@helms-ai/panel@0.4"), ("Branch", "genui/phase-3")], columns: 2)
        pr = Progress("Coverage", 78, total: 100, style: "radial", warningThreshold: 0.75)
        tr = TreeView("Package Graph", [{ "id": "root", "label": "packages/workshop-panels", "expanded": true, "children": [{ "id": "c", "label": "PanelChartsV2View.swift" }] }])
        kb = Kanban("Sprint", [{ "id": "todo", "title": "Now", "cards": [{ "id": "t1", "title": "Phase 3", "statusLabel": "Active", "categoryTag": "UI" }] }])
        cd = CodeBlock("swift", "let ok = true", title: "Sample.swift", showLineNumbers: true)
        md = Markdown("**Zero** warnings across _all 4 themes_.", title: "Notes")
        im = Image("assets/before.png", "Local Screenshot")
        ba = BeforeAfter("assets/before.png", "assets/after.png", title: "Visual Diff")
        ca = Carousel("Highlights", [kv, pr], pageSize: 1)
        dp = DocumentPreview("spec.pdf", "Spec PDF")
        root = Stack([c1, s1, kv, pr, tr, kb, cd, md, im, ba, ca, dp])
        """
        let doc = try #require(OpenUILangTranslator.translate(openUI, panelID: "phase3.openui", revision: 1))
        #expect(doc.isValid, "Validation errors: \(doc.validationErrors)")
        let expectedKinds: [PolyglotPanelComponentKind] = [
            .checklist, .stepper, .keyValue, .progress,
            .treeView, .kanban, .codeBlock, .markdown,
            .image, .beforeAfter, .carousel, .documentPreview,
        ]
        #expect(doc.root.children?.map(\.kind) == expectedKinds)

        let a2uiJSON = """
        {
          "surfaceId": "phase3.a2ui",
          "beginRendering": { "root": "main" },
          "surfaceUpdate": {
            "components": [
              { "id": "main", "component": { "Column": { "children": ["n1","n2","n3","n4","n5","n6","n7","n8","n9","n10","n11","n12"] } } },
              { "id": "n1", "component": { "Checklist": { "title": "Tasks", "items": [{ "id": "a", "label": "One", "checked": true }] } } },
              { "id": "n2", "component": { "Wizard": { "title": "Setup", "steps": [{ "id": "s1", "title": "Step 1" }] } } },
              { "id": "n3", "component": { "KeyValue": { "title": "Info", "items": [{ "key": "k", "value": "v" }] } } },
              { "id": "n4", "component": { "Gauge": { "title": "CPU", "value": 45, "total": 100, "style": "radial" } } },
              { "id": "n5", "component": { "TreeView": { "title": "Files", "items": [{ "id": "f", "label": "a.swift" }] } } },
              { "id": "n6", "component": { "Kanban": { "title": "Board", "columns": [{ "id": "c", "title": "Done", "cards": [] }] } } },
              { "id": "n7", "component": { "CodeBlock": { "language": "swift", "code": "let x = 1" } } },
              { "id": "n8", "component": { "Markdown": { "markdown": "Hello **Workshop**" } } },
              { "id": "n9", "component": { "Image": { "path": "assets/a.png" } } },
              { "id": "n10", "component": { "BeforeAfter": { "beforePath": "a.png", "afterPath": "b.png" } } },
              { "id": "n11", "component": { "Carousel": { "items": [{ "title": "Slide 1" }] } } },
              { "id": "n12", "component": { "DocumentPreview": { "path": "doc.pdf" } } }
            ]
          }
        }
        """
        let a2ui = try #require(A2UITranslator.translate(a2uiJSON, revision: 1))
        #expect(a2ui.document.isValid)
        #expect(a2ui.document.root.children?.map(\.kind) == expectedKinds)
    }

    // MARK: - 6. PR D: 4-Theme Visual Snapshots & Streaming Layout Stability

    @MainActor
    @Test("PR D: Full-spectrum OpenUIGenerativeBlockView and GenerativeCanvasSurfaceView render cleanly across all 4 themes", arguments: ThemeTokens.all.map(\.id))
    func prDFourThemeFullSpectrumSnapshotSuite(themeID: String) async throws {
        _ = NSApplication.shared
        let theme = try #require(ThemeTokens.named(themeID))
        let workspace = try Self.makeScratchWorkspace()
        defer {
            Self.removeTree(at: workspace)
            PanelLocalMediaCache.shared.removeAll()
        }

        let beforeURL = workspace.appendingPathComponent("before.png")
        let afterURL = workspace.appendingPathComponent("after.png")
        let pdfURL = workspace.appendingPathComponent("report.pdf")
        try Self.writeSolidPNG(to: beforeURL, red: 0.25, green: 0.45, blue: 0.85)
        try Self.writeSolidPNG(to: afterURL, red: 0.20, green: 0.72, blue: 0.48)
        try Self.writeTwoPagePDF(to: pdfURL)

        // Preload verified local assets into cache so synchronous ImageRenderer captures full image pixels.
        _ = await PanelLocalMediaCache.shared.loadImage(path: "before.png", allowedRoots: [workspace])
        _ = await PanelLocalMediaCache.shared.loadImage(path: "after.png", allowedRoots: [workspace])
        _ = await PanelLocalMediaCache.shared.loadDocument(path: "report.pdf", allowedRoots: [workspace])

        let showcaseSource = """
        kpis = KPIGrid([
          MetricCard("Debt", "0", delta: "-9", trend: "down", tone: "success"),
          MetricCard("Themes", "4/4", tone: "accent")
        ])
        barChart = Chart("Bucket Burn-Down", [("P1", 18), ("P2", 9), ("P3", 9)], chartType: "bar")
        lineChart = Chart("Velocity", [("W1", 12), ("W2", 24), ("W3", 38)], chartType: "line")
        donutChart = Chart("Mix", [("Native", 82), ("Canvas", 18)], chartType: "donut")
        tabs = Tabs([
          Tab("Overview", Markdown("**Native** SwiftUI inside Tabs across _all 4 themes_.")),
          Tab("Specs", KeyValue([("Contract", "@helms-ai/panel@0.4"), ("Mode", "Offline")], columns: 2))
        ])
        tl = Timeline("Delivery", [("Charts v2", "Swift Charts", "success"), ("Media Jail", "O_NOFOLLOW", "accent")])
        chk = Checklist("Pre-Flight", [("Zero raw literals", true), ("InspectableComponent", true), ("4-theme snapshots", false)])
        tree = TreeView("WorkshopPanelsV4", [{ "id": "root", "label": "WorkshopPanelsV4", "expanded": true, "children": [{ "id": "f1", "label": "PanelChartsV2View.swift", "badge": "Charts" }] }])
        board = Kanban("Queue", [
          { "id": "ready", "title": "Ready", "tone": "accent", "cards": [{ "id": "c1", "title": "Charts v2", "statusLabel": "Done", "statusTone": "success", "categoryTag": "Viz" }] },
          { "id": "ship", "title": "Ship", "tone": "success", "cards": [{ "id": "c2", "title": "4-Theme Snapshots", "statusLabel": "Verified", "statusTone": "success" }] }
        ])
        wiz = Stepper("Release Gate", [
          { "id": "s1", "title": "Validate", "summary": "Confirm ratchet is burned to 0." },
          { "id": "s2", "title": "Ship", "summary": "Commit cleanly." }
        ])
        prog = Progress("Build Health", 92, total: 100, style: "radial", tone: "success")
        code = CodeBlock("swift", "import Charts\\nstruct MetricChart: InspectableComponent {}", title: "MetricChart.swift")
        localImg = Image("before.png", "Verified Local Snapshot")
        blockedImg = Image("https://evil.example/remote.png", "Blocked Remote Asset")
        diffImg = BeforeAfter("before.png", "after.png", title: "Theme Comparison")
        carousel = Carousel("Slides", [
          { "id": "sl1", "title": "Slide 1", "subtitle": "First slide", "badge": "1/2" },
          { "id": "sl2", "title": "Slide 2", "subtitle": "Second slide", "badge": "2/2" }
        ], pageSize: 1)
        docPreview = DocumentPreview("report.pdf", "Release Report PDF")
        actions = ActionBar([("Verify", "workshop.verify"), ("Inspect", "workshop.inspect")])
        root = Stack([kpis, barChart, lineChart, donutChart, tabs, tl, chk, tree, board, wiz, prog, code, localImg, blockedImg, diffImg, carousel, docPreview, actions])
        """

        let dispatcher = HostAuthorizedPanelCommandDispatcher()
        let blockView = OpenUIGenerativeBlockView(
            blockID: "prd-full-\(themeID)",
            format: "openui",
            source: showcaseSource,
            isStreaming: false,
            dispatcher: dispatcher
        )

        // 1. NSHostingView fitting size validation
        let host = NSHostingView(
            rootView: blockView
                .frame(width: 580)
                .environment(\.workshopTheme, theme)
                .environment(\.panelMediaAllowedRoots, [workspace])
        )
        host.layoutSubtreeIfNeeded()
        #expect(host.fittingSize.width > 200)
        #expect(host.fittingSize.height > 800, "Full-spectrum showcase rendered too small in \(themeID): \(host.fittingSize)")

        // 2. ImageRenderer 4-theme bitmap validation
        let bitmap = try Self.renderBitmap(blockView, theme: theme, width: 580, allowedRoots: [workspace])
        #expect(bitmap.pixelsWide >= 580)
        #expect(bitmap.pixelsHigh > 800)
        #expect(Self.nonGroundPixelCount(in: bitmap, theme: theme) > 500)

        // 3. GenerativeCanvasSurfaceView (allowed SVG + denied remote URL fallback) across all 4 themes
        let validCanvas = GenerativeCanvasSurfaceView(
            surfaceID: "prd-canvas-ok-\(themeID)",
            title: "Architecture Canvas",
            html: #"<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 320 120"><rect width="320" height="120" fill="var(--accent)"/></svg>"#,
            preferredHeight: 160,
            dispatcher: dispatcher
        )
        let canvasHost = NSHostingView(
            rootView: validCanvas.frame(width: 520).environment(\.workshopTheme, theme)
        )
        canvasHost.layoutSubtreeIfNeeded()
        #expect(canvasHost.fittingSize.height >= 160)

        let blockedCanvas = GenerativeCanvasSurfaceView(
            surfaceID: "prd-canvas-blocked-\(themeID)",
            title: "Blocked Remote Canvas",
            html: #"<img src="https://evil.example/tracker.png"/>"#,
            preferredHeight: 160,
            dispatcher: dispatcher
        )
        let blockedBitmap = try Self.renderBitmap(blockedCanvas, theme: theme, width: 520)
        #expect(blockedBitmap.pixelsHigh > 60)
        #expect(Self.nonGroundPixelCount(in: blockedBitmap, theme: theme) > 40)

        // 4. Streaming partial-fence graceful render
        let streamingView = OpenUIGenerativeBlockView(
            blockID: "prd-stream-\(themeID)",
            format: "openui",
            source: "k1 = MetricCard(\"Live\", \"OK\", tone: \"success\")\nroot = Stack([k1",
            isStreaming: true,
            dispatcher: dispatcher
        )
        let streamingBitmap = try Self.renderBitmap(streamingView, theme: theme, width: 520)
        #expect(streamingBitmap.pixelsHigh > 40)
    }

    @MainActor
    @Test("PR D: Dark and light Workshop themes produce visually distinct rendered pixels for Phase 3 primitives")
    func darkAndLightThemesProduceDistinctPixels() throws {
        _ = NSApplication.shared
        let source = """
        c = Chart("Latency", [("A", 14), ("B", 29), ("C", 19)], chartType: "bar")
        k = Checklist("Checks", [("Charts", true), ("Media", false)])
        root = Stack([c, k])
        """
        let view = OpenUIGenerativeBlockView(blockID: "theme-diff", format: "openui", source: source)
        let helms = try Self.renderBitmap(view, theme: .helms, width: 460)
        let light = try Self.renderBitmap(view, theme: .helmsLight, width: 460)
        let dark = try Self.renderBitmap(view, theme: .helmsDark, width: 460)
        let ink = try Self.renderBitmap(view, theme: .ink, width: 460)

        #expect(helms.tiffRepresentation != light.tiffRepresentation)
        #expect(dark.tiffRepresentation != light.tiffRepresentation)
        #expect(ink.tiffRepresentation != light.tiffRepresentation)
    }

    @MainActor
    @Test("PR D: Streaming OpenUIGenerativeBlockView maintains zero height oscillation across incremental chunks and repeated layouts", arguments: ThemeTokens.all.map(\.id))
    func streamingUpdatesHaveZeroHeightOscillation(themeID: String) throws {
        _ = NSApplication.shared
        let theme = try #require(ThemeTokens.named(themeID))

        let chunks: [String] = [
            "m1 = MetricCard(\"Debt\", \"0\", tone: \"success\")\nroot = Stack([m1])",
            "m1 = MetricCard(\"Debt\", \"0\", tone: \"success\")\nchk = Checklist(\"Tasks\", [(\"Verify\", true)])\nroot = Stack([m1, chk])",
            "m1 = MetricCard(\"Debt\", \"0\", tone: \"success\")\nchk = Checklist(\"Tasks\", [(\"Verify\", true)])\nchart = Chart(\"Trend\", [(\"S1\", 10), (\"S2\", 20)], chartType: \"bar\")\nroot = Stack([m1, chk, chart])",
            "m1 = MetricCard(\"Debt\", \"0\", tone: \"success\")\nchk = Checklist(\"Tasks\", [(\"Verify\", true)])\nchart = Chart(\"Trend\", [(\"S1\", 10), (\"S2\", 20)], chartType: \"bar\")\ncode = CodeBlock(\"swift\", \"let ok = true\")\nroot = Stack([m1, chk, chart, code])",
        ]

        let host = NSHostingView(
            rootView: OpenUIGenerativeBlockView(blockID: "stream-stable", format: "openui", source: chunks[0], isStreaming: true)
                .frame(width: 520)
                .environment(\.workshopTheme, theme)
        )
        host.layoutSubtreeIfNeeded()
        var previousHeight = host.fittingSize.height
        #expect(previousHeight > 40)

        for (index, chunk) in chunks.enumerated() {
            let isStillStreaming = index < chunks.count - 1
            host.rootView = OpenUIGenerativeBlockView(
                blockID: "stream-stable",
                format: "openui",
                source: chunk,
                isStreaming: isStillStreaming
            )
            .frame(width: 520)
            .environment(\.workshopTheme, theme)
            host.layoutSubtreeIfNeeded()
            let firstPass = host.fittingSize.height

            // Repeated layout passes on identical state must exhibit zero oscillation.
            host.layoutSubtreeIfNeeded()
            let secondPass = host.fittingSize.height
            #expect(abs(secondPass - firstPass) < 0.5, "Height oscillated between layout passes in \(themeID): \(firstPass) vs \(secondPass)")

            // Monotonic growth as new blocks arrive (no sudden collapse).
            #expect(firstPass + 1.0 >= previousHeight, "Height regressed on streaming chunk \(index) in \(themeID): \(previousHeight) -> \(firstPass)")
            previousHeight = firstPass
        }
    }

    @Test("PanelCarouselView hides PaginationBar on single page and shows it across multiple pages via UIBase.PagedSlice")
    func carouselPaginationVisibilityRule() {
        let single = PagedSlice(allItems: ["one"], page: 0, pageSize: 1)
        #expect(!single.isPaginationVisible)
        #expect(single.totalPages == 1)

        let multi = PagedSlice(allItems: ["one", "two", "three"], page: 0, pageSize: 1)
        #expect(multi.isPaginationVisible)
        #expect(multi.totalPages == 3)
    }

    @MainActor
    @Test("All Phase 3 views declare accurate InspectableComponent descriptors and propagate custom registries into Stepper & Carousel children")
    func phase3InspectableDescriptorsAndNestedRegistryPropagation() throws {
        _ = NSApplication.shared
        let theme = try #require(ThemeTokens.named("helms"))
        let store = PanelProjectionStore()

        #expect(PanelChartsV2View(node: PolyglotPanelNode(id: "c", kind: .chart)).componentDescriptor.atomicLevel == .organism)
        #expect(PanelChecklistView(node: PolyglotPanelNode(id: "cl", kind: .checklist)).componentDescriptor.atomicLevel == .organism)
        #expect(PanelStepperView(node: PolyglotPanelNode(id: "st", kind: .stepper)).componentDescriptor.atomicLevel == .organism)
        #expect(PanelKeyValueView(node: PolyglotPanelNode(id: "kv", kind: .keyValue)).componentDescriptor.atomicLevel == .molecule)
        #expect(PanelProgressView(node: PolyglotPanelNode(id: "pr", kind: .progress)).componentDescriptor.atomicLevel == .molecule)
        #expect(PanelTreeView(node: PolyglotPanelNode(id: "tr", kind: .treeView)).componentDescriptor.atomicLevel == .organism)
        #expect(PanelKanbanView(node: PolyglotPanelNode(id: "kb", kind: .kanban)).componentDescriptor.atomicLevel == .organism)
        #expect(PanelCodeBlockView(node: PolyglotPanelNode(id: "cd", kind: .codeBlock)).componentDescriptor.atomicLevel == .organism)
        #expect(PanelMarkdownView(node: PolyglotPanelNode(id: "md", kind: .markdown)).componentDescriptor.atomicLevel == .molecule)
        #expect(PanelImageView(node: PolyglotPanelNode(id: "im", kind: .image)).componentDescriptor.atomicLevel == .molecule)
        #expect(PanelBeforeAfterView(node: PolyglotPanelNode(id: "ba", kind: .beforeAfter)).componentDescriptor.atomicLevel == .organism)
        #expect(PanelCarouselView(node: PolyglotPanelNode(id: "ca", kind: .carousel)).componentDescriptor.atomicLevel == .organism)
        #expect(PanelDocumentPreviewView(node: PolyglotPanelNode(id: "dp", kind: .documentPreview)).componentDescriptor.atomicLevel == .molecule)

        // KeyValue responsive column collapse
        #expect(PanelKeyValueView.effectiveColumnCount(requested: 2, availableWidth: 500) == 2)
        #expect(PanelKeyValueView.effectiveColumnCount(requested: 2, availableWidth: 320) == 1)

        // Nested custom registry propagation through Stepper & Carousel
        let customRegistry = PanelNodeRendererRegistry()
        let customKind = PolyglotPanelComponentKind(rawValue: "acme.phase3.probe")
        var renderedIDs: [String] = []
        let registered = customRegistry.register(kind: customKind, pluginID: "acme.phase3") { ctx in
            renderedIDs.append(ctx.node.id)
            return AnyView(Text(verbatim: ctx.node.title ?? ctx.node.id))
        }
        #expect(registered)

        let stepperNode = PolyglotPanelNode(
            id: "wiz-prop",
            kind: .stepper,
            title: "Wizard",
            children: [PolyglotPanelNode(id: "nested-stepper-custom", kind: customKind, title: "Step Body")]
        )
        let carouselNode = PolyglotPanelNode(
            id: "car-prop",
            kind: .carousel,
            title: "Carousel",
            children: [PolyglotPanelNode(id: "nested-carousel-custom", kind: customKind, title: "Slide Body")]
        )
        let rootNode = PolyglotPanelNode(id: "prop-root", kind: .column, children: [stepperNode, carouselNode])
        let host = NSHostingView(
            rootView: PolyglotPanelNodeView(node: rootNode, store: store, registry: customRegistry)
                .frame(width: 480)
                .environment(\.workshopTheme, theme)
        )
        host.layoutSubtreeIfNeeded()
        #expect(renderedIDs.contains("nested-stepper-custom"))
        #expect(renderedIDs.contains("nested-carousel-custom"))
    }
}
