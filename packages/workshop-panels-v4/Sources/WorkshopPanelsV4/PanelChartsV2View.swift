import Charts
import Foundation
import SwiftUI
import UIBase
import WorkshopTheme
import WorkshopUI

// MARK: - Swift Charts v2 Contract Models

/// Supported native Apple Swift `Charts` visualization kinds for `.chart` nodes.
public enum PanelChartType: String, Sendable, Equatable, Codable, CaseIterable {
    case bar
    case stackedBar
    case line
    case area
    case pie
    case donut
    case scatter
    case sparkline

    /// Parses canonical names and common LLM/OpenUI aliases into a `PanelChartType`.
    public static func parse(_ raw: String) -> PanelChartType {
        let normalized = raw
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: "_", with: "")
            .replacingOccurrences(of: "-", with: "")
        switch normalized {
        case "bar", "column", "histogram":
            return .bar
        case "stackedbar", "stacked", "stackedcolumn":
            return .stackedBar
        case "line", "trend", "timeseries":
            return .line
        case "area", "stackedarea":
            return .area
        case "pie":
            return .pie
        case "donut", "doughnut", "ring":
            return .donut
        case "scatter", "xy", "bubble", "points":
            return .scatter
        case "sparkline", "spark", "mini":
            return .sparkline
        default:
            return .bar
        }
    }
}

/// Strictly typed data point used by `PanelChartsV2View`.
public struct PanelChartPoint: Identifiable, Sendable, Equatable, Codable {
    public let id: String
    public let label: String
    public let value: Double
    public let xValue: Double?
    public let series: String
    public let tone: PolyglotTone?
    public let detail: String?

    public init(
        id: String,
        label: String,
        value: Double,
        xValue: Double? = nil,
        series: String = "Series",
        tone: PolyglotTone? = nil,
        detail: String? = nil
    ) {
        self.id = id
        self.label = label
        self.value = value
        self.xValue = xValue
        self.series = series
        self.tone = tone
        self.detail = detail
    }
}

/// Strictly typed configuration model decoded from a `.chart` `PolyglotPanelNode`.
public struct PanelChartModel: Sendable, Equatable, Codable {
    public let title: String?
    public let subtitle: String?
    public let chartType: PanelChartType
    public let points: [PanelChartPoint]
    public let xAxisLabel: String?
    public let yAxisLabel: String?
    public let showLegend: Bool
    public let height: Double?
    public let tone: PolyglotTone
    public let unit: String?

    public init(
        title: String? = nil,
        subtitle: String? = nil,
        chartType: PanelChartType = .bar,
        points: [PanelChartPoint],
        xAxisLabel: String? = nil,
        yAxisLabel: String? = nil,
        showLegend: Bool? = nil,
        height: Double? = nil,
        tone: PolyglotTone = .accent,
        unit: String? = nil
    ) {
        self.title = title
        self.subtitle = subtitle
        self.chartType = chartType
        self.points = points
        self.xAxisLabel = xAxisLabel
        self.yAxisLabel = yAxisLabel
        let distinctSeries = Set(points.map(\.series)).count
        let defaultLegend = distinctSeries > 1 || chartType == .pie || chartType == .donut
        self.showLegend = showLegend ?? defaultLegend
        self.height = height
        self.tone = tone
        self.unit = unit
    }

    /// Ordered unique series names in first-seen order.
    public var seriesNames: [String] {
        var seen = Set<String>()
        var ordered: [String] = []
        for point in points where seen.insert(point.series).inserted {
            ordered.append(point.series)
        }
        return ordered
    }

    /// Ordered unique category labels in first-seen order (used by pie/donut legends).
    public var categoryLabels: [String] {
        var seen = Set<String>()
        var ordered: [String] = []
        for point in points where seen.insert(point.label).inserted {
            ordered.append(point.label)
        }
        return ordered
    }

    public var isMultiSeries: Bool {
        seriesNames.count > 1
    }

    public var positiveTotal: Double {
        points.reduce(0) { $0 + max(0, $1.value) }
    }

