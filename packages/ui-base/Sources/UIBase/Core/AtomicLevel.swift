import Foundation

/// Atomic Design hierarchy level for a UI component or extension slot.
public enum AtomicLevel: String, Codable, Sendable, CaseIterable, Equatable, Hashable, Identifiable {
    case page
    case template
    case organism
    case molecule
    case atom
    case slot

    public var id: String { rawValue }

    /// Human-readable display name for inspector UI and accessibility labels.
    public var displayName: String {
        switch self {
        case .page: "Page"
        case .template: "Template"
        case .organism: "Organism"
        case .molecule: "Molecule"
        case .atom: "Atom"
        case .slot: "Slot"
        }
    }

    /// Compact uppercase tag label for inspector badges.
    public var shortLabel: String {
        switch self {
        case .page: "PAGE"
        case .template: "TMPL"
        case .organism: "ORG"
        case .molecule: "MOL"
        case .atom: "ATOM"
        case .slot: "SLOT"
        }
    }

    /// Default overlay stacking tier so finer-grained components and slots sit above enclosing layouts.
    public var defaultZTier: Int {
        switch self {
        case .slot: 3
        case .atom: 2
        case .molecule: 2
        case .organism: 1
        case .template: 0
        case .page: 0
        }
    }
}
