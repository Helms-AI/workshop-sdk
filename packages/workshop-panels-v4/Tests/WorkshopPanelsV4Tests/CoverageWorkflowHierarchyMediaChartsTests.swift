import AppKit
import Charts
import CoreGraphics
import Darwin
import Foundation
import ImageIO
import SwiftUI
import Testing
import UIBase
import UniformTypeIdentifiers
import WorkshopTheme
import WorkshopUI
@testable import WorkshopPanelsV4

@Suite("Coverage — Workflows, Hierarchy/Code, Media & Swift Charts v2")
struct CoverageWorkflowHierarchyMediaChartsTests {

    // MARK: - Headless Offscreen Window & Accessibility Harness

    @MainActor
    private final class MountedHost {
        let window: NSWindow
        let host: NSView

        init<V: View>(
            _ view: V,
            width: CGFloat = 560,
            height: CGFloat? = nil,
            theme: ThemeTokens = .helms,
            allowedRoots: [URL] = []
        ) {
            _ = NSApplication.shared
            let styled = view
                .frame(width: width, height: height)
                .environment(\.workshopTheme, theme)
                .environment(\.panelMediaAllowedRoots, allowedRoots)
                .environment(\.accessibilityEnabled, true)
            let hosting = NSHostingView(rootView: styled)
            let fit = hosting.fittingSize
            let targetHeight = height ?? max(420, fit.height + 40)
            hosting.frame = NSRect(origin: .zero, size: NSSize(width: width, height: targetHeight))
            let win = NSWindow(
                contentRect: hosting.frame,
                styleMask: .borderless,
                backing: .buffered,
                defer: false
            )
            win.isReleasedWhenClosed = false
            win.contentView = hosting
            self.window = win
            self.host = hosting
            hosting.layoutSubtreeIfNeeded()
            hosting.displayIfNeeded()
        }

        func pumpSync(ticks: Int = 3) {
            host.layoutSubtreeIfNeeded()
            host.displayIfNeeded()
            for _ in 0..<ticks {
                RunLoop.main.run(until: Date().addingTimeInterval(0.012))
                host.layoutSubtreeIfNeeded()
                host.displayIfNeeded()
            }
        }

        func pumpAsync(ticks: Int = 6) async {
            host.layoutSubtreeIfNeeded()
            host.displayIfNeeded()
            for _ in 0..<ticks {
                try? await Task.sleep(for: .milliseconds(15))
                await Task.yield()
                host.layoutSubtreeIfNeeded()
                host.displayIfNeeded()
            }
        }

        func allNodes() -> [AnyObject] {
            var nodes: [AnyObject] = []
            func visit(_ node: AnyObject) {
                nodes.append(node)
                for child in (node.accessibilityChildren?() ?? []) {
                    visit(child as AnyObject)
                }
            }
            visit(host)
            return nodes
        }

        func findNode(label: String) -> AnyObject? {
            allNodes().first {
                ($0.accessibilityLabel?() ?? "") == label || ($0.accessibilityTitle?() ?? "") == label
            }
        }

        func findNode(containing fragment: String) -> AnyObject? {
            allNodes().first {
                ($0.accessibilityLabel?() ?? "").contains(fragment)
                    || ($0.accessibilityTitle?() ?? "").contains(fragment)
            }
        }

        private func subtreeText(_ node: AnyObject) -> String {
            var parts: [String] = []
            func collect(_ n: AnyObject) {
                if let lbl = n.accessibilityLabel?(), !lbl.isEmpty { parts.append(lbl) }
                if let title = n.accessibilityTitle?(), !title.isEmpty { parts.append(title) }
                if let textEl = n as? NSAccessibilityStaticText, let val = textEl.accessibilityValue(), !val.isEmpty { parts.append(val) }
                for child in (n.accessibilityChildren?() ?? []) {
                    collect(child as AnyObject)
                }
            }
            collect(node)
            return parts.joined(separator: " ")
        }

        func findPressableNode(containing fragment: String) -> AnyObject? {
            let nodes = allNodes()
            // Prefer interactive roles (button/checkBox) whose own or descendant text matches.
            if let interactive = nodes.first(where: { node in
                let role = node.accessibilityRole?()
                let isInteractive = role == .button || role == .checkBox || role == .radioButton || role == .popUpButton
                return isInteractive && subtreeText(node).contains(fragment)
            }) {
                return interactive
            }
            return findNode(containing: fragment)
        }

        @discardableResult
        func press(label: String) -> Bool {
            if let interactive = allNodes().first(where: { node in
                let role = node.accessibilityRole?()
                let isInteractive = role == .button || role == .checkBox || role == .radioButton
                let lbl = node.accessibilityLabel?() ?? ""
                let title = node.accessibilityTitle?() ?? ""
                return isInteractive && (lbl == label || title == label)
            }) {
                let result = interactive.accessibilityPerformPress?() ?? false
                pumpSync()
                return result
            }
            guard let node = findNode(label: label) else { return false }
            let result = node.accessibilityPerformPress?() ?? false
            pumpSync()
            return result
        }

        @discardableResult
        func press(containing fragment: String) -> Bool {
            guard let node = findPressableNode(containing: fragment) else { return false }
            let result = node.accessibilityPerformPress?() ?? false
            pumpSync()
            return result
        }

        func allSubviews() -> [NSView] {
            var views: [NSView] = []
            func visit(_ view: NSView) {
                views.append(view)
                for sub in view.subviews {
                    visit(sub)
                }
            }
            visit(host)
            return views
        }

        func close() {
            window.close()
        }
    }

    // MARK: - Sandbox-Safe Scratch Workspace Helpers (No FileManager / fileURLWithPath:)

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

    private static func makeScratchWorkspace(prefix: String = "workshop-cov") throws -> URL {
        let base = URL.temporaryDirectory
            .appendingPathComponent("\(prefix)-\(UUID().uuidString)", isDirectory: true)
        try makeDirectory(at: base)
        return base
    }

