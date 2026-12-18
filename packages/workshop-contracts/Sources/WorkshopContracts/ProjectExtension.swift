import Foundation

/// Display-only plugin package. A host must independently bind each allowed command.
public struct ProjectExtension: Codable, Equatable, Sendable, Identifiable {
    public static let contractID = "ade/project-extension@0.1"
    public enum Mode: String, Codable, Sendable { case off, additional, activity }
    public enum Access: String, Codable, Sendable, CaseIterable { case reviewMetadata, linkedDiff }
    public struct Manifest: Codable, Equatable, Sendable {
        public let name: String
        public let provider: ProviderDescriptor
        public let panel: String
        public let menu: MenuContribution
        public let access: [Access]
        public let files: [String]
        public init(name: String, provider: ProviderDescriptor, panel: String, menu: MenuContribution, access: [Access], files: [String]) {
            self.name = name
            self.provider = provider
            self.panel = panel
            self.menu = menu
            self.access = access
            self.files = files
        }
    }

    public let contract: String
    public let project: String
    public let manifest: Manifest
    public let mode: Mode
    public let revision: Int
    public var id: String { manifest.provider.id }
    public init(project: String, manifest: Manifest, mode: Mode, revision: Int) {
        contract = Self.contractID
        self.project = project
        self.manifest = manifest
        self.mode = mode
        self.revision = revision
    }

    public var valid: Bool {
        let provider = manifest.provider
        let version = provider.version.split(separator:".",omittingEmptySubsequences:false)
        let menu = manifest.menu
        return contract == Self.contractID && revision >= 0 && AssistantCommands.identifier(project) &&
            AssistantCommands.identifier(id) && Self.label(manifest.name) && provider.spiVersion == "0.2" &&
            provider.transport == "injected" && provider.contract == MenuRegistry<String>.contract &&
            version.count == 3 && version.allSatisfy { !$0.isEmpty && $0.utf8.count <= 6 && $0.utf8.allSatisfy { (48...57).contains($0) } } &&
            provider.features == ["contribute"] && manifest.panel == "ade/panel@0.1" &&
            menu.slot == .team && menu.id == id + "." + menu.command && AssistantCommands.identifier(menu.command) &&
            Self.label(menu.title) && Set(manifest.access).count == manifest.access.count &&
            (1...8).contains(manifest.files.count) && Set(manifest.files).count == manifest.files.count &&
            manifest.files.allSatisfy { file in
                file.utf8.count <= 64 && file.range(of:"^[A-Za-z][A-Za-z0-9_-]*[.](swift|json)$",options:.regularExpression) != nil &&
                Self.label(file)
            }
    }
    private static func label(_ text: String) -> Bool {
        !text.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty && text.count <= 60 &&
            text.rangeOfCharacter(from:.controlCharacters) == nil
    }
}
