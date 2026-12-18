import CoreGraphics
import Foundation

/// Source file path and line number where a component descriptor was instantiated.
public struct SourceLocation: Codable, Equatable, Hashable, Sendable {
    public let filePath: String
    public let line: Int

    public init(filePath: String, line: Int) {
        self.filePath = filePath
        self.line = max(0, line)
    }

    /// Last path component of `filePath`.
    public var fileName: String {
        guard !filePath.isEmpty else { return "" }
        return filePath.split(separator: "/", omittingEmptySubsequences: true).last.map(String.init) ?? filePath
    }

    /// Compact `FileName.swift:line` label.
    public var displayString: String {
        "\(fileName):\(line)"
    }
}

/// Live geometry snapshot captured for an inspectable component in the active view hierarchy.
public struct ComponentGeometrySnapshot: Identifiable, Sendable, Equatable {
    public var id: String { descriptor.id }
    public let descriptor: ComponentDescriptor
    public let parentID: String?
    public let depth: Int
    public let frame: CGRect

    public var widthInt: Int { Int(frame.width.rounded()) }
    public var heightInt: Int { Int(frame.height.rounded()) }

    public init(
        descriptor: ComponentDescriptor,
        parentID: String? = nil,
        depth: Int = 0,
        frame: CGRect
    ) {
        self.descriptor = descriptor
        self.parentID = parentID
        self.depth = max(0, depth)
        self.frame = frame
    }
}

/// Outcome severity for one element audit check.
public enum AuditSeverity: String, Codable, Sendable, CaseIterable, Equatable, Hashable {
    case pass
    case warning
    case fail
}

/// Single diagnostic result produced by `ElementAuditEngine`.
public struct ElementAuditFinding: Identifiable, Codable, Sendable, Equatable, Hashable {
    public let id: String
    public let rule: String
    public let severity: AuditSeverity
    public let message: String
    public let detail: String?

    public init(
        id: String,
        rule: String,
        severity: AuditSeverity,
        message: String,
        detail: String? = nil
    ) {
        self.id = id
        self.rule = rule
        self.severity = severity
        self.message = message
        self.detail = detail
    }
}

/// Normalized sRGB color channels in `0.0...1.0` for headless contrast calculations.
public struct SRGBChannel: Sendable, Equatable, Hashable, Codable {
    public let r: Double
    public let g: Double
    public let b: Double
    public let a: Double

    public init(r: Double, g: Double, b: Double, a: Double = 1.0) {
        self.r = Self.clampUnit(r)
        self.g = Self.clampUnit(g)
        self.b = Self.clampUnit(b)
        self.a = Self.clampUnit(a)
    }

    private static func clampUnit(_ value: Double) -> Double {
        guard value.isFinite else { return 0 }
        return min(max(value, 0), 1)
    }
}