    /// Decodes a `PanelChartModel` from a `PolyglotPanelNode`, preserving 100% compatibility
    /// with v1 `props["points"] = [{ "label", "value" }]` while adding multi-series & chartType support.
    public static func from(node: PolyglotPanelNode) -> PanelChartModel {
        let props = node.props ?? [:]
        let rawType = props["chartType"]?.stringValue ?? props["type"]?.stringValue ?? "bar"
        let chartType = PanelChartType.parse(rawType)
        let defaultTone = node.tone ?? .accent
        var parsedPoints: [PanelChartPoint] = []

        if let seriesArray = props["series"]?.arrayValue, !seriesArray.isEmpty {
            for (seriesIdx, entry) in seriesArray.enumerated() {
                guard let obj = entry.objectValue else { continue }
                let seriesName = obj["name"]?.stringValue
                    ?? obj["label"]?.stringValue
                    ?? "Series \(seriesIdx + 1)"
                let seriesTone = obj["tone"]?.stringValue.flatMap(PolyglotTone.parse)
                let rawPts = obj["points"]?.arrayValue ?? obj["data"]?.arrayValue ?? []
                for (ptIdx, ptVal) in rawPts.enumerated() {
                    if let point = parsePoint(
                        ptVal,
                        index: ptIdx,
                        seriesPrefix: "s\(seriesIdx)",
                        defaultSeries: seriesName,
                        defaultTone: seriesTone
                    ) {
                        parsedPoints.append(point)
                    }
                }
            }
        }

        if parsedPoints.isEmpty, let rawPoints = props["points"]?.arrayValue {
            for (idx, ptVal) in rawPoints.enumerated() {
                if let point = parsePoint(
                    ptVal,
                    index: idx,
                    seriesPrefix: "p",
                    defaultSeries: "Series",
                    defaultTone: nil
                ) {
                    parsedPoints.append(point)
                }
            }
        }

        return PanelChartModel(
            title: node.title ?? props["title"]?.stringValue,
            subtitle: props["subtitle"]?.stringValue ?? node.text,
            chartType: chartType,
            points: parsedPoints,
            xAxisLabel: props["xAxisLabel"]?.stringValue ?? props["xLabel"]?.stringValue,
            yAxisLabel: props["yAxisLabel"]?.stringValue ?? props["yLabel"]?.stringValue,
            showLegend: props["showLegend"]?.boolValue ?? props["legend"]?.boolValue,
            height: props["height"]?.doubleValue,
            tone: defaultTone,
            unit: props["unit"]?.stringValue
        )
    }

    private static func parsePoint(
        _ entry: PolyglotJSONValue,
        index: Int,
        seriesPrefix: String,
        defaultSeries: String,
        defaultTone: PolyglotTone?
    ) -> PanelChartPoint? {
        if let obj = entry.objectValue {
            let xNum = obj["x"]?.doubleValue ?? obj["xValue"]?.doubleValue
            let label: String
            if let explicitLabel = obj["label"]?.displayString, !explicitLabel.isEmpty {
                label = explicitLabel
            } else if let xNum {
                label = formatCompactNumber(xNum)
            } else {
                label = "\(index + 1)"
            }
            let value = obj["value"]?.doubleValue ?? obj["y"]?.doubleValue ?? 0
            let series = obj["series"]?.stringValue ?? defaultSeries
            let tone = obj["tone"]?.stringValue.flatMap(PolyglotTone.parse) ?? defaultTone
            let detail = obj["detail"]?.stringValue
            return PanelChartPoint(
                id: "\(seriesPrefix)-\(index)-\(series)-\(label)",
                label: label,
                value: value,
                xValue: xNum ?? Double(label),
                series: series,
                tone: tone,
                detail: detail
            )
        }
        if let num = entry.doubleValue {
            return PanelChartPoint(
                id: "\(seriesPrefix)-\(index)",
                label: "\(index + 1)",
                value: num,
                xValue: Double(index + 1),
                series: defaultSeries,
                tone: defaultTone
            )
        }
        return nil
    }

