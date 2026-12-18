import SwiftUI
import UIBase
import WorkshopTheme

/// Chrome DevTools-style floating hover tooltip displaying a component's atomic level,
/// name, pixel dimensions, optional source location, and active theme token summary.
@available(macOS 14, *)
public struct ElementHoverTooltip: InspectableComponent {
    public let snapshot: ComponentGeometrySnapshot
    public let tokenSummary: String?

    @Environment(\.adeTheme) private var theme

    public init(snapshot: ComponentGeometrySnapshot, tokenSummary: String? = nil) {
        self.snapshot = snapshot
        self.tokenSummary = tokenSummary
    }

    public var dimensionsText: String {
        "\(snapshot.widthInt) × \(snapshot.heightInt)"
    }

    public var componentDescriptor: ComponentDescriptor {
        ComponentDescriptor(
            id: "molecule.element-hover-tooltip.\(TextInput.slug(snapshot.descriptor.id))",
            name: "Element Hover Tooltip",
            atomicLevel: .molecule,
            kind: .surface,
            properties: [
                ComponentProperty(name: "targetID", value: snapshot.descriptor.id, group: "inspection"),
                ComponentProperty(name: "targetLevel", value: snapshot.descriptor.atomicLevel.rawValue, group: "inspection"),
                ComponentProperty(name: "dimensions", value: dimensionsText, group: "geometry"),
            ]
        )
    }

    public var componentBody: some View {
        let resolvedSummary = tokenSummary ?? "\(theme.name) · \(theme.scheme.rawValue)"

        VStack(alignment: .leading, spacing: theme.space.s1) {
            HStack(spacing: theme.space.s1_5) {
                Tag(snapshot.descriptor.atomicLevel.shortLabel, tone: .accent)
                Text(verbatim: snapshot.descriptor.name)
                    .font(theme.font(\.caption, weight: .semibold))
                    .foregroundStyle(theme.color(\.text100))
                    .lineLimit(1)
                    .truncationMode(.middle)
                Spacer(minLength: theme.space.s1_5)
                Text(verbatim: dimensionsText)
                    .font(theme.monospaced(\.label, weight: .medium))
                    .foregroundStyle(theme.color(\.text200))
                    .lineLimit(1)
            }

            if let sourceLocation = snapshot.descriptor.sourceLocation {
                Text(verbatim: sourceLocation.displayString)
                    .font(theme.monospaced(\.axis))
                    .foregroundStyle(theme.color(\.text300))
                    .lineLimit(1)
                    .truncationMode(.middle)
            }

            Text(verbatim: resolvedSummary)
                .font(theme.monospaced(\.axis))
                .foregroundStyle(theme.color(\.accentText))
                .lineLimit(1)
                .truncationMode(.middle)
        }
        .padding(theme.space.s2)
        .background(theme.color(\.bg200))
        .surfaceBorder(theme.colors.accent)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(
            "\(snapshot.descriptor.atomicLevel.displayName) \(snapshot.descriptor.name), \(dimensionsText) points"
        )
    }
}

/// Visual nested Chrome DevTools-style box model showing outer frame origin, 1px border hairline,
/// spacing/padding ring, inner content dimensions, and corner radius token readout.
@available(macOS 14, *)
public struct BoxModelDiagram: InspectableComponent {
    public let snapshot: ComponentGeometrySnapshot
    public let paddingTokenLabel: String?
    public let cornerRadiusLabel: String

    @Environment(\.adeTheme) private var theme

    public init(
        snapshot: ComponentGeometrySnapshot,
        paddingTokenLabel: String? = nil,
        cornerRadiusLabel: String = "0pt · square"
    ) {
        self.snapshot = snapshot
        self.paddingTokenLabel = paddingTokenLabel
        self.cornerRadiusLabel = cornerRadiusLabel
    }

    public var originText: String {
        "\(Int(snapshot.frame.origin.x.rounded())), \(Int(snapshot.frame.origin.y.rounded()))"
    }