/// Pure WCAG 2.1 luminance and contrast ratio math.
public enum ContrastMath {
    /// Computes WCAG 2.1 relative luminance in `0.0...1.0`.
    public static func relativeLuminance(_ color: SRGBChannel) -> Double {
        func linearize(_ channel: Double) -> Double {
            let clamped = min(max(channel.isFinite ? channel : 0, 0), 1)
            return clamped <= 0.04045 ? (clamped / 12.92) : pow((clamped + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linearize(color.r)
            + 0.7152 * linearize(color.g)
            + 0.0722 * linearize(color.b)
    }

    /// Computes WCAG 2.1 contrast ratio `(L1 + 0.05) / (L2 + 0.05)` in `1.0...21.0`.
    public static func ratio(foreground: SRGBChannel, background: SRGBChannel) -> Double {
        let l1 = relativeLuminance(foreground)
        let l2 = relativeLuminance(background)
        let lighter = max(l1, l2)
        let darker = min(l1, l2)
        return (lighter + 0.05) / (darker + 0.05)
    }

    /// Returns `true` when `ratio` meets WCAG AA (`>= 4.5` normal, `>= 3.0` large text).
    public static func meetsAA(_ ratio: Double, largeText: Bool = false) -> Bool {
        guard ratio.isFinite else { return false }
        return ratio >= (largeText ? 3.0 : 4.5)
    }

    /// Returns `true` when `ratio` meets WCAG AAA (`>= 7.0` normal, `>= 4.5` large text).
    public static func meetsAAA(_ ratio: Double, largeText: Bool = false) -> Bool {
        guard ratio.isFinite else { return false }
        return ratio >= (largeText ? 4.5 : 7.0)
    }
}

/// Runs deterministic accessibility, traceability, and layout quality checks on a component snapshot.
public enum ElementAuditEngine {
    /// Evaluates an inspectable component snapshot and returns all applicable audit findings.
    public static func audit(
        snapshot: ComponentGeometrySnapshot,
        foreground: SRGBChannel? = nil,
        background: SRGBChannel? = nil,
        accessibilityLabel: String? = nil,
        badgeCount: Int = 0
    ) -> [ElementAuditFinding] {
        var findings: [ElementAuditFinding] = []
        let idPrefix = snapshot.descriptor.id

        // 1. WCAG Contrast Ratio
        if let foreground, let background {
            let ratio = ContrastMath.ratio(foreground: foreground, background: background)
            let formattedRatio = String(format: "%.2f:1", ratio)
            if ratio >= 4.5 {
                findings.append(
                    ElementAuditFinding(
                        id: "\(idPrefix).contrast",
                        rule: "WCAG Contrast",
                        severity: .pass,
                        message: "Meets WCAG AA contrast (\(formattedRatio))",
                        detail: formattedRatio
                    )
                )
            } else if ratio >= 3.0 {
                findings.append(
                    ElementAuditFinding(
                        id: "\(idPrefix).contrast",
                        rule: "WCAG Contrast",
                        severity: .warning,
                        message: "Large-text contrast only (\(formattedRatio))",
                        detail: "Needs at least 4.50:1 for standard body text"
                    )
                )
            } else {
                findings.append(
                    ElementAuditFinding(
                        id: "\(idPrefix).contrast",
                        rule: "WCAG Contrast",
                        severity: .fail,
                        message: "Fails WCAG contrast (\(formattedRatio))",
                        detail: "Contrast ratio below 3.00:1 minimum"
                    )
                )
            }
        }

        // 2. Accessibility Label
        let trimmedLabel = accessibilityLabel?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if !trimmedLabel.isEmpty {
            findings.append(
                ElementAuditFinding(
                    id: "\(idPrefix).accessibility-label",
                    rule: "Accessibility Label",
                    severity: .pass,
                    message: "Accessibility label present",
                    detail: trimmedLabel
                )
            )
        } else if snapshot.descriptor.kind == .control {
            findings.append(
                ElementAuditFinding(
                    id: "\(idPrefix).accessibility-label",
                    rule: "Accessibility Label",
                    severity: .warning,
                    message: "Control is missing an accessibility label",
                    detail: "Interactive controls should expose a clear label"
                )
            )
        }

        // 3. Badge Budget
        if badgeCount <= 2 {
            findings.append(
                ElementAuditFinding(
                    id: "\(idPrefix).badge-budget",
                    rule: "Badge Budget",
                    severity: .pass,
                    message: "Within 2-badge budget (\(badgeCount))",
                    detail: nil
                )
            )
        } else {
            findings.append(
                ElementAuditFinding(
                    id: "\(idPrefix).badge-budget",
                    rule: "Badge Budget",
                    severity: .fail,
                    message: "Exceeds 2-badge budget (\(badgeCount) badges)",
                    detail: "Limit each row or control group to at most 2 badges"
                )
            )
        }

        // 4. Source Location Traceability
        if let sourceLocation = snapshot.descriptor.sourceLocation {
            findings.append(
                ElementAuditFinding(
                    id: "\(idPrefix).source-location",
                    rule: "Source Traceability",
                    severity: .pass,
                    message: "Source location recorded",
                    detail: sourceLocation.displayString
                )
            )
        } else {
            findings.append(
                ElementAuditFinding(
                    id: "\(idPrefix).source-location",
                    rule: "Source Traceability",
                    severity: .warning,
                    message: "Missing source file location",
                    detail: "ComponentDescriptor was created without a source location"
                )
            )
        }

        // 5. Minimum Hit Target / Non-Zero Geometry
        if snapshot.descriptor.kind == .control {
            let width = snapshot.frame.width
            let height = snapshot.frame.height
            let hasUndersizedDimension = (width > 0 && width < 16) || (height > 0 && height < 16)
            if hasUndersizedDimension {
                findings.append(
                    ElementAuditFinding(
                        id: "\(idPrefix).hit-target",
                        rule: "Minimum Hit Target",
                        severity: .warning,
                        message: "Control dimension below 16pt minimum",
                        detail: "\(snapshot.widthInt)×\(snapshot.heightInt)pt"
                    )
                )
            } else if width >= 16 && height >= 16 {
                findings.append(
                    ElementAuditFinding(
                        id: "\(idPrefix).hit-target",
                        rule: "Minimum Hit Target",
                        severity: .pass,
                        message: "Control meets minimum hit target",
                        detail: "\(snapshot.widthInt)×\(snapshot.heightInt)pt"
                    )
                )
            }
        }

        return findings
    }
}

/// Structured component context payload suitable for attaching an inspected element to an assistant prompt.
public struct ElementContextPayload: Identifiable, Codable, Sendable, Equatable, Hashable {
    public let id: String
    public let componentID: String
    public let componentName: String
    public let atomicLevel: AtomicLevel
    public let sourceLocation: SourceLocation?
    public let width: Int
    public let height: Int
    public let parentChain: [String]
    public let properties: [ComponentProperty]
    public let failingAudits: [ElementAuditFinding]

    public init(
        id: String? = nil,
        componentID: String,
        componentName: String,
        atomicLevel: AtomicLevel,
        sourceLocation: SourceLocation? = nil,
        width: Int,
        height: Int,
        parentChain: [String] = [],
        properties: [ComponentProperty] = [],
        failingAudits: [ElementAuditFinding] = []
    ) {
        self.id = id ?? componentID
        self.componentID = componentID
        self.componentName = componentName
        self.atomicLevel = atomicLevel
        self.sourceLocation = sourceLocation
        self.width = width
        self.height = height
        self.parentChain = parentChain
        self.properties = properties
        self.failingAudits = failingAudits
    }

    /// Concise structured markdown snippet for assistant context.
    public var promptSummary: String {
        var lines: [String] = [
            "### Element: \(componentName) (`\(componentID)`)",
            "- **Layer:** \(atomicLevel.displayName)",
            "- **Size:** \(width)×\(height)pt"
        ]
        if let sourceLocation {
            lines.append("- **Source:** `\(sourceLocation.displayString)`")
        }
        if !parentChain.isEmpty {
            lines.append("- **Parents:** `\(parentChain.joined(separator: " > "))`")
        }
        if !properties.isEmpty {
            let formattedProperties = properties
                .map { "`\($0.name)=\($0.value)`" }
                .joined(separator: ", ")
            lines.append("- **Properties:** \(formattedProperties)")
        }
        if !failingAudits.isEmpty {
            lines.append("- **Audit Issues:**")
            for finding in failingAudits {
                let tag = finding.severity.rawValue.uppercased()
                if let detail = finding.detail, !detail.isEmpty {
                    lines.append("  - [\(tag)] \(finding.rule): \(finding.message) (\(detail))")
                } else {
                    lines.append("  - [\(tag)] \(finding.rule): \(finding.message)")
                }
            }
        }
        return lines.joined(separator: "\n")
    }
}
