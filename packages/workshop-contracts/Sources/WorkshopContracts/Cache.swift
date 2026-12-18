import Foundation

/// Read-only cache metadata.
public enum CacheStorage {
    public static let contract = "ade/cache-store@0.1"
    public enum Failure: Error, Equatable { case invalid, denied, stale, tooLarge, incompatible }
    public struct Snapshot<Value: Codable & Sendable>: Codable, Sendable {
        public let updated: Date
        public let value: Value
        public init(updated: Date, value: Value) { self.updated = updated; self.value = value }
    }
}

/// Inject one bound capability per declared result. Callers never supply paths, partitions or owner IDs.
@MainActor public protocol CachedResultSPI<Value>: AnyObject {
    associatedtype Value: Codable & Sendable
    func latest() throws -> CacheStorage.Snapshot<Value>?
}

public enum PublishedData {
    public static let contract = "ade/published-data@0.1"
    public enum Appearance: String, Codable, CaseIterable, Sendable { case light, dark }
    public struct Icon: Codable, Sendable, Equatable {
        public let mimeType, base64, sha256: String
        public let fallback: Bool
    }
    public struct Artwork: Codable, Sendable, Equatable {
        public let icons: [String:Icon]
        public init(icons: [String:Icon]) { self.icons = icons }
    }
    public enum Failure: Error, Equatable { case unavailable, throttled }
}

/// Read capability with an owner-mediated refresh. No storage or producer authority.
@MainActor public protocol PublishedResultSPI<Value>: CachedResultSPI {
    func requestRefresh() async throws -> CacheStorage.Snapshot<Value>
}

@MainActor public protocol PluginDataSPI: AnyObject {
    func harnessIcons(_ appearance: PublishedData.Appearance) throws -> any PublishedResultSPI<PublishedData.Artwork>
}