    public var contentSizeText: String {
        "\(snapshot.widthInt) × \(snapshot.heightInt)"
    }

    public var componentDescriptor: ComponentDescriptor {
        ComponentDescriptor(
            id: "molecule.box-model-diagram.\(TextInput.slug(snapshot.descriptor.id))",
            name: "Box Model Diagram",
            atomicLevel: .molecule,
            kind: .surface,
            properties: [
                ComponentProperty(name: "origin", value: originText, group: "geometry"),
                ComponentProperty(name: "size", value: contentSizeText, group: "geometry"),
                ComponentProperty(name: "radius", value: cornerRadiusLabel, group: "tokens"),
            ]
        )
    }

    public var componentBody: some View {
        let resolvedPadding = paddingTokenLabel ?? "s2 · \(Int(theme.space.s2.rounded()))pt"

        VStack(alignment: .leading, spacing: theme.space.s1_5) {
            // Outer frame origin box
            VStack(alignment: .leading, spacing: theme.space.s1) {
                HStack(spacing: theme.space.s1) {
                    Text("frame")
                        .font(theme.monospaced(\.axis, weight: .semibold))
                        .foregroundStyle(theme.color(\.text300))
                    Spacer(minLength: theme.space.s1)
                    Text(verbatim: originText)
                        .font(theme.monospaced(\.axis))
                        .foregroundStyle(theme.color(\.text200))
                }

                // Border hairline ring (1px)
                VStack(alignment: .leading, spacing: theme.space.s1) {
                    HStack(spacing: theme.space.s1) {
                        Text("border")
                            .font(theme.monospaced(\.axis, weight: .semibold))
                            .foregroundStyle(theme.color(\.warning))
                        Spacer(minLength: theme.space.s1)
                        Text("1px")
                            .font(theme.monospaced(\.axis))
                            .foregroundStyle(theme.color(\.text200))
                    }

                    // Padding / spacing ring
                    VStack(alignment: .leading, spacing: theme.space.s1) {
                        HStack(spacing: theme.space.s1) {
                            Text("padding")
                                .font(theme.monospaced(\.axis, weight: .semibold))
                                .foregroundStyle(theme.color(\.success))
                            Spacer(minLength: theme.space.s1)
                            Text(verbatim: resolvedPadding)
                                .font(theme.monospaced(\.axis))
                                .foregroundStyle(theme.color(\.text200))
                        }

                        // Inner content box (W × H)
                        Text(verbatim: contentSizeText)
                            .font(theme.monospaced(\.caption, weight: .semibold))
                            .foregroundStyle(theme.color(\.text100))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, theme.space.s2)
                            .padding(.horizontal, theme.space.s2)
                            .background(theme.color(\.accentSoft))
                            .surfaceBorder(theme.colors.accent)
                    }
                    .padding(theme.space.s2)
                    .background(theme.color(\.successSoft))
                    .surfaceBorder(theme.colors.success, dashed: true)
                }
                .padding(theme.space.s2)
                .background(theme.color(\.warningSoft))
                .surfaceBorder(theme.colors.warning)
            }
            .padding(theme.space.s2)
            .background(theme.color(\.bg100))
            .surfaceBorder(theme.colors.line300, dashed: true)

            HStack(spacing: theme.space.s2) {
                Text("radius")
                    .font(theme.monospaced(\.axis, weight: .semibold))
                    .foregroundStyle(theme.color(\.text300))
                Text(verbatim: cornerRadiusLabel)
                    .font(theme.monospaced(\.axis))
                    .foregroundStyle(theme.color(\.text200))
                Spacer(minLength: theme.space.s1)
                Text(verbatim: "L\(snapshot.depth)")
                    .font(theme.monospaced(\.axis))
                    .foregroundStyle(theme.color(\.text300))
            }
        }
        .padding(theme.space.s2)
        .background(theme.color(\.bg200))
        .surfaceBorder(theme.colors.line200)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(
            "Box model for \(snapshot.descriptor.name), origin \(originText), size \(contentSizeText), radius \(cornerRadiusLabel)"
        )
    }
}