    public static func formatCompactNumber(_ value: Double, unit: String? = nil) -> String {
        let base: String
        if value.rounded() == value, abs(value) < 1_000_000_000 {
            base = String(Int(value))
        } else if abs(value) >= 100 {
            base = String(format: "%.1f", value)
        } else {
            base = String(format: "%.2f", value)
        }
        guard let unit, !unit.isEmpty else { return base }
        if unit == "%" || unit.hasPrefix("%") {
            return "\(base)\(unit)"
        }
        return "\(base) \(unit)"
    }
}

// MARK: - Swift Charts v2 Native View (Organism)

/// Native Apple Swift `Charts` renderer supporting `bar`, `stackedBar`, `line`, `area`,
/// `pie`, `donut`, `scatter`, and `sparkline` across all 4 Workshop themes with interactive
/// hover/selection readouts and `accessibilityReduceMotion` compliance.
public struct PanelChartsV2View: InspectableComponent {
    @Environment(\.workshopTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public let node: PolyglotPanelNode
    public let model: PanelChartModel

    @State private var hoveredLabel: String?
    @State private var pinnedPointID: String?

    public init(node: PolyglotPanelNode) {
        self.node = node
        self.model = PanelChartModel.from(node: node)
    }

    public init(nodeID: String, model: PanelChartModel) {
        self.node = PolyglotPanelNode(id: nodeID, kind: .chart, title: model.title, tone: model.tone)
        self.model = model
    }

    init(
        nodeID: String,
        model: PanelChartModel,
        initialHoveredLabel: String?,
        initialPinnedPointID: String? = nil
    ) {
        self.node = PolyglotPanelNode(id: nodeID, kind: .chart, title: model.title, tone: model.tone)
        self.model = model
        self._hoveredLabel = State(initialValue: initialHoveredLabel)
        self._pinnedPointID = State(initialValue: initialPinnedPointID)
    }

    public var componentDescriptor: ComponentDescriptor {
        ComponentDescriptor(
            id: "organism.panel-chart.\(node.id)",
            name: model.title ?? "Chart",
            atomicLevel: .organism,
            kind: .surface
        )
    }

    private var themePalette: [Color] {
        let primary = model.tone.color(in: theme)
        return [
            primary,
            theme.colors.success.color,
            theme.colors.info.color,
            theme.colors.warning.color,
            theme.colors.rose.color,
            theme.colors.prMerged.color,
            theme.colors.signal.color,
            theme.colors.accentText.color,
        ]
    }

    private var legendDomain: [String] {
        switch model.chartType {
        case .pie, .donut:
            return model.categoryLabels
        default:
            return model.seriesNames
        }
    }

    private var legendColors: [Color] {
        let palette = themePalette
        return legendDomain.enumerated().map { index, key in
            if let explicitTone = model.points.first(where: {
                (model.chartType == .pie || model.chartType == .donut) ? ($0.label == key) : ($0.series == key)
            })?.tone {
                return explicitTone.color(in: theme)
            }
            return palette[index % palette.count]
        }
    }

    private var activePoint: PanelChartPoint? {
        if let hoveredLabel {
            if let match = model.points.first(where: { $0.label == hoveredLabel }) {
                return match
            }
        }
        if let pinnedPointID {
            if let match = model.points.first(where: { $0.id == pinnedPointID }) {
                return match
            }
        }
        return nil
    }

    private var chartHeight: CGFloat {
        if let explicit = model.height {
            return CGFloat(max(44, min(420, explicit)))
        }
        switch model.chartType {
        case .sparkline:
            return 56
        case .pie, .donut:
            return 190
        default:
            return 184
        }
    }

    public var componentBody: some View {
        VStack(alignment: .leading, spacing: theme.space.s2) {
            headerView

            if model.points.isEmpty {
                Text(verbatim: "No chart data")
                    .font(theme.font(\.caption))
                    .foregroundStyle(theme.colors.text300.color)
                    .padding(.vertical, theme.space.s2)
            } else {
                chartSurface
                    .frame(height: chartHeight)
                    .accessibilityElement(children: .contain)
                    .accessibilityLabel(accessibilitySummary)

                if model.showLegend && !legendDomain.isEmpty && model.chartType != .sparkline {
                    legendView
                }
            }
        }
        .padding(model.chartType == .sparkline ? theme.space.s2_5 : theme.space.s3)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: theme.radius.md)
                .fill(theme.colors.bg100.color)
        )
        .overlay(
            RoundedRectangle(cornerRadius: theme.radius.md)
                .stroke(theme.colors.line200.color, lineWidth: 1)
        )
    }

    @ViewBuilder
    private var headerView: some View {
        let hasTitle = !(model.title?.isEmpty ?? true)
        let hasSubtitle = !(model.subtitle?.isEmpty ?? true)
        if hasTitle || hasSubtitle || activePoint != nil || model.chartType == .sparkline {
            HStack(alignment: .firstTextBaseline, spacing: theme.space.s2) {
                VStack(alignment: .leading, spacing: 2) {
                    if let title = model.title, !title.isEmpty {
                        Text(verbatim: title)
                            .font(theme.font(\.small, weight: .semibold))
                            .foregroundStyle(theme.colors.text100.color)
                            .lineLimit(1)
                    }
                    if let subtitle = model.subtitle, !subtitle.isEmpty {
                        Text(verbatim: subtitle)
                            .font(theme.font(\.caption))
                            .foregroundStyle(theme.colors.text300.color)
                            .lineLimit(1)
                    }
                }
                Spacer(minLength: theme.space.s1)
                if let active = activePoint {
                    hoverReadout(for: active)
                } else if model.chartType == .sparkline, let last = model.points.last {
                    sparklineReadout(latest: last)
                }
            }
        }
    }

    private func hoverReadout(for point: PanelChartPoint) -> some View {
        let formatted = PanelChartModel.formatCompactNumber(point.value, unit: model.unit)
        let summary = model.isMultiSeries
            ? "\(point.label) · \(point.series): \(formatted)"
            : "\(point.label): \(formatted)"
        return Text(verbatim: summary)
            .font(theme.monospaced(\.caption, weight: .medium))
            .foregroundStyle(theme.colors.accentText.color)
            .lineLimit(1)
            .padding(.horizontal, theme.space.s2)
            .padding(.vertical, 2)
            .background(
                RoundedRectangle(cornerRadius: theme.radius.xs)
                    .fill(theme.colors.bg200.color)
            )
            .animation(reduceMotion ? nil : theme.animation(\.fast, reduceMotion: false), value: summary)
    }

    private func sparklineReadout(latest: PanelChartPoint) -> some View {
        let formatted = PanelChartModel.formatCompactNumber(latest.value, unit: model.unit)
        return Text(verbatim: formatted)
            .font(theme.monospaced(\.small, weight: .semibold))
            .foregroundStyle(model.tone.color(in: theme))
            .lineLimit(1)
    }

    @ViewBuilder
    private var chartSurface: some View {
        switch model.chartType {
        case .bar:
            barChartView
        case .stackedBar:
            stackedBarChartView
        case .line:
            lineChartView
        case .area:
            areaChartView
        case .pie, .donut:
            sectorChartView
        case .scatter:
            scatterChartView
        case .sparkline:
            sparklineChartView
        }
    }

    private var xTitle: String { model.xAxisLabel ?? "Category" }
    private var yTitle: String { model.yAxisLabel ?? "Value" }

    private var barChartView: some View {
        let multi = model.isMultiSeries
        return Chart(model.points) { point in
            if multi {
                BarMark(
                    x: .value(xTitle, point.label),
                    y: .value(yTitle, point.value)
                )
                .foregroundStyle(by: .value("Series", point.series))
                .position(by: .value("Series", point.series))
                .cornerRadius(theme.radius.xs)
            } else {
                BarMark(
                    x: .value(xTitle, point.label),
                    y: .value(yTitle, point.value)
                )
                .foregroundStyle(
                    hoveredLabel == point.label
                        ? theme.colors.accentText.color
                        : (point.tone ?? model.tone).color(in: theme)
                )
                .cornerRadius(theme.radius.xs)
            }
        }
        .modifier(ChartStyleModifier(
            theme: theme,
            domain: legendDomain,
            colors: legendColors,
            applyScale: multi,
            showAxes: true,
            xAxisLabel: model.xAxisLabel,
            yAxisLabel: model.yAxisLabel
        ))
        .chartOverlay { proxy in
            categoricalInteractionOverlay(proxy: proxy)
        }
    }

    private var stackedBarChartView: some View {
        Chart(model.points) { point in
            BarMark(
                x: .value(xTitle, point.label),
                y: .value(yTitle, point.value)
            )
            .foregroundStyle(by: .value("Series", point.series))
            .cornerRadius(theme.radius.xs)
        }
        .modifier(ChartStyleModifier(
            theme: theme,
            domain: legendDomain,
            colors: legendColors,
            applyScale: true,
            showAxes: true,
            xAxisLabel: model.xAxisLabel,
            yAxisLabel: model.yAxisLabel
        ))
        .chartOverlay { proxy in
            categoricalInteractionOverlay(proxy: proxy)
        }
    }

    private var lineChartView: some View {
        let interpolation: InterpolationMethod = model.points.count >= 3 ? .catmullRom : .linear
        return Chart(model.points) { point in
            LineMark(
                x: .value(xTitle, point.label),
                y: .value(yTitle, point.value)
            )
            .foregroundStyle(by: .value("Series", point.series))
            .interpolationMethod(interpolation)
            .lineStyle(StrokeStyle(lineWidth: 2))

            PointMark(
                x: .value(xTitle, point.label),
                y: .value(yTitle, point.value)
            )
            .foregroundStyle(by: .value("Series", point.series))
            .symbolSize(hoveredLabel == point.label ? 64 : 32)
        }
        .modifier(ChartStyleModifier(
            theme: theme,
            domain: legendDomain,
            colors: legendColors,
            applyScale: true,
            showAxes: true,
            xAxisLabel: model.xAxisLabel,
            yAxisLabel: model.yAxisLabel
        ))
        .chartOverlay { proxy in
            categoricalInteractionOverlay(proxy: proxy)
        }
    }

    private var areaChartView: some View {
        let interpolation: InterpolationMethod = model.points.count >= 3 ? .catmullRom : .linear
        return Chart(model.points) { point in
            AreaMark(
                x: .value(xTitle, point.label),
                y: .value(yTitle, point.value)
            )
            .foregroundStyle(by: .value("Series", point.series))
            .interpolationMethod(interpolation)
            .opacity(0.24)

            LineMark(
                x: .value(xTitle, point.label),
                y: .value(yTitle, point.value)
            )
            .foregroundStyle(by: .value("Series", point.series))
            .interpolationMethod(interpolation)
            .lineStyle(StrokeStyle(lineWidth: 2))
        }
        .modifier(ChartStyleModifier(
            theme: theme,
            domain: legendDomain,
            colors: legendColors,
            applyScale: true,
            showAxes: true,
            xAxisLabel: model.xAxisLabel,
            yAxisLabel: model.yAxisLabel
        ))
        .chartOverlay { proxy in
            categoricalInteractionOverlay(proxy: proxy)
        }
    }

    private var sectorChartView: some View {
        let isDonut = model.chartType == .donut
        let total = model.positiveTotal
        return Chart(model.points) { point in
            SectorMark(
                angle: .value(yTitle, max(0, point.value)),
                innerRadius: .ratio(isDonut ? 0.56 : 0.0),
                angularInset: 1.5
            )
            .foregroundStyle(by: .value("Category", point.label))
            .cornerRadius(theme.radius.xs)
            .opacity(pinnedPointID == nil || pinnedPointID == point.id ? 1.0 : 0.45)
        }
        .chartForegroundStyleScale(domain: legendDomain, range: legendColors)
        .chartLegend(.hidden)
        .chartBackground { _ in
            if isDonut {
                VStack(spacing: 2) {
                    Text(verbatim: PanelChartModel.formatCompactNumber(
                        activePoint?.value ?? total,
                        unit: model.unit
                    ))
                    .font(theme.monospaced(\.small, weight: .semibold))
                    .foregroundStyle(theme.colors.text100.color)
                    Text(verbatim: activePoint?.label ?? "Total")
                        .font(theme.font(\.axis))
                        .foregroundStyle(theme.colors.text300.color)
                        .lineLimit(1)
                }
            }
        }
    }

    private var scatterChartView: some View {
        let indexed = Array(model.points.enumerated())
        return Chart(indexed, id: \.element.id) { index, point in
            PointMark(
                x: .value(xTitle, point.xValue ?? Double(index + 1)),
                y: .value(yTitle, point.value)
            )
            .foregroundStyle(by: .value("Series", point.series))
            .symbolSize(pinnedPointID == point.id ? 80 : 48)
        }
        .modifier(ChartStyleModifier(
            theme: theme,
            domain: legendDomain,
            colors: legendColors,
            applyScale: true,
            showAxes: true,
            xAxisLabel: model.xAxisLabel,
            yAxisLabel: model.yAxisLabel
        ))
    }

    private var sparklineChartView: some View {
        let indexed = Array(model.points.enumerated())
        let strokeColor = model.tone.color(in: theme)
        return Chart(indexed, id: \.element.id) { index, point in
            AreaMark(
                x: .value("Index", index),
                y: .value(yTitle, point.value)
            )
            .foregroundStyle(strokeColor.opacity(0.18))
            .interpolationMethod(.catmullRom)

            LineMark(
                x: .value("Index", index),
                y: .value(yTitle, point.value)
            )
            .foregroundStyle(strokeColor)
            .interpolationMethod(.catmullRom)
            .lineStyle(StrokeStyle(lineWidth: 2))
        }
        .chartXAxis(.hidden)
        .chartYAxis(.hidden)
        .chartLegend(.hidden)
    }

    static func hoverPlotX(phase: HoverPhase, originX: CGFloat?) -> CGFloat? {
        guard case .active(let location) = phase, let originX else { return nil }
        return location.x - originX
    }

    static func applyHoverResult(phase: HoverPhase, resolvedLabel: String?, currentLabel: String?) -> String? {
        switch phase {
        case .active:
            return resolvedLabel ?? currentLabel
        case .ended:
            return nil
        }
    }

    static func tapPlotX(location: CGPoint, originX: CGFloat?) -> CGFloat? {
        guard let originX else { return nil }
        return location.x - originX
    }

    static func applyTapResult(
        resolvedLabel: String?,
        currentPinnedID: String?,
        points: [PanelChartPoint]
    ) -> String? {
        guard let resolvedLabel,
              let match = points.first(where: { $0.label == resolvedLabel }) else {
            return currentPinnedID
        }
        return (currentPinnedID == match.id) ? nil : match.id
    }

    private func categoricalInteractionOverlay(proxy: ChartProxy) -> some View {
        GeometryReader { geo in
            let originX = proxy.plotFrame.map { geo[$0].origin.x }
            Rectangle()
                .fill(.clear)
                .contentShape(Rectangle())
                .onContinuousHover { phase in
                    let resolved: String? = if let x = Self.hoverPlotX(phase: phase, originX: originX) {
                        proxy.value(atX: x)
                    } else {
                        nil
                    }
                    hoveredLabel = Self.applyHoverResult(phase: phase, resolvedLabel: resolved, currentLabel: hoveredLabel)
                }
                .onTapGesture { location in
                    let resolved: String? = if let x = Self.tapPlotX(location: location, originX: originX) {
                        proxy.value(atX: x)
                    } else {
                        nil
                    }
                    pinnedPointID = Self.applyTapResult(resolvedLabel: resolved, currentPinnedID: pinnedPointID, points: model.points)
                }
        }
    }

    private var legendView: some View {
        let total = max(model.positiveTotal, 0.0001)
        let isSector = model.chartType == .pie || model.chartType == .donut
        return FlowLayout(spacing: theme.space.s2) {
            ForEach(Array(legendDomain.enumerated()), id: \.offset) { index, name in
                let swatch = legendColors[index % max(1, legendColors.count)]
                let matchingPoint = isSector ? model.points.first(where: { $0.label == name }) : nil
                let isSelected = matchingPoint != nil && pinnedPointID == matchingPoint?.id

                Button {
                    if let matchingPoint {
                        pinnedPointID = (pinnedPointID == matchingPoint.id) ? nil : matchingPoint.id
                    }
                } label: {
                    HStack(spacing: theme.space.s1) {
                        Circle()
                            .fill(swatch)
                            .frame(width: 7, height: 7)
                        Text(verbatim: name)
                            .font(theme.font(\.caption, weight: isSelected ? .semibold : .regular))
                            .foregroundStyle(isSelected ? theme.colors.text100.color : theme.colors.text200.color)
                            .lineLimit(1)
                        if let matchingPoint {
                            let pct = Int(((max(0, matchingPoint.value) / total) * 100).rounded())
                            Text(verbatim: "\(pct)%")
                                .font(theme.monospaced(\.axis))
                                .foregroundStyle(theme.colors.text300.color)
                        }
                    }
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var accessibilitySummary: String {
        let title = model.title ?? "Chart"
        return "\(title), \(model.chartType.rawValue) chart with \(model.points.count) data points"
    }
}

struct ChartStyleModifier: ViewModifier {
    let theme: ThemeTokens
    let domain: [String]
    let colors: [Color]
    let applyScale: Bool
    let showAxes: Bool
    let xAxisLabel: String?
    let yAxisLabel: String?

    @ViewBuilder
    func body(content: Content) -> some View {
        let scaled = Group {
            if applyScale && !domain.isEmpty {
                content.chartForegroundStyleScale(domain: domain, range: colors)
            } else {
                content
            }
        }
        .chartLegend(.hidden)

        if showAxes {
            scaled
                .chartXAxis {
                    AxisMarks { _ in
                        AxisValueLabel()
                            .font(theme.font(\.axis))
                            .foregroundStyle(theme.colors.text300.color)
                    }
                }
                .chartYAxis {
                    AxisMarks { _ in
                        AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5))
                            .foregroundStyle(theme.colors.line100.color)
                        AxisValueLabel()
                            .font(theme.font(\.axis))
                            .foregroundStyle(theme.colors.text300.color)
                    }
                }
                .chartXAxisLabel(xAxisLabel ?? "", alignment: .center)
                .chartYAxisLabel(yAxisLabel ?? "", alignment: .center)
        } else {
            scaled
                .chartXAxis(.hidden)
                .chartYAxis(.hidden)
        }
    }
}

// MARK: - 4-Theme Previews

#if DEBUG
private enum PanelChartsV2PreviewFixture {
    static let sample = PanelChartModel(
        title: "Build Latency Trend",
        chartType: .line,
        points: [
            PanelChartPoint(id: "p1", label: "S1", value: 137, series: "Debt"),
            PanelChartPoint(id: "p2", label: "S3", value: 91, series: "Debt"),
            PanelChartPoint(id: "p3", label: "S5", value: 42, series: "Debt"),
            PanelChartPoint(id: "p4", label: "S1", value: 84, series: "Tests"),
            PanelChartPoint(id: "p5", label: "S3", value: 112, series: "Tests"),
            PanelChartPoint(id: "p6", label: "S5", value: 148, series: "Tests"),
        ],
        unit: "ms"
    )
}

#Preview("Charts v2 — Helms Default") {
    PanelChartsV2View(nodeID: "chart-preview", model: PanelChartsV2PreviewFixture.sample)
        .frame(width: 460)
        .padding()
        .environment(\.workshopTheme, .helms)
}

#Preview("Charts v2 — Helms Light") {
    PanelChartsV2View(nodeID: "chart-preview", model: PanelChartsV2PreviewFixture.sample)
        .frame(width: 460)
        .padding()
        .environment(\.workshopTheme, .helmsLight)
}

#Preview("Charts v2 — Helms Dark") {
    PanelChartsV2View(nodeID: "chart-preview", model: PanelChartsV2PreviewFixture.sample)
        .frame(width: 460)
        .padding()
        .environment(\.workshopTheme, .helmsDark)
}

#Preview("Charts v2 — Ink Studio") {
    PanelChartsV2View(nodeID: "chart-preview", model: PanelChartsV2PreviewFixture.sample)
        .frame(width: 460)
        .padding()
        .environment(\.workshopTheme, .ink)
}
#endif
