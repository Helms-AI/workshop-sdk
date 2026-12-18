import Foundation

/// One choice in a segmented control.
public struct SegmentOption<Value: Hashable & Sendable>: Identifiable, Sendable, Equatable {
    public var id: Value { value }
    public let value: Value
    public let label: String
    /// Optional count badge associated with the choice.
    public let count: Int?

    public init(_ value: Value, label: String, count: Int? = nil) {
        self.value = value
        self.label = label
        self.count = count
    }
}

/// Why a set of segment options was refused.
public enum SegmentOptionsError: Error, Sendable, Equatable {
    /// A segmented control holds two to five choices. Use a menu for more.
    case count(Int)
    /// Two options share a value.
    case duplicateValue
}

/// Two to five distinct options, validated once.
public struct SegmentOptions<Value: Hashable & Sendable>: Sendable, Equatable {
    public static var allowedCount: ClosedRange<Int> { 2...5 }
    public let options: [SegmentOption<Value>]

    public init(_ options: [SegmentOption<Value>]) throws(SegmentOptionsError) {
        guard Self.allowedCount.contains(options.count) else {
            throw .count(options.count)
        }
        guard Set(options.map(\.value)).count == options.count else {
            throw .duplicateValue
        }
        self.options = options
    }

    /// Returns validated options or `nil` when count or uniqueness checks fail.
    public static func validated(_ options: [SegmentOption<Value>]) -> SegmentOptions<Value>? {
        try? SegmentOptions(options)
    }
}