/// Paginated, filterable component hierarchy tree with depth indentation, hover synchronization,
/// and an ancestor breadcrumb trail for the currently selected component.
@available(macOS 14, *)
public struct ComponentTreeView: InspectableComponent {
    public let snapshots: [ComponentGeometrySnapshot]
    public let selectedID: String?
    public let hoveredID: String?
    @Binding private var searchQuery: String
    private let onSelect: (ComponentGeometrySnapshot) -> Void
    private let onHover: (String?) -> Void

    @Environment(\.adeTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(
        snapshots: [ComponentGeometrySnapshot],
        selectedID: String?,
        hoveredID: String?,
        searchQuery: Binding<String>,
        onSelect: @escaping (ComponentGeometrySnapshot) -> Void,
        onHover: @escaping (String?) -> Void
    ) {
        self.snapshots = snapshots
        self.selectedID = selectedID
        self.hoveredID = hoveredID
        self._searchQuery = searchQuery
        self.onSelect = onSelect
        self.onHover = onHover
    }

    /// Snapshots filtered by `searchQuery` across component name, ID, atomic level, and source location.
    public var filteredSnapshots: [ComponentGeometrySnapshot] {
        let needle = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !needle.isEmpty else { return snapshots }
        return snapshots.filter { snapshot in
            snapshot.descriptor.name.lowercased().contains(needle)
                || snapshot.descriptor.id.lowercased().contains(needle)
                || snapshot.descriptor.atomicLevel.shortLabel.lowercased().contains(needle)
                || snapshot.descriptor.atomicLevel.displayName.lowercased().contains(needle)
                || (snapshot.descriptor.sourceLocation?.displayString.lowercased().contains(needle) ?? false)
        }
    }

    /// Ordered root-to-selected ancestor chain for `selectedID`, guarded against parent cycles.
    public var selectedAncestorChain: [ComponentGeometrySnapshot] {
        guard let selectedID else { return [] }
        let lookup = Dictionary(uniqueKeysWithValues: snapshots.map { ($0.id, $0) })
        var chain: [ComponentGeometrySnapshot] = []
        var visited: Set<String> = []
        var cursor: String? = selectedID

        while let currentID = cursor, !visited.contains(currentID), let node = lookup[currentID] {
            visited.insert(currentID)
            chain.append(node)
            cursor = node.parentID
        }
        return chain.reversed()
    }

    /// Breadcrumb items derived from `selectedAncestorChain`.
    public var breadcrumbItems: [BreadcrumbItem] {
        let chain = selectedAncestorChain
        return chain.enumerated().map { index, node in
            BreadcrumbItem(
                id: node.id,
                title: node.descriptor.name,
                isCurrent: index == chain.count - 1
            )
        }
    }

    public var componentDescriptor: ComponentDescriptor {
        ComponentDescriptor(
            id: "organism.component-tree-view",
            name: "Component Tree View",
            atomicLevel: .organism,
            kind: .panel,
            properties: [
                ComponentProperty(name: "count", value: "\(snapshots.count)", group: "content"),
                ComponentProperty(name: "filteredCount", value: "\(filteredSnapshots.count)", group: "content"),
                ComponentProperty(name: "selectedID", value: selectedID ?? "none", group: "state"),
            ]
        )
    }

    public var componentBody: some View {
        let items = filteredSnapshots
        let crumbs = breadcrumbItems

        VStack(alignment: .leading, spacing: theme.space.s2) {
            SearchBar(query: $searchQuery, placeholder: "Filter components…")

            ResponsivePagedList(
                items: items,
                estimatedRowHeight: theme.size.controlSm,
                spacing: theme.space.s0_5,
                maximumColumns: 1,
                itemLabel: "components"
            ) { snapshot in
                treeRow(snapshot)
            } emptyContent: {
                EmptyState(
                    placement: .panel,
                    title: "No matching components",
                    message: "Adjust the filter to inspect components."
                )
            }

            if !crumbs.isEmpty {
                Hairline()
                BreadcrumbBar(items: crumbs) { item in
                    if let match = snapshots.first(where: { $0.id == item.id }) {
                        onSelect(match)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .accessibilityElement(children: .contain)
    }

    private func treeRow(_ snapshot: ComponentGeometrySnapshot) -> some View {
        let isSelected = selectedID == snapshot.id
        let isHovered = hoveredID == snapshot.id
        let indent = Double(min(snapshot.depth, 8)) * theme.space.s2_5
        let backgroundColor: Color = isSelected
            ? theme.color(\.accentSoft)
            : (isHovered ? theme.color(\.bg300) : .clear)

        return Button {
            onSelect(snapshot)
        } label: {
            HStack(spacing: theme.space.s1_5) {
                Tag(snapshot.descriptor.atomicLevel.shortLabel, tone: Self.tagTone(for: snapshot.descriptor.atomicLevel))

                Text(verbatim: snapshot.descriptor.name)
                    .font(theme.font(\.caption, weight: isSelected ? .semibold : .regular))
                    .foregroundStyle(isSelected ? theme.color(\.accentText) : theme.color(\.text100))
                    .lineLimit(1)
                    .truncationMode(.middle)

                Spacer(minLength: theme.space.s1)

                Text(verbatim: "\(snapshot.widthInt)×\(snapshot.heightInt)")
                    .font(theme.monospaced(\.axis))
                    .foregroundStyle(theme.color(\.text300))
                    .lineLimit(1)
            }
            .padding(.leading, theme.space.s2 + indent)
            .padding(.trailing, theme.space.s2)
            .frame(maxWidth: .infinity, minHeight: theme.size.controlSm, alignment: .leading)
            .background(backgroundColor)
            .overlay {
                if isSelected {
                    Rectangle().strokeBorder(theme.color(\.accent), lineWidth: Metrics.hairline)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            if hovering {
                onHover(snapshot.id)
            } else if hoveredID == snapshot.id {
                onHover(nil)
            }
        }
        .animation(Motion.animation(\.fast, in: theme, reduceMotion: reduceMotion), value: isSelected)
        .accessibilityLabel(
            "\(snapshot.descriptor.atomicLevel.displayName) \(snapshot.descriptor.name), \(snapshot.widthInt) by \(snapshot.heightInt)"
        )
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    /// Maps an `AtomicLevel` to its semantic `TagTone`.
    public static func tagTone(for level: AtomicLevel) -> TagTone {
        switch level {
        case .slot: .accent
        case .atom: .info
        case .molecule: .success
        case .organism: .warning
        case .template, .page: .neutral
        }
    }
}

/// Paginated audit findings panel displaying WCAG AA/AAA contrast badges and per-rule diagnostic rows.
@available(macOS 14, *)
public struct ElementAuditList: InspectableComponent {
    public let findings: [ElementAuditFinding]
    public let contrastRatio: Double?

    @Environment(\.adeTheme) private var theme

    public init(findings: [ElementAuditFinding], contrastRatio: Double? = nil) {
        self.findings = findings
        self.contrastRatio = contrastRatio
    }

    /// Tone for the WCAG AA badge based on `contrastRatio`.
    public var aaBadgeTone: TagTone {
        guard let ratio = contrastRatio else { return .neutral }
        if ContrastMath.meetsAA(ratio) {
            return .success
        }
        if ContrastMath.meetsAA(ratio, largeText: true) {
            return .warning
        }
        return .danger
    }

    /// Tone for the WCAG AAA badge based on `contrastRatio`.
    public var aaaBadgeTone: TagTone {
        guard let ratio = contrastRatio else { return .neutral }
        if ContrastMath.meetsAAA(ratio) {
            return .success
        }
        if ContrastMath.meetsAAA(ratio, largeText: true) {
            return .warning
        }
        return .danger
    }

    /// Maps an `AuditSeverity` to its corresponding `StatusLightState`.
    public static func statusLightState(for severity: AuditSeverity) -> StatusLightState {
        switch severity {
        case .pass: .ok
        case .warning: .warn
        case .fail: .fail
        }
    }

    public var componentDescriptor: ComponentDescriptor {
        let failCount = findings.filter { $0.severity == .fail }.count
        let warningCount = findings.filter { $0.severity == .warning }.count
        return ComponentDescriptor(
            id: "organism.element-audit-list",
            name: "Element Audit List",
            atomicLevel: .organism,
            kind: .panel,
            properties: [
                ComponentProperty(name: "findingsCount", value: "\(findings.count)", group: "content"),
                ComponentProperty(name: "failCount", value: "\(failCount)", group: "state"),
                ComponentProperty(name: "warningCount", value: "\(warningCount)", group: "state"),
            ]
        )
    }

    public var componentBody: some View {
        VStack(alignment: .leading, spacing: theme.space.s2) {
            if let ratio = contrastRatio {
                contrastSummaryRow(ratio: ratio)
            }

            ResponsivePagedList(
                items: findings,
                estimatedRowHeight: theme.size.row + theme.space.s3,
                spacing: theme.space.s1,
                maximumColumns: 1,
                itemLabel: "findings"
            ) { finding in
                findingRow(finding)
            } emptyContent: {
                EmptyState(
                    placement: .panel,
                    title: "No audit findings",
                    message: "Select an element to evaluate contrast, labels, and layout checks."
                )
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .accessibilityElement(children: .contain)
    }

    private func contrastSummaryRow(ratio: Double) -> some View {
        let formatted = String(format: "%.2f:1", ratio)
        return HStack(spacing: theme.space.s2) {
            VStack(alignment: .leading, spacing: theme.space.s0_5) {
                Text("WCAG Contrast")
                    .font(theme.font(\.caption, weight: .semibold))
                    .foregroundStyle(theme.color(\.text100))
                Text(verbatim: formatted)
                    .font(theme.monospaced(\.label))
                    .foregroundStyle(theme.color(\.text200))
            }
            Spacer(minLength: theme.space.s1)
            Tag("AA", tone: aaBadgeTone)
            Tag("AAA", tone: aaaBadgeTone)
        }
        .padding(theme.space.s2)
        .background(theme.color(\.bg200))
        .surfaceBorder(theme.colors.line200)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(
            "WCAG contrast \(formatted), AA \(ContrastMath.meetsAA(ratio) ? "pass" : "fail"), AAA \(ContrastMath.meetsAAA(ratio) ? "pass" : "fail")"
        )
    }

    private func findingRow(_ finding: ElementAuditFinding) -> some View {
        HStack(alignment: .top, spacing: theme.space.s2) {
            StatusLightMark(state: Self.statusLightState(for: finding.severity))
                .padding(.top, theme.space.s1)

            VStack(alignment: .leading, spacing: theme.space.s0_5) {
                Text(verbatim: finding.rule)
                    .font(theme.font(\.caption, weight: .semibold))
                    .foregroundStyle(theme.color(\.text100))
                    .lineLimit(1)

                Text(verbatim: finding.message)
                    .font(theme.font(\.caption))
                    .foregroundStyle(theme.color(\.text200))
                    .lineLimit(2)

                if let detail = finding.detail, !detail.isEmpty {
                    Text(verbatim: detail)
                        .font(theme.monospaced(\.axis))
                        .foregroundStyle(theme.color(\.text300))
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(theme.space.s2)
        .background(theme.color(\.bg200))
        .surfaceBorder(theme.colors.line200)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(finding.severity.rawValue): \(finding.rule), \(finding.message)")
    }
}