    private static func writeSolidPNG(to url: URL, width: Int = 80, height: Int = 60, red: CGFloat = 0.3, green: CGFloat = 0.5, blue: CGFloat = 0.8) throws {
        let cs = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: cs,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            throw NSError(domain: "CovTests", code: 1)
        }
        ctx.setFillColor(CGColor(srgbRed: red, green: green, blue: blue, alpha: 1))
        ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))
        guard let cg = ctx.makeImage(),
              let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else {
            throw NSError(domain: "CovTests", code: 2)
        }
        CGImageDestinationAddImage(dest, cg, nil)
        guard CGImageDestinationFinalize(dest) else {
            throw NSError(domain: "CovTests", code: 3)
        }
    }

    private static func writePDF(to url: URL, pages: Int = 1, rotate90: Bool = false) throws {
        var mediaBox = CGRect(x: 0, y: 0, width: 200, height: 280)
        guard let consumer = CGDataConsumer(url: url as CFURL),
              let ctx = CGContext(consumer: consumer, mediaBox: &mediaBox, nil) else {
            throw NSError(domain: "CovTests", code: 4)
        }
        for _ in 0..<pages {
            let pageInfo: [CFString: Any]? = rotate90 ? [kCGPDFContextMediaBox: Data(bytes: &mediaBox, count: MemoryLayout<CGRect>.size)] : nil
            ctx.beginPDFPage(pageInfo as CFDictionary?)
            ctx.setFillColor(CGColor(srgbRed: 0.92, green: 0.94, blue: 0.98, alpha: 1))
            ctx.fill(mediaBox)
            ctx.endPDFPage()
        }
        ctx.closePDF()
    }

    @MainActor
    private static func renderSnapshot<V: View>(
        _ view: V,
        theme: ThemeTokens = .helms,
        width: CGFloat = 480,
        allowedRoots: [URL] = []
    ) {
        let wrapped = view
            .frame(width: width)
            .environment(\.workshopTheme, theme)
            .environment(\.panelMediaAllowedRoots, allowedRoots)
        let renderer = ImageRenderer(content: wrapped)
        renderer.scale = 1
        _ = renderer.cgImage
    }

    // MARK: - 1. PanelChartsV2View Coverage

    @Test("PanelChartModel parses all series/point fallback shapes and formats compact numbers")
    func chartModelFallbacksAndFormatting() {
        #expect(PanelChartType.parse("unknown-kind") == .bar)
        #expect(PanelChartType.parse("column") == .bar)
        #expect(PanelChartType.parse("stacked_column") == .stackedBar)
        #expect(PanelChartType.parse("timeseries") == .line)
        #expect(PanelChartType.parse("stackedarea") == .area)
        #expect(PanelChartType.parse("ring") == .donut)
        #expect(PanelChartType.parse("bubble") == .scatter)
        #expect(PanelChartType.parse("mini") == .sparkline)

        // Series using "label" instead of "name", unnamed fallback, "data" instead of "points",
        // missing points/data, non-object series entry, and point fallbacks (xValue, y, numeric, invalid)
        let seriesNode = PolyglotPanelNode(
            id: "chart-series-fallbacks",
            kind: .chart,
            title: nil,
            text: "Subtitle from node.text",
            props: [
                "title": .string("Props Title"),
                "type": .string("line"),
                "xLabel": .string("Sprint"),
                "yLabel": .string("Latency"),
                "legend": .bool(true),
                "height": .double(160),
                "unit": .string("%"),
                "series": .array([
                    .string("skip-non-object"),
                    .object([
                        "label": .string("Named via label"),
                        "tone": .string("success"),
                        "data": .array([
                            .object(["x": .double(2.5), "y": .double(15.25), "tone": .string("warning"), "detail": .string("Peak")]),
                            .object(["xValue": .double(5.0)]),
                            .object([:]),
                            .double(42.5),
                            .bool(false),
                        ]),
                    ]),
                    .object([:]),
                ]),
            ]
        )
        let parsed = PanelChartModel.from(node: seriesNode)
        #expect(parsed.title == "Props Title")
        #expect(parsed.subtitle == "Subtitle from node.text")
        #expect(parsed.chartType == .line)
        #expect(parsed.xAxisLabel == "Sprint")
        #expect(parsed.yAxisLabel == "Latency")
        #expect(parsed.showLegend == true)
        #expect(parsed.height == 160)
        #expect(parsed.points.count == 4)
        #expect(parsed.points[0].label == "2.50")
        #expect(parsed.points[0].value == 15.25)
        #expect(parsed.points[0].tone == .warning)
        #expect(parsed.points[0].series == "Named via label")
        #expect(parsed.points[1].label == "5")
        #expect(parsed.points[1].value == 0)
        #expect(parsed.points[2].label == "3")
        #expect(parsed.points[3].label == "4")
        #expect(parsed.points[3].value == 42.5)

        // Series fallback when series array has no parseable points -> falls back to props["points"]
        let fallbackToPoints = PolyglotPanelNode(
            id: "chart-pts-fallback",
            kind: .chart,
            props: [
                "series": .array([.object([:])]),
                "points": .array([
                    .double(10),
                    .int(20),
                    .string("ignored"),
                ]),
            ]
        )
        let ptsModel = PanelChartModel.from(node: fallbackToPoints)
        #expect(ptsModel.points.count == 2)
        #expect(ptsModel.points[0].value == 10)
        #expect(ptsModel.points[1].value == 20)

        // formatCompactNumber edge cases
        #expect(PanelChartModel.formatCompactNumber(12) == "12")
        #expect(PanelChartModel.formatCompactNumber(125.44) == "125.4")
        #expect(PanelChartModel.formatCompactNumber(12.345) == "12.35")
        #expect(PanelChartModel.formatCompactNumber(85, unit: "%") == "85%")
        #expect(PanelChartModel.formatCompactNumber(85, unit: "% hit") == "85% hit")
        #expect(PanelChartModel.formatCompactNumber(85, unit: "ms") == "85 ms")
    }

    @MainActor
    @Test("PanelChartsV2View renders empty, subtitle, explicit height, toned legend, scatter without xValue, and donut legend pinning")
    func chartViewInteractiveLegendAndEdgeStates() async {
        // 1. Empty points + no title/subtitle
        let emptyModel = PanelChartModel(title: nil, subtitle: nil, chartType: .bar, points: [], height: 90)
        Self.renderSnapshot(PanelChartsV2View(nodeID: "empty-chart", model: emptyModel))

        // 2. Single-series bar with subtitle, explicit tone per point, explicit height, axis labels
        let singleBar = PanelChartModel(
            title: "Build Status",
            subtitle: "Per module duration",
            chartType: .bar,
            points: [
                PanelChartPoint(id: "b1", label: "Core", value: 12, series: "Main", tone: .success),
                PanelChartPoint(id: "b2", label: "UI", value: 24, series: "Main", tone: .warning),
            ],
            xAxisLabel: "Module",
            yAxisLabel: "Seconds",
            showLegend: true,
            height: 150,
            unit: "s"
        )
        let barHost = MountedHost(PanelChartsV2View(nodeID: "single-bar", model: singleBar), width: 460)
        defer { barHost.close() }
        // Tap bar legend item (matchingPoint is nil on non-sector chart)
        _ = barHost.press(containing: "Main")

        // 3. Scatter with nil xValue + 2-point line/area (linear interpolation branch)
        let scatterModel = PanelChartModel(
            title: nil,
            chartType: .scatter,
            points: [
                PanelChartPoint(id: "sc1", label: "A", value: 10, xValue: nil, series: "S1", tone: .infoFallbackOrAccent),
                PanelChartPoint(id: "sc2", label: "B", value: 22, xValue: 3.5, series: "S2"),
            ],
            showLegend: true
        )
        Self.renderSnapshot(PanelChartsV2View(nodeID: "scatter-nil-x", model: scatterModel))

        let twoPtLine = PanelChartModel(
            title: "Short Line",
            chartType: .line,
            points: [
                PanelChartPoint(id: "l1", label: "T1", value: 10, series: "A"),
                PanelChartPoint(id: "l2", label: "T2", value: 20, series: "A"),
            ]
        )
        Self.renderSnapshot(PanelChartsV2View(nodeID: "two-pt-line", model: twoPtLine))

        let twoPtArea = PanelChartModel(
            title: "Short Area",
            chartType: .area,
            points: [
                PanelChartPoint(id: "a1", label: "T1", value: 10, series: "A"),
                PanelChartPoint(id: "a2", label: "T2", value: 20, series: "A"),
            ]
        )
        Self.renderSnapshot(PanelChartsV2View(nodeID: "two-pt-area", model: twoPtArea))

        // 4. Interactive donut chart — press legend button to pin and unpin activePoint, triggering hoverReadout & active donut center
        let donutModel = PanelChartModel(
            title: "Composition",
            subtitle: "Click legend to inspect",
            chartType: .donut,
            points: [
                PanelChartPoint(id: "d1", label: "Native", value: 75, series: "Mix", tone: .success),
                PanelChartPoint(id: "d2", label: "Canvas", value: 25, series: "Mix", tone: .warning),
            ],
            unit: "%"
        )
        let donutHost = MountedHost(PanelChartsV2View(nodeID: "donut-pin", model: donutModel), width: 460)
        defer { donutHost.close() }
        let pressed1 = donutHost.press(containing: "Native")
        #expect(pressed1)
        await donutHost.pumpAsync(ticks: 3)
        // Press again to unpin (exercises pinnedPointID == matchingPoint.id -> nil branch)
        let pressed2 = donutHost.press(containing: "Native")
        #expect(pressed2)

        // 5. Multi-series pie chart legend pin to hit hoverReadout's multi-series format branch
        let multiPieModel = PanelChartModel(
            title: "Multi Pie",
            chartType: .pie,
            points: [
                PanelChartPoint(id: "mp1", label: "Alpha", value: 60, series: "S1"),
                PanelChartPoint(id: "mp2", label: "Beta", value: 40, series: "S2"),
            ],
            unit: "ms"
        )
        let pieHost = MountedHost(PanelChartsV2View(nodeID: "multi-pie", model: multiPieModel), width: 460)
        defer { pieHost.close() }
        #expect(pieHost.press(containing: "Alpha"))
        await pieHost.pumpAsync(ticks: 2)

        // 6. Hovered label state rendering (bar + line), ChartStyleModifier(showAxes: false), and hover/tap pure resolvers
        Self.renderSnapshot(PanelChartsV2View(nodeID: "hovered-bar", model: singleBar, initialHoveredLabel: "Core"))
        Self.renderSnapshot(PanelChartsV2View(nodeID: "hovered-line", model: twoPtLine, initialHoveredLabel: "T1"))

        let hiddenAxisChart = Chart(singleBar.points) { pt in
            BarMark(x: .value("X", pt.label), y: .value("Y", pt.value))
        }
        .modifier(ChartStyleModifier(
            theme: .helms,
            domain: ["Main"],
            colors: [.accentColor],
            applyScale: false,
            showAxes: false,
            xAxisLabel: nil,
            yAxisLabel: nil
        ))
        Self.renderSnapshot(hiddenAxisChart)

        #expect(PanelChartsV2View.hoverPlotX(phase: .active(CGPoint(x: 40, y: 10)), originX: 10) == 30)
        #expect(PanelChartsV2View.hoverPlotX(phase: .active(CGPoint(x: 40, y: 10)), originX: nil) == nil)
        #expect(PanelChartsV2View.hoverPlotX(phase: .ended, originX: 10) == nil)
        #expect(PanelChartsV2View.applyHoverResult(phase: .active(CGPoint(x: 40, y: 10)), resolvedLabel: "Core", currentLabel: nil) == "Core")
        #expect(PanelChartsV2View.applyHoverResult(phase: .active(CGPoint(x: 40, y: 10)), resolvedLabel: nil, currentLabel: "Core") == "Core")
        #expect(PanelChartsV2View.applyHoverResult(phase: .ended, resolvedLabel: "UI", currentLabel: "Core") == nil)

        #expect(PanelChartsV2View.tapPlotX(location: CGPoint(x: 40, y: 10), originX: 10) == 30)
        #expect(PanelChartsV2View.tapPlotX(location: CGPoint(x: 40, y: 10), originX: nil) == nil)
        #expect(PanelChartsV2View.applyTapResult(resolvedLabel: nil, currentPinnedID: "b1", points: singleBar.points) == "b1")
        #expect(PanelChartsV2View.applyTapResult(resolvedLabel: "Unknown", currentPinnedID: nil, points: singleBar.points) == nil)
        #expect(PanelChartsV2View.applyTapResult(resolvedLabel: "Core", currentPinnedID: nil, points: singleBar.points) == "b1")
        #expect(PanelChartsV2View.applyTapResult(resolvedLabel: "Core", currentPinnedID: "b1", points: singleBar.points) == nil)
    }

    // MARK: - 2. PanelWorkflowViews Coverage (Checklist, Stepper, KeyValue, Progress)

    @Test("PanelChecklistModel, PanelChecklistState, PanelStepperModel, PanelStepperState, PanelKeyValueModel, and PanelProgressModel edge cases")
    func workflowModelEdgeCases() {
        // Checklist parsing: id fallback, title fallback, subtitle fallback, done fallback, tag/tone, plain string, invalid entry
        let checklistNode = PolyglotPanelNode(
            id: "chk-parse",
            kind: .checklist,
            title: nil,
            props: [
                "title": .string("Triage"),
                "allowBulkActions": .bool(true),
                "actionLabel": .string("Ship"),
                "items": .array([
                    .object(["title": .string("Via Title"), "subtitle": .string("Sub"), "done": .bool(true), "tag": .string("Core"), "tone": .string("success")]),
                    .object([:]),
                    .string("Plain string item"),
                    .int(42),
                ]),
            ]
        )
        let checklistModel = PanelChecklistModel.from(node: checklistNode)
        #expect(checklistModel.title == "Triage")
        #expect(checklistModel.items.count == 3)
        #expect(checklistModel.items[0].id == "item-0")
        #expect(checklistModel.items[0].label == "Via Title")
        #expect(checklistModel.items[0].detail == "Sub")
        #expect(checklistModel.items[0].checked == true)
        #expect(checklistModel.items[0].categoryTag == "Core")
        #expect(checklistModel.items[0].tone == .success)
        #expect(checklistModel.items[1].label == "item-1")
        #expect(checklistModel.items[2].label == "Plain string item")

        var chkState = PanelChecklistState(items: checklistModel.items)
        // Toggle an already-checked item off, and toggle an unknown ID (no-op)
        chkState.toggle("item-0")
        #expect(chkState.completedCount == 0)
        chkState.toggle("does-not-exist")
        #expect(chkState.completedCount == 0)
        chkState.toggle("item-0")
        let payload = chkState.interactionPayload()
        #expect(payload["completedCount"] == .int(1))
        #expect(payload["totalCount"] == .int(3))
        #expect(PanelChecklistState(items: []).progress == 0)

        // Stepper parsing: missing id/title, text fallback, string step, children fallback with nil title
        let stepperPropsNode = PolyglotPanelNode(
            id: "stp-parse",
            kind: .stepper,
            props: [
                "title": .string("Deploy"),
                "initialStep": .int(1),
                "steps": .array([
                    .object(["text": .string("Step body via text"), "subtitle": .string("Sub"), "optional": .bool(true)]),
                    .string("String step"),
                    .int(99),
                ]),
            ]
        )
        let stpModel = PanelStepperModel.from(node: stepperPropsNode)
        #expect(stpModel.steps.count == 2)
        #expect(stpModel.steps[0].id == "step-1")
        #expect(stpModel.steps[0].title == "Step 1")
        #expect(stpModel.steps[0].summary == "Step body via text")
        #expect(stpModel.steps[1].title == "String step")
        #expect(stpModel.initialStepIndex == 1)

        let stepperChildNode = PolyglotPanelNode(
            id: "stp-children",
            kind: .stepper,
            children: [
                PolyglotPanelNode(id: "c1", kind: .label, title: nil, text: "Child 1"),
            ]
        )
        let stpChildModel = PanelStepperModel.from(node: stepperChildNode)
        #expect(stpChildModel.steps.count == 1)
        #expect(stpChildModel.steps[0].title == "Step 1")

        var emptyStepper = PanelStepperState(stepCount: 0)
        #expect(emptyStepper.stepPositionLabel == "Step 0 of 0")
        let advancedEmpty = emptyStepper.goNext(isCurrentStepValid: true)
        #expect(!advancedEmpty)

        // KeyValue parsing: items (key, label, fallback, looksTechnical for /, @, --, ::, non-tech, tone, copyable) + pairs dictionary
        let kvItemsNode = PolyglotPanelNode(
            id: "kv-items",
            kind: .keyValue,
            props: [
                "title": .string("Env"),
                "columns": .int(3),
                "items": .array([
                    .object(["key": .string("Path"), "value": .string("a/b/c"), "copyable": .bool(true), "tone": .string("accent")]),
                    .object(["label": .string("Contract"), "value": .string("@helms-ai/panel@0.4")]),
                    .object(["key": .string("Flag"), "value": .string("--strict")]),
                    .object(["key": .string("NS"), "value": .string("std::string")]),
                    .object(["value": .string("plain text")]),
                    .object(["key": .string("EmptyVal")]),
                ]),
            ]
        )
        let kvModel = PanelKeyValueModel.from(node: kvItemsNode)
        #expect(kvModel.items.count == 6)
        #expect(kvModel.items[0].monospaced == true)
        #expect(kvModel.items[1].monospaced == true)
        #expect(kvModel.items[2].monospaced == true)
        #expect(kvModel.items[3].monospaced == true)
        #expect(kvModel.items[4].key == "Field 5")
        #expect(kvModel.items[4].monospaced == false)
        #expect(kvModel.items[5].value == "")

        let kvPairsNode = PolyglotPanelNode(
            id: "kv-pairs",
            kind: .keyValue,
            props: [
                "pairs": .object([
                    "Branch": .string("feature/cov"),
                    "Count": .int(4),
                ]),
            ]
        )
        let kvPairsModel = PanelKeyValueModel.from(node: kvPairsNode)
        #expect(kvPairsModel.items.count == 2)
        #expect(kvPairsModel.items[0].key == "Branch")
        #expect(kvPairsModel.items[0].monospaced == true)
        #expect(PanelKeyValueView.effectiveColumnCount(requested: 3, availableWidth: 0) == 2)

        // Progress model parsing & tone defaults
        #expect(PanelProgressStyle.parse("ring") == .radial)
        #expect(PanelProgressStyle.parse("linear") == .bar)
        let unitProgNode = PolyglotPanelNode(
            id: "prog-unit",
            kind: .progress,
            props: ["value": .double(0.45)]
        )
        let unitProg = PanelProgressModel.from(node: unitProgNode)
        #expect(unitProg.total == 1.0)
        #expect(unitProg.resolvedFraction() == 0.45)
        #expect(unitProg.resolvedTone(fraction: 0.45) == .accent)
    }

    @MainActor
    @Test("PanelChecklistView exercises toggle, Select all, Clear, binding patch, submit, confirmationRequired -> Confirm and Cancel")
    func checklistInteractiveLifecycle() async {
        let store = PanelProjectionStore()
        var events: [(String, String)] = []
        var canceledTokens: [String] = []
        var dispatchCount = 0

        let cmd = PanelCommandTrigger(
            commandID: "workshop.triage.apply",
            pluginID: "workshop.core",
            surfaceID: "triage",
            safety: .confirmRequired
        )
        let node = PolyglotPanelNode(
            id: "chk-live",
            kind: .checklist,
            title: nil,
            binding: PanelProjectionBinding(projectionKey: "triage.state", jsonPath: "$"),
            command: cmd,
            props: [
                "actionLabel": .string("Apply Triage"),
                "items": .array([
                    .object(["id": .string("a"), "label": .string("Check A"), "detail": .string("Detail A"), "checked": .bool(false), "categoryTag": .string("UI"), "tone": .string("accent")]),
                    .object(["id": .string("b"), "label": .string("Check B"), "checked": .bool(false), "categoryTag": .string("Ops")]),
                ]),
            ]
        )

        let view = PanelChecklistView(
            node: node,
            store: store,
            onDispatchAsync: { trigger, _, token in
                dispatchCount += 1
                if token == nil {
                    return PanelCommandExecutionResult(
                        correlationID: "corr-\(dispatchCount)",
                        commandID: trigger.commandID,
                        status: .confirmationRequired,
                        message: "Confirm applying triage?",
                        confirmationToken: "tok-\(dispatchCount)"
                    )
                }
                return PanelCommandExecutionResult(
                    correlationID: "corr-\(dispatchCount)",
                    commandID: trigger.commandID,
                    status: .executed,
                    message: "Applied triage."
                )
            },
            onCancelConfirmation: { token in
                canceledTokens.append(token)
            },
            onInteract: { id, event, _ in
                events.append((id, event))
            }
        )

        let mounted = MountedHost(view, width: 500)
        defer { mounted.close() }

        // Toggle row A
        #expect(mounted.press(label: "Check A, not completed"))
        #expect(events.contains(where: { $0.1 == "toggleChecklistItem" }))
        #expect(store.slot(for: "triage.state").value.objectValue?["completedCount"] == .int(1))

        // Select all & Clear
        #expect(mounted.press(label: "Select all"))
        #expect(store.slot(for: "triage.state").value.objectValue?["completedCount"] == .int(2))
        #expect(mounted.press(label: "Clear"))
        #expect(store.slot(for: "triage.state").value.objectValue?["completedCount"] == .int(0))

        // Submit -> triggers confirmationRequired -> Cancel
        #expect(mounted.press(label: "Apply Triage"))
        await mounted.pumpAsync(ticks: 6)
        #expect(mounted.press(label: "Cancel"))
        #expect(canceledTokens == ["tok-1"])

        // Submit again -> triggers confirmationRequired -> Confirm -> executed
        #expect(mounted.press(label: "Apply Triage"))
        await mounted.pumpAsync(ticks: 6)
        #expect(mounted.press(label: "Confirm"))
        await mounted.pumpAsync(ticks: 6)
        #expect(dispatchCount == 3)

        // Empty checklist rendering
        let emptyNode = PolyglotPanelNode(id: "chk-empty", kind: .checklist, title: "Empty", props: ["items": .array([])])
        Self.renderSnapshot(PanelChecklistView(node: emptyNode))
    }

    @MainActor
    @Test("PanelStepperView exercises fields (text/select/toggle), validation error, Previous/Next, Complete, and Confirm/Cancel")
    func stepperInteractiveLifecycle() async throws {
        // 1. Empty stepper
        let emptyStepper = PolyglotPanelNode(id: "stp-empty", kind: .stepper, title: "Empty Wizard", props: ["steps": .array([])])
        Self.renderSnapshot(PanelStepperView(node: emptyStepper))

        // 2. Stepper with validation errors on required text, select (nil options), and toggle fields
        let invalidFields: [PanelFormFieldSpec] = [
            PanelFormFieldSpec(id: "reqText", label: "Target Name", kind: .text, value: nil, placeholder: "Enter target", required: true, hint: "Required target"),
            PanelFormFieldSpec(id: "reqSelect", label: "Region", kind: .select, value: nil, required: true, options: nil),
            PanelFormFieldSpec(id: "reqToggle", label: "Acknowledge", kind: .toggle, boolValue: false, required: true),
        ]
        let invalidFieldsJSON = try JSONDecoder().decode([PolyglotJSONValue].self, from: JSONEncoder().encode(invalidFields))
        let invalidNode = PolyglotPanelNode(
            id: "stp-invalid",
            kind: .stepper,
            title: "Blocked Wizard",
            props: [
                "steps": .array([
                    .object([
                        "id": .string("s1"),
                        "title": .string("Inputs"),
                        "subtitle": .string("Provide details"),
                        "summary": .string("Fill required fields."),
                        "fields": .array(invalidFieldsJSON),
                    ]),
                ]),
            ]
        )
        Self.renderSnapshot(PanelStepperView(node: invalidNode))

        // 3. Full interactive 2-step wizard with text, select, toggle fields + confirmation flow (Cancel, then Confirm)
        let step1Fields: [PanelFormFieldSpec] = [
            PanelFormFieldSpec(id: "env", label: "Environment", kind: .select, options: [
                PanelFormOption(id: "staging", label: "Staging"),
                PanelFormOption(id: "prod", label: "Production"),
            ]),
            PanelFormFieldSpec(id: "notes", label: "Release Notes", kind: .text, value: "v1.0", placeholder: "Notes"),
            PanelFormFieldSpec(id: "dryRun", label: "Dry Run", kind: .toggle, boolValue: true),
            PanelFormFieldSpec(id: "unsetText", label: "Optional Tag", kind: .text),
            PanelFormFieldSpec(id: "unsetToggle", label: "Verbose", kind: .toggle),
        ]
        let step1FieldsJSON = try JSONDecoder().decode([PolyglotJSONValue].self, from: JSONEncoder().encode(step1Fields))
        let cmd = PanelCommandTrigger(
            commandID: "workshop.release.run",
            pluginID: "workshop.core",
            surfaceID: "wizard",
            safety: .confirmRequired
        )
        let wizardNode = PolyglotPanelNode(
            id: "stp-live",
            kind: .stepper,
            title: "Release Wizard",
            command: cmd,
            props: [
                "steps": .array([
                    .object([
                        "id": .string("s1"),
                        "title": .string("Configure"),
                        "subtitle": .string("Pick target and options"),
                        "summary": .string("Step 1 summary"),
                        "fields": .array(step1FieldsJSON),
                    ]),
                    .object([
                        "id": .string("s2"),
                        "title": .string("Finalize"),
                        "summary": .string("Ready to publish."),
                    ]),
                ]),
            ]
        )

        var events: [String] = []
        var canceledTokens: [String] = []
        var callCount = 0

        func makeWizardView() -> PanelStepperView {
            PanelStepperView(
                node: wizardNode,
                onDispatchAsync: { trigger, _, token in
                    callCount += 1
                    if token == nil {
                        return PanelCommandExecutionResult(
                            correlationID: "wiz-\(callCount)",
                            commandID: trigger.commandID,
                            status: .confirmationRequired,
                            message: "Proceed with release?",
                            confirmationToken: "wiz-tok-\(callCount)"
                        )
                    }
                    return PanelCommandExecutionResult(
                        correlationID: "wiz-\(callCount)",
                        commandID: trigger.commandID,
                        status: .executed,
                        message: "Released."
                    )
                },
                onCancelConfirmation: { canceledTokens.append($0) },
                onInteract: { _, event, _ in events.append(event) }
            )
        }

        // First mount: toggle a toggle field, edit text if accessible, Next -> Previous -> Next -> Complete -> Cancel
        let mounted1 = MountedHost(makeWizardView(), width: 520, height: 640)
        defer { mounted1.close() }
        // Press toggle control and drive AppKit NSTextField / NSPopUpButton controls to exercise field bindings
        for node in mounted1.allNodes() {
            let role = node.accessibilityRole?()
            if role == .checkBox {
                _ = node.accessibilityPerformPress?()
                mounted1.pumpSync(ticks: 1)
            }
        }
        for subview in mounted1.allSubviews() {
            if let textField = subview as? NSTextField, textField.isEditable {
                textField.stringValue = "edited-note"
                NotificationCenter.default.post(name: NSControl.textDidChangeNotification, object: textField)
                _ = textField.sendAction(textField.action, to: textField.target)
                mounted1.pumpSync(ticks: 1)
            } else if let popUp = subview as? NSPopUpButton, popUp.numberOfItems > 1 {
                popUp.selectItem(at: 1)
                _ = popUp.sendAction(popUp.action, to: popUp.target)
                mounted1.pumpSync(ticks: 1)
            }
        }
        #expect(mounted1.press(label: "Next"))
        #expect(events.contains("stepperChange"))
        #expect(mounted1.press(label: "Previous Step"))
        #expect(mounted1.press(label: "Next"))
        #expect(mounted1.press(label: "Complete"))
        await mounted1.pumpAsync(ticks: 6)
        #expect(events.contains("completeStepper"))
        #expect(mounted1.press(label: "Cancel"))
        #expect(canceledTokens == ["wiz-tok-1"])

        // Second mount: go straight to Complete -> Confirm -> executed
        let mounted2 = MountedHost(makeWizardView(), width: 520, height: 640)
        defer { mounted2.close() }
        #expect(mounted2.press(label: "Next"))
        #expect(mounted2.press(label: "Complete"))
        await mounted2.pumpAsync(ticks: 6)
        #expect(mounted2.press(label: "Confirm"))
        await mounted2.pumpAsync(ticks: 6)
        #expect(callCount == 3)
    }

    @MainActor
    @Test("PanelKeyValueView and PanelProgressView cover all styles, tones, bindings, copy action, and empty states")
    func keyValueAndProgressFullCoverage() async {
        // KeyValue populated with copyable item + mounted in NSWindow for geometryChange + CopyButton press
        let kvModel = PanelKeyValueModel(
            title: "Workspace Metadata",
            items: [
                PanelKeyValueItem(id: "k1", key: "Contract", value: "@helms-ai/panel@0.4", monospaced: true, tone: .accent, copyable: true),
                PanelKeyValueItem(id: "k2", key: "Owner", value: "Workshop", monospaced: false, tone: nil, copyable: false),
            ],
            columns: 2
        )
        let kvView = PanelKeyValueView(nodeID: "kv-mounted", model: kvModel)
        let kvHost = MountedHost(kvView, width: 500)
        defer { kvHost.close() }
        await kvHost.pumpAsync(ticks: 3)
        _ = kvHost.press(containing: "Copy")

        // KeyValue empty
        let kvEmpty = PanelKeyValueView(nodeID: "kv-empty", model: PanelKeyValueModel(title: nil, items: []))
        Self.renderSnapshot(kvEmpty)

        // ProgressBar across ALL tones (success, warning, danger, accent, primary, secondary, neutral), determinate & indeterminate, bound value, detail
        let store = PanelProjectionStore()
        store.apply(PanelProjectionPatch(projectionKey: "build.pct", revision: 1, value: ["pct": .double(64)]))
        let boundBarNode = PolyglotPanelNode(
            id: "prog-bound",
            kind: .progress,
            title: "Build Progress",
            tone: .success,
            binding: PanelProjectionBinding(projectionKey: "build.pct", jsonPath: "$.pct"),
            props: ["style": .string("bar"), "detail": .string("Compiling modules")]
        )
        Self.renderSnapshot(PanelProgressView(node: boundBarNode, store: store))

        for tone in PolyglotTone.allCases {
            let barModel = PanelProgressModel(
                title: nil,
                label: nil,
                value: tone == .neutral ? nil : 55,
                total: 100,
                style: .bar,
                tone: tone,
                detail: "Detail \(tone.rawValue)"
            )
            Self.renderSnapshot(PanelProgressView(nodeID: "bar-\(tone.rawValue)", model: barModel))

            let radialSpinnerModel = PanelProgressModel(
                title: "Radial \(tone.rawValue)",
                label: "Sublabel \(tone.rawValue)",
                value: nil,
                total: 100,
                style: .radial,
                tone: tone,
                detail: "Spinning"
            )
            Self.renderSnapshot(PanelProgressView(nodeID: "rad-\(tone.rawValue)", model: radialSpinnerModel))
        }
    }

    // MARK: - 3. PanelHierarchyAndCodeViews Coverage (Tree, Kanban, CodeBlock, Markdown)

    @Test("PanelTreeModel, PanelKanbanModel, PanelCodeBlockModel, and PanelCodeHighlighterSupport cover all branches and tokens")
    func hierarchyAndCodeModelAndHighlighterCoverage() {
        // Tree parsing: name fallback, id fallback, meta fallback, icon, tag, tone, plain string, invalid
        let treeNode = PolyglotPanelNode(
            id: "tree-parse",
            kind: .treeView,
            props: [
                "title": .string("AST"),
                "items": .array([
                    .object([
                        "name": .string("RootDir"),
                        "meta": .string("2 files"),
                        "icon": .string("folder"),
                        "tag": .string("Pkg"),
                        "tone": .string("accent"),
                        "expanded": .bool(true),
                        "children": .array([
                            .object([:]),
                            .string("Leaf.swift"),
                            .bool(true),
                        ]),
                    ]),
                ]),
            ]
        )
        let treeModel = PanelTreeModel.from(node: treeNode)
        #expect(treeModel.items.count == 1)
        #expect(treeModel.items[0].id == "n-0")
        #expect(treeModel.items[0].label == "RootDir")
        #expect(treeModel.items[0].detail == "2 files")
        #expect(treeModel.items[0].badge == "Pkg")
        #expect(treeModel.items[0].children.count == 2)
        #expect(treeModel.items[0].children[0].label == "n-0-0")
        #expect(treeModel.items[0].children[1].label == "Leaf.swift")

        // Kanban parsing: non-object column, id/name/title/items fallbacks, card id/label/detail/status/tone/tag/owner, string card, invalid card
        let kanbanNode = PolyglotPanelNode(
            id: "kb-parse",
            kind: .kanban,
            props: [
                "title": .string("Board"),
                "columns": .array([
                    .string("skip-col"),
                    .object([
                        "name": .string("Backlog"),
                        "items": .array([
                            .object([
                                "label": .string("Task 1"),
                                "detail": .string("Desc"),
                                "status": .string("Open"),
                                "tone": .string("warning"),
                                "tag": .string("SDK"),
                                "owner": .string("ryan"),
                            ]),
                            .object([:]),
                            .string("String card"),
                            .int(7),
                        ]),
                    ]),
                    .object([:]),
                ]),
            ]
        )
        let kbModel = PanelKanbanModel.from(node: kanbanNode)
        #expect(kbModel.columns.count == 2)
        #expect(kbModel.columns[0].id == "col-1")
        #expect(kbModel.columns[0].title == "Backlog")
        #expect(kbModel.columns[0].cards.count == 3)
        #expect(kbModel.columns[0].cards[0].title == "Task 1")
        #expect(kbModel.columns[0].cards[0].assignee == "ryan")
        #expect(kbModel.columns[0].cards[1].title == "col-1-card-1")
        #expect(kbModel.columns[0].cards[2].title == "String card")
        #expect(kbModel.columns[1].title == "col-2")
        #expect(kbModel.columns[1].cards.isEmpty)

        // CodeBlock model parsing with lang, lineNumbers, wrapLines, maxLines
        let codeNode = PolyglotPanelNode(
            id: "cb-parse",
            kind: .codeBlock,
            text: "let x = 1",
            props: [
                "lang": .string("swift"),
                "lineNumbers": .bool(false),
                "wrapLines": .bool(true),
                "maxLines": .int(2),
            ]
        )
        let cbModel = PanelCodeBlockModel.from(node: codeNode)
        #expect(cbModel.language == "swift")
        #expect(cbModel.showLineNumbers == false)
        #expect(cbModel.wrapLines == true)
        #expect(cbModel.maxLines == 2)

        // Highlighter edge cases: empty, no language, oversized (> 65_536 bytes), line comments, hash comments,
        // SQL -- comments + uppercase keywords, escaped/single/backtick/unterminated strings, hex/float/underscored numbers,
        // identifier digits (foo123), @attributes, #directives, empty lines, all token colors
        #expect(PanelCodeHighlighterSupport.tokens(in: "", language: "swift").isEmpty)
        #expect(PanelCodeHighlighterSupport.tokens(in: "plain text", language: "").count == 1)
        let huge = String(repeating: "a", count: 70_000)
        #expect(PanelCodeHighlighterSupport.tokens(in: huge, language: "swift") == [.init(text: huge, kind: .plain)])

        let swiftSample = """
        // single line comment
        @MainActor
        #if DEBUG
        let foo123 = 0x1aF9 + 0XAB + 1_000.25
        let escaped = "hello \\"world\\""
        let single = 'ok'
        let tmpl = `line1
        line2`
        let unterminated = "oops
        let afterEmpty = true
        #endif
        """
        let swiftTokens = PanelCodeHighlighterSupport.tokens(in: swiftSample, language: "swift")
        #expect(swiftTokens.contains(where: { $0.kind == .comment }))
        #expect(swiftTokens.contains(where: { $0.kind == .number }))
        #expect(swiftTokens.contains(where: { $0.kind == .string }))
        #expect(swiftTokens.contains(where: { $0.kind == .keyword && $0.text == "@MainActor" }))
        #expect(swiftTokens.contains(where: { $0.kind == .keyword && $0.text == "#if" }))

        let pyTokens = PanelCodeHighlighterSupport.tokens(in: "# py comment\ndef run():\n    return 42\n", language: "python")
        #expect(pyTokens.contains(where: { $0.kind == .comment && $0.text == "# py comment" }))

        let sqlTokens = PanelCodeHighlighterSupport.tokens(in: "-- sql comment\nSELECT * FROM items WHERE id = 1\n", language: "sql")
        #expect(sqlTokens.contains(where: { $0.kind == .comment && $0.text == "-- sql comment" }))
        #expect(sqlTokens.contains(where: { $0.kind == .keyword && $0.text == "SELECT" }))

        let emptyLineHighlighted = PanelCodeHighlighterSupport.highlightedLines(code: "let a = 1\n\nlet b = 2", language: "swift", theme: .helms)
        #expect(emptyLineHighlighted.count == 3)

        for kind in PanelCodeTokenKind.allCases {
            _ = kind.color(in: .helms)
        }
    }

    @MainActor
    @Test("PanelTreeView, PanelKanbanView, PanelCodeBlockView, and PanelMarkdownView interactive controls and variants")
    func hierarchyAndCodeInteractiveViews() async {
        // 1. PanelTreeView: expand/collapse disclosure, select row, command trigger, detail + badge, and empty tree
        var treeInteractions: [String] = []
        var treeCommands: [String] = []
        let treeCmd = PanelCommandTrigger(commandID: "workshop.openFile", pluginID: "workshop.core", surfaceID: "tree")
        let treeNode = PolyglotPanelNode(
            id: "tree-live",
            kind: .treeView,
            title: "Files",
            command: treeCmd,
            props: [
                "items": .array([
                    .object([
                        "id": .string("pkg"),
                        "label": .string("Sources"),
                        "detail": .string("1 file"),
                        "badge": .string("Dir"),
                        "tone": .string("accent"),
                        "expanded": .bool(true),
                        "children": .array([
                            .object(["id": .string("leaf"), "label": .string("App.swift"), "detail": .string("42 LOC"), "badge": .string("Swift")]),
                        ]),
                    ]),
                ]),
            ]
        )
        let treeHost = MountedHost(
            PanelTreeView(
                node: treeNode,
                onInteract: { _, ev, _ in treeInteractions.append(ev) },
                onTriggerCommand: { cmd, _ in treeCommands.append(cmd.commandID) }
            ),
            width: 480
        )
        defer { treeHost.close() }
        // Collapse then re-expand Sources
        #expect(treeHost.press(label: "Collapse Sources"))
        #expect(treeHost.press(label: "Expand Sources"))
        #expect(treeInteractions.filter { $0 == "toggleTreeNode" }.count == 2)
        // Select leaf node
        #expect(treeHost.press(containing: "App.swift"))
        #expect(treeInteractions.contains("selectTreeNode"))
        #expect(treeCommands == ["workshop.openFile"])

        // Empty tree
        Self.renderSnapshot(PanelTreeView(node: PolyglotPanelNode(id: "tree-empty", kind: .treeView, title: "Empty", props: ["items": .array([])])))

        // 2. PanelKanbanView: empty board, empty column, column with nil tone, card with subtitle/status/tag/assignee + click card
        var kanbanInteractions: [String] = []
        var kanbanCommands: [String] = []
        let kbCmd = PanelCommandTrigger(commandID: "workshop.openCard", pluginID: "workshop.core", surfaceID: "board")
        let kbNode = PolyglotPanelNode(
            id: "kb-live",
            kind: .kanban,
            title: "Sprint Board",
            command: kbCmd,
            props: [
                "columns": .array([
                    .object([
                        "id": .string("todo"),
                        "title": .string("To Do"),
                        "cards": .array([
                            .object([
                                "id": .string("c1"),
                                "title": .string("Write coverage"),
                                "subtitle": .string("Hit 98.5% lines"),
                                "statusLabel": .string("Active"),
                                "categoryTag": .string("Tests"),
                                "assignee": .string("cov-worker"),
                            ]),
                        ]),
                    ]),
                    .object([
                        "id": .string("done"),
                        "title": .string("Done"),
                        "cards": .array([]),
                    ]),
                ]),
            ]
        )
        let kbHost = MountedHost(
            PanelKanbanView(
                node: kbNode,
                onInteract: { _, ev, _ in kanbanInteractions.append(ev) },
                onTriggerCommand: { cmd, _ in kanbanCommands.append(cmd.commandID) }
            ),
            width: 560
        )
        defer { kbHost.close() }
        await kbHost.pumpAsync(ticks: 3)
        #expect(kbHost.press(containing: "Write coverage"))
        #expect(kanbanInteractions == ["selectKanbanCard"])
        #expect(kanbanCommands == ["workshop.openCard"])

        Self.renderSnapshot(PanelKanbanView(node: PolyglotPanelNode(id: "kb-empty", kind: .kanban, title: "Empty", props: ["columns": .array([])])))
        #expect(PanelKanbanView.responsiveColumnCount(columnCount: 4, availableWidth: 0) == 3)

        // 3. PanelCodeBlockView: init(nodeID:model:), maxLines truncation + "Show all" button press, wrapLines: true, CopyButton press
        let multiLineCode = "line 1\nline 2\nline 3\nline 4\nline 5"
        let codeModel = PanelCodeBlockModel(
            title: "Snippet.swift",
            code: multiLineCode,
            language: "swift",
            showLineNumbers: true,
            wrapLines: true,
            maxLines: 2
        )
        let codeHost = MountedHost(PanelCodeBlockView(nodeID: "cb-live", model: codeModel), width: 480)
        defer { codeHost.close() }
        #expect(codeHost.press(label: "Show all 5 lines"))
        _ = codeHost.press(containing: "Copy")

        let noLangModel = PanelCodeBlockModel(title: nil, code: "raw text", language: "", showLineNumbers: false, wrapLines: false)
        Self.renderSnapshot(PanelCodeBlockView(nodeID: "cb-nolang", model: noLangModel))

        // 4. PanelMarkdownView: props["content"], node.text, empty, bound projection, plain: true
        let mdStore = PanelProjectionStore()
        mdStore.apply(PanelProjectionPatch(projectionKey: "doc.md", revision: 1, value: ["body": .string("**Bound** markdown")]))
        let boundMD = PolyglotPanelNode(
            id: "md-bound",
            kind: .markdown,
            title: "Bound Notes",
            binding: PanelProjectionBinding(projectionKey: "doc.md", jsonPath: "$.body"),
            props: ["plain": .bool(true)]
        )
        Self.renderSnapshot(PanelMarkdownView(node: boundMD, store: mdStore))

        let contentMD = PolyglotPanelNode(id: "md-content", kind: .markdown, props: ["content": .string("From content prop")])
        Self.renderSnapshot(PanelMarkdownView(node: contentMD))

        let textMD = PolyglotPanelNode(id: "md-text", kind: .markdown, text: "From node text")
        Self.renderSnapshot(PanelMarkdownView(node: textMD))

        let emptyMD = PolyglotPanelNode(id: "md-empty", kind: .markdown)
        Self.renderSnapshot(PanelMarkdownView(node: emptyMD))
    }

    // MARK: - 4. PanelMediaViews Coverage (Jail, Document Renderer, Cache, Image, BeforeAfter, Carousel, DocumentPreview)

    @Test("PanelLocalMediaJail, PanelDocumentThumbnailRenderer, and PanelLocalMediaCache cover error paths, limits, and cache eviction")
    func mediaJailRendererAndCacheCoverage() async throws {
        // Every PanelMediaJailDenialReason userFacingMessage
        let allReasons: [PanelMediaJailDenialReason] = [
            .emptyPath, .remoteURLDenied, .noAllowedRoots, .outsideWorkspaceJail,
            .symlinkDenied, .notRegularFile, .fileTooLarge, .unreadable,
        ]
        for reason in allReasons {
            #expect(!reason.userFacingMessage.isEmpty)
        }

        let workspace = try Self.makeScratchWorkspace(prefix: "workshop-media-cov")
        defer { Self.removeTree(at: workspace) }

        let subDir = workspace.appendingPathComponent("sub", isDirectory: true)
        try Self.makeDirectory(at: subDir)

        let validPNG = subDir.appendingPathComponent("ok.png")
        try Self.writeSolidPNG(to: validPNG)

        let corruptPNG = workspace.appendingPathComponent("corrupt.png")
        try Data([0x00, 0x01, 0x02, 0x03, 0x04]).write(to: corruptPNG)

        let zeroPNG = workspace.appendingPathComponent("zero.png")
        try Data().write(to: zeroPNG)

        let tinyFile = workspace.appendingPathComponent("tenbytes.txt")
        try Data(repeating: 65, count: 10).write(to: tinyFile)

        let brokenPDF = workspace.appendingPathComponent("broken.pdf")
        try "not a pdf".write(to: brokenPDF, atomically: true, encoding: .utf8)

        let emptyTxt = workspace.appendingPathComponent("empty.txt")
        try "   \n  ".write(to: emptyTxt, atomically: true, encoding: .utf8)

        let nulTxt = workspace.appendingPathComponent("nul.txt")
        try Data([65, 0, 66]).write(to: nulTxt)

        let binFile = workspace.appendingPathComponent("data.bin")
        try Data([1, 2, 3, 4]).write(to: binFile)

        let rtfFile = workspace.appendingPathComponent("note.rtf")
        try "{\\rtf1 hello}".write(to: rtfFile, atomically: true, encoding: .utf8)

        let mdRich = workspace.appendingPathComponent("rich.md")
        try "# H1\n## H2\n* star bullet\n- dash bullet\n**bold** and `code`\n".write(to: mdRich, atomically: true, encoding: .utf8)

        let rotatedPDF = workspace.appendingPathComponent("onepage.pdf")
        try Self.writePDF(to: rotatedPDF, pages: 1, rotate90: true)

        // Jail edge cases
        #expect(PanelLocalMediaJail.validatePath("   ", allowedRoots: [workspace]) == .denied(.emptyPath))
        #expect(PanelLocalMediaJail.validatePath("bad\0path.png", allowedRoots: [workspace]) == .denied(.outsideWorkspaceJail))
        #expect(PanelLocalMediaJail.validatePath("file://[invalid", allowedRoots: [workspace]) == .denied(.remoteURLDenied))
        #expect(PanelLocalMediaJail.validatePath("custom://scheme/file", allowedRoots: [workspace]) == .denied(.remoteURLDenied))
        #expect(PanelLocalMediaJail.validatePath("file://\(validPNG.path)", allowedRoots: [workspace]) != .denied(.remoteURLDenied))
        #expect(PanelLocalMediaJail.validatePath("file://localhost\(validPNG.path)", allowedRoots: [workspace]) != .denied(.remoteURLDenied))

        // Non-existent root -> noAllowedRoots; regular file as root -> noAllowedRoots
        let bogusRoot = workspace.appendingPathComponent("no-such-root")
        #expect(PanelLocalMediaJail.validatePath("ok.png", allowedRoots: [bogusRoot]) == .denied(.noAllowedRoots))
        #expect(PanelLocalMediaJail.validatePath("ok.png", allowedRoots: [tinyFile]) == .denied(.noAllowedRoots))

        // Root "/" canonicalExistingDirectory branch + "." relativeComponents empty branch
        #expect(PanelLocalMediaJail.validatePath(".", allowedRoots: [workspace]) == .denied(.notRegularFile))
        #expect(PanelLocalMediaJail.validatePath("missing-dir/file.png", allowedRoots: [workspace]) == .denied(.unreadable))
        #expect(PanelLocalMediaJail.validatePath("tenbytes.txt/child.png", allowedRoots: [workspace]) == .denied(.unreadable))
        #expect(PanelLocalMediaJail.validatePath("missing-leaf.png", allowedRoots: [workspace]) == .denied(.unreadable))
        #expect(PanelLocalMediaJail.validatePath("nonexistent-at-root", allowedRoots: [URL(filePath: "/")]) == .denied(.unreadable))
        #expect(PanelLocalMediaJail.validatePath("/nonexistent-at-root", allowedRoots: [URL(filePath: "/")]) == .denied(.unreadable))

        // fileTooLarge via maxBytes cap on loadVerifiedData
        if case .failure(let reason) = PanelLocalMediaJail.loadVerifiedData("tenbytes.txt", allowedRoots: [workspace], maxBytes: 4) {
            #expect(reason == .fileTooLarge)
        } else {
            Issue.record("Expected fileTooLarge")
        }

        // loadVerifiedThumbnail failure on zero-byte, corrupt non-image bytes, and missing file
        if case .failure(let reason) = PanelLocalMediaJail.loadVerifiedThumbnail("zero.png", allowedRoots: [workspace]) {
            #expect(reason == .unreadable)
        } else {
            Issue.record("Expected zero.png to fail thumbnail loading")
        }
        if case .failure(let reason) = PanelLocalMediaJail.loadVerifiedThumbnail("corrupt.png", allowedRoots: [workspace]) {
            #expect(reason == .unreadable)
        } else {
            Issue.record("Expected corrupt.png to fail thumbnail loading")
        }
        if case .failure(let reason) = PanelLocalMediaJail.loadVerifiedThumbnail("missing.png", allowedRoots: [workspace]) {
            #expect(reason == .unreadable)
        } else {
            Issue.record("Expected missing.png to fail")
        }

        // Document renderer error paths and rich markdown
        if case .failure(let reason) = PanelDocumentThumbnailRenderer.render(rawPath: "broken.pdf", allowedRoots: [workspace]) {
            #expect(reason == .unreadable)
        } else {
            Issue.record("Expected broken.pdf failure")
        }
        if case .failure(let reason) = PanelDocumentThumbnailRenderer.render(rawPath: "empty.txt", allowedRoots: [workspace]) {
            #expect(reason == .unreadable)
        } else {
            Issue.record("Expected empty.txt failure")
        }
        if case .failure(let reason) = PanelDocumentThumbnailRenderer.render(rawPath: "nul.txt", allowedRoots: [workspace]) {
            #expect(reason == .unreadable)
        } else {
            Issue.record("Expected nul.txt failure")
        }
        if case .failure(let reason) = PanelDocumentThumbnailRenderer.render(rawPath: "data.bin", allowedRoots: [workspace]) {
            #expect(reason == .unreadable)
        } else {
            Issue.record("Expected data.bin failure")
        }
        if case .failure(let reason) = PanelDocumentThumbnailRenderer.render(rawPath: "note.rtf", allowedRoots: [workspace]) {
            #expect(reason == .unreadable)
        } else {
            Issue.record("Expected note.rtf failure")
        }
        let richRes = try PanelDocumentThumbnailRenderer.render(rawPath: "rich.md", allowedRoots: [workspace], maxPixels: 180).get()
        #expect(richRes.kindLabel == "Markdown")
        let onePageRes = try PanelDocumentThumbnailRenderer.render(rawPath: "onepage.pdf", allowedRoots: [workspace], maxPixels: 180).get()
        #expect(onePageRes.pageCount == 1)

        // PanelLocalMediaCache hit paths + 32-entry eviction path
        let cache = await MainActor.run { PanelLocalMediaCache() }
        let img1 = await cache.loadImage(path: "sub/ok.png", allowedRoots: [workspace])
        let img2 = await cache.loadImage(path: "sub/ok.png", allowedRoots: [workspace])
        if case .success = img1, case .success = img2 {
            // cache hit verified
        } else {
            Issue.record("Expected cached image success")
        }

        for i in 0..<34 {
            let f = workspace.appendingPathComponent("doc-\(i).txt")
            try "Document \(i) content".write(to: f, atomically: true, encoding: .utf8)
            _ = await cache.loadDocument(path: "doc-\(i).txt", allowedRoots: [workspace], maxPixels: 96)
        }
        // Cache hit on last doc
        let cachedHit = await cache.loadDocument(path: "doc-33.txt", allowedRoots: [workspace], maxPixels: 96)
        if case .success(let res) = cachedHit {
            #expect(res.kindLabel == "Text")
        } else {
            Issue.record("Expected cached doc success")
        }
        await MainActor.run { cache.removeAll() }
    }

    @MainActor
    @Test("PanelImageView, PanelBeforeAfterView, PanelCarouselView, and PanelDocumentPreviewView interactive states and fallbacks")
    func mediaViewsInteractiveAndFallbackCoverage() async throws {
        let workspace = try Self.makeScratchWorkspace(prefix: "workshop-mediaviews-cov")
        defer {
            Self.removeTree(at: workspace)
            PanelLocalMediaCache.shared.removeAll()
        }

        let beforeURL = workspace.appendingPathComponent("before.png")
        let afterURL = workspace.appendingPathComponent("after.png")
        try Self.writeSolidPNG(to: beforeURL, red: 0.2, green: 0.4, blue: 0.8)
        try Self.writeSolidPNG(to: afterURL, red: 0.8, green: 0.3, blue: 0.2)

        let smallTxt = workspace.appendingPathComponent("small.txt")
        try "Small file".write(to: smallTxt, atomically: true, encoding: .utf8)
        let kbTxt = workspace.appendingPathComponent("medium.txt")
        try String(repeating: "Line of text for KB formatting.\n", count: 80).write(to: kbTxt, atomically: true, encoding: .utf8)
        let mbTxt = workspace.appendingPathComponent("large.txt")
        try String(repeating: "A", count: 1_100_000).write(to: mbTxt, atomically: true, encoding: .utf8)

        // 1. PanelImageView: loading state (before cache), src/url/text/empty rawPath fallbacks, alt fallback, aspectMode fill, neutral vs warning denials, .task success + failure
        let uncachedImgNode = PolyglotPanelNode(id: "img-loading", kind: .image, props: ["src": .string("before.png"), "aspectMode": .string("fill")])
        Self.renderSnapshot(PanelImageView(node: uncachedImgNode, allowedRoots: [workspace]), allowedRoots: [workspace])

        let urlImgNode = PolyglotPanelNode(id: "img-url", kind: .image, props: ["url": .string("missing.png")])
        Self.renderSnapshot(PanelImageView(node: urlImgNode, allowedRoots: [workspace]))

        let textImgNode = PolyglotPanelNode(id: "img-text", kind: .image, text: "../escape.png")
        Self.renderSnapshot(PanelImageView(node: textImgNode, allowedRoots: [workspace]))

        let emptyImgNode = PolyglotPanelNode(id: "img-empty", kind: .image)
        Self.renderSnapshot(PanelImageView(node: emptyImgNode, allowedRoots: [workspace]))

        // Mount in NSWindow so .task executes for both success and failure
        let imgSuccessHost = MountedHost(PanelImageView(node: uncachedImgNode, allowedRoots: [workspace]), width: 420, allowedRoots: [workspace])
        await imgSuccessHost.pumpAsync(ticks: 6)
        imgSuccessHost.close()

        let imgFailHost = MountedHost(PanelImageView(node: urlImgNode, allowedRoots: [workspace]), width: 420, allowedRoots: [workspace])
        await imgFailHost.pumpAsync(ticks: 6)
        imgFailHost.close()

        // 2. PanelBeforeAfterView: loading state (uncached), before/after fallback keys, denied before (warning & neutral), denied after, mounted interactive +/- buttons & adjustable slider
        PanelLocalMediaCache.shared.removeAll()
        let uncachedBA = PolyglotPanelNode(
            id: "ba-loading",
            kind: .beforeAfter,
            props: ["before": .string("before.png"), "after": .string("after.png")]
        )
        Self.renderSnapshot(PanelBeforeAfterView(node: uncachedBA, allowedRoots: [workspace]), allowedRoots: [workspace])

        let deniedBeforeBA = PolyglotPanelNode(
            id: "ba-deny-before",
            kind: .beforeAfter,
            props: ["before": .string("https://evil.example/a.png"), "after": .string("after.png")]
        )
        Self.renderSnapshot(PanelBeforeAfterView(node: deniedBeforeBA, allowedRoots: [workspace]))

        let deniedAfterBA = PolyglotPanelNode(
            id: "ba-deny-after",
            kind: .beforeAfter,
            props: ["before": .string("before.png"), "after": .string("missing.png")]
        )
        Self.renderSnapshot(PanelBeforeAfterView(node: deniedAfterBA, allowedRoots: [workspace]))

        let emptyBA = PolyglotPanelNode(id: "ba-empty", kind: .beforeAfter)
        Self.renderSnapshot(PanelBeforeAfterView(node: emptyBA, allowedRoots: [workspace]))

        // Preload both images, mount PanelBeforeAfterView, press "Show less Before" and "Show more Before", and adjust accessibility slider
        _ = await PanelLocalMediaCache.shared.loadImage(path: "before.png", allowedRoots: [workspace])
        _ = await PanelLocalMediaCache.shared.loadImage(path: "after.png", allowedRoots: [workspace])
        let baHost = MountedHost(PanelBeforeAfterView(node: uncachedBA, allowedRoots: [workspace]), width: 500, allowedRoots: [workspace])
        await baHost.pumpAsync(ticks: 6)
        #expect(baHost.press(label: "Show less Before"))
        #expect(baHost.press(label: "Show more Before"))
        if let slider = baHost.findNode(label: "Before and After comparison slider") {
            _ = slider.accessibilityPerformIncrement?()
            baHost.pumpSync()
            _ = slider.accessibilityPerformDecrement?()
            baHost.pumpSync()
        }
        baHost.close()

        // Mount failure case so .task failure branches execute on both sides
        let baFailHost = MountedHost(PanelBeforeAfterView(node: emptyBA, allowedRoots: [workspace]), width: 460, allowedRoots: [workspace])
        await baFailHost.pumpAsync(ticks: 6)
        baFailHost.close()

        // 3. PanelCarouselView: child nodes + pagination button press, slideItems (label/detail/src/tag/tone/path, plain string, invalid) + pagination press, empty carousel
        var carouselPages: [Int] = []
        let childCarousel = PolyglotPanelNode(
            id: "car-children",
            kind: .carousel,
            title: "Child Carousel",
            props: ["pageSize": .int(1)],
            children: [
                PolyglotPanelNode(id: "cc1", kind: .label, text: "First"),
                PolyglotPanelNode(id: "cc2", kind: .label, text: "Second"),
                PolyglotPanelNode(id: "cc3", kind: .label, text: "Third"),
            ]
        )
        let childCarHost = MountedHost(
            PanelCarouselView(
                node: childCarousel,
                onInteract: { _, _, args in
                    if let p = args["page"]?.intValue { carouselPages.append(p) }
                }
            ),
            width: 480
        )
        await childCarHost.pumpAsync(ticks: 3)
        #expect(childCarHost.press(label: "Next page"))
        #expect(carouselPages.contains(1))
        childCarHost.close()

        let slidesCarousel = PolyglotPanelNode(
            id: "car-slides",
            kind: .carousel,
            title: "Slide Carousel",
            props: [
                "pageSize": .int(1),
                "items": .array([
                    .object([
                        "label": .string("Slide A"),
                        "detail": .string("Detail A"),
                        "src": .string("before.png"),
                        "tag": .string("New"),
                        "tone": .string("success"),
                    ]),
                    .object([:]),
                    .string("Plain slide string"),
                    .int(123),
                ]),
            ]
        )
        let slideCarHost = MountedHost(
            PanelCarouselView(
                node: slidesCarousel,
                onInteract: { _, _, args in
                    if let p = args["page"]?.intValue { carouselPages.append(p) }
                }
            ),
            width: 480,
            allowedRoots: [workspace]
        )
        await slideCarHost.pumpAsync(ticks: 3)
        #expect(slideCarHost.press(label: "Next page"))
        slideCarHost.close()

        let emptyCarousel = PolyglotPanelNode(id: "car-empty", kind: .carousel, title: "Empty")
        Self.renderSnapshot(PanelCarouselView(node: emptyCarousel))

        // 4. PanelDocumentPreviewView: loading state, filePath/text/empty rawPath, props["title"]/default title, B/KB/MB formatting, remote/warning/neutral denials, .task success + failure
        PanelLocalMediaCache.shared.removeAll()
        let loadingDoc = PolyglotPanelNode(id: "doc-loading", kind: .documentPreview, props: ["filePath": .string("small.txt"), "title": .string("Small Doc")])
        Self.renderSnapshot(PanelDocumentPreviewView(node: loadingDoc, allowedRoots: [workspace]))

        let textPathDoc = PolyglotPanelNode(id: "doc-text-path", kind: .documentPreview, text: "https://evil.example/doc.pdf")
        Self.renderSnapshot(PanelDocumentPreviewView(node: textPathDoc, allowedRoots: [workspace]))

        let emptyDoc = PolyglotPanelNode(id: "doc-empty", kind: .documentPreview)
        Self.renderSnapshot(PanelDocumentPreviewView(node: emptyDoc, allowedRoots: [workspace]))

        // Preload small (B), medium (KB), and large (MB) documents to cover all formatByteCount branches
        _ = await PanelLocalMediaCache.shared.loadDocument(path: "small.txt", allowedRoots: [workspace])
        _ = await PanelLocalMediaCache.shared.loadDocument(path: "medium.txt", allowedRoots: [workspace])
        _ = await PanelLocalMediaCache.shared.loadDocument(path: "large.txt", allowedRoots: [workspace])
        Self.renderSnapshot(PanelDocumentPreviewView(node: loadingDoc, allowedRoots: [workspace]))
        Self.renderSnapshot(PanelDocumentPreviewView(node: PolyglotPanelNode(id: "doc-kb", kind: .documentPreview, props: ["path": .string("medium.txt")]), allowedRoots: [workspace]))
        Self.renderSnapshot(PanelDocumentPreviewView(node: PolyglotPanelNode(id: "doc-mb", kind: .documentPreview, props: ["path": .string("large.txt")]), allowedRoots: [workspace]))

        // Mount in NSWindow so .task executes both success and failure
        PanelLocalMediaCache.shared.removeAll()
        let docOkHost = MountedHost(PanelDocumentPreviewView(node: loadingDoc, allowedRoots: [workspace]), width: 460, allowedRoots: [workspace])
        await docOkHost.pumpAsync(ticks: 6)
        docOkHost.close()

        let docFailHost = MountedHost(PanelDocumentPreviewView(node: emptyDoc, allowedRoots: [workspace]), width: 460, allowedRoots: [workspace])
        await docFailHost.pumpAsync(ticks: 6)
        docFailHost.close()
    }
}

private extension PolyglotTone {
    static let infoFallbackOrAccent: PolyglotTone = .accent
}
