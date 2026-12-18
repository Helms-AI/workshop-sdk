import Foundation

/// A tag is identified by its complete path. Selecting the path includes its entire subtree.
public struct TagPath: Hashable, Comparable, Sendable, Identifiable {
    public let segments: [String]
    public var id: String { segments.joined(separator:" > ") }
    public var ancestors: [String] {
        segments.indices.map { segments[...$0].joined(separator:" > ") }
    }
    private static func normalizeSegment(_ part: Substring) -> String {
        var bytes: [UInt8] = []
        bytes.reserveCapacity(part.utf8.count)
        var previousWasLowerOrDigit = false
        var pendingDash = false
        for scalar in String(part).decomposedStringWithCompatibilityMapping.unicodeScalars {
            switch scalar.properties.generalCategory {
            case .nonspacingMark, .spacingMark, .enclosingMark:
                continue
            default:
                break
            }
            let value = scalar.value
            if value >= 0x41 && value <= 0x5A {
                if (previousWasLowerOrDigit || pendingDash) && !bytes.isEmpty {
                    bytes.append(0x2D)
                }
                bytes.append(UInt8(value + 32))
                previousWasLowerOrDigit = false
                pendingDash = false
            } else if (value >= 0x61 && value <= 0x7A) || (value >= 0x30 && value <= 0x39) {
                if pendingDash && !bytes.isEmpty {
                    bytes.append(0x2D)
                }
                bytes.append(UInt8(value))
                previousWasLowerOrDigit = true
                pendingDash = false
            } else {
                pendingDash = true
                previousWasLowerOrDigit = false
            }
        }
        return String(decoding: bytes, as: UTF8.self)
    }

    public init?(_ raw: String) {
        guard raw.utf8.count <= 512 else { return nil }
        let rawParts = raw.split(separator:">",omittingEmptySubsequences:false)
        guard !rawParts.isEmpty, rawParts.count <= 16 else { return nil }
        let parts = rawParts.map(Self.normalizeSegment)
        guard parts.allSatisfy({ (1...64).contains($0.count) }) else { return nil }
        segments = parts
    }
    public func includes(_ other: Self) -> Bool { other.segments.starts(with:segments) }

    public static func < (lhs: Self, rhs: Self) -> Bool {
        lhs.segments.lexicographicallyPrecedes(rhs.segments)
    }
}
