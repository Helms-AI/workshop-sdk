import Foundation
import Testing

@testable import WorkshopManifest

@Suite struct DeclarationTests {
    @Test(arguments: [
        "/absolute", "../outside", "./bundle", "a//b", "a/", "C:/path", "a\\b", "a%2Fb", "a/../b", "a/./b", "a/\n",
        "", "space name", "a/…", "root/.git/key", "a.",
    ])
    func rejectsAmbiguousPaths(path: String) {
        #expect(!DeclarationRules.isSafePath(path))
    }

    @Test func preservesRelativeBundlePaths() {
        #expect(DeclarationRules.isSafePath("Resources/notes_v1-2.json"))
    }
}

extension DeclarationTests {
    private func fixture(_ name: String = "valid") throws -> String {
        let url = try #require(
            Bundle.module.url(forResource: name, withExtension: "json", subdirectory: "Fixtures"))
        return try String(contentsOf: url, encoding: .utf8)
    }

    private func decode(_ text: String) throws -> PluginDeclaration {
        try ManifestJSON.decode(PluginDeclaration.self, from: Data(text.utf8))
    }

    @Test func verifiesConsumerOnlyRelease() throws {
        let plugin = try decode(fixture())
        try plugin.validate()
        #expect(plugin.discovery.offers.isEmpty)
        #expect(plugin.discovery.consumers.count == 1)
        #expect(plugin.contributions.slots.last?.parentID == "example.notes.list")
        let encoded = try ManifestJSON.encode(plugin)
        #expect(try ManifestJSON.decode(PluginDeclaration.self, from: encoded) == plugin)
    }

    @Test(arguments: [
        (#"workshop-plugin@2"#, #"workshop-plugin@1"#),
        (#"workshop-plugin@2"#, #"workshop-plugin@3"#),
        (#"publisher-example"#, #"*"#),
        (#"org-example"#, #"org..one"#),
        (#""id": "example.notes""#, #""id": "notes""#),
        (#"Notes"#, #" "#),
        (#"MIT"#, #""#),
        (#"1.2.3"#, #"latest"#),
        (#"stable"#, #"beta/dev"#),
        (#"https://"#, #"http://"#),
        (#"github.com"#, #"user:secret@github.com"#),
        (#"github.com"#, #"#github.com"#),
        (#"example/notes"#, #"example/../other"#),
        (#"example/notes"#, #"example/%2e%2e/other"#),
        (#"example/notes"#, #"example/notes?x=1"#),
        (#"example/notes"#, #"example/notes#dev"#),
        (#"0123456789abcdef0123456789abcdef01234567"#, #"main"#),
        (#">=0.1.0"#, #"*"#),
        (#""0.8.0""#, #""0.x""#),
        (#""abiEpoch": 1"#, #""abiEpoch": 0"#),
        (#"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"#, #"sdk-v1"#),
        (#"["macOS"]"#, #"[]"#),
        (#"["macOS"]"#, #"["macOS", "macOS"]"#),
        (#"["macOS"]"#, #"["*"]"#),
        (#""x86_64""#, #""arm64""#),
        (#""arm64""#, #""*""#),
        (#""pluginID": "example.notes""#, #""pluginID": "other.notes""#),
        (#"example.notes.detail"#, #"example.notes.stage"#),
        (#"example.notes.list"#, #"examples.notes.list"#),
        (#""parentID": "example.notes.stage""#, #""parentID": "example.notes.detail""#),
        (#""parentID": "example.notes.list""#, #""parentID": "example.notes.missing""#),
        (#"note.text"#, #""#),
        (#""shortcutKey": "n""#, #""shortcutKey": "no""#),
        (#""actionID": "example.notes.open""#, #""actionID": "example.notes.missing""#),
        (#"/notes", "pluginID"#, #"/Notes", "pluginID"#),
        (#"Open notes"#, #" "#),
        (#"Wrap lines"#, #" "#),
        (#"Open project notes"#, #" "#),
        (#"command+shift+n"#, #"command+command+n"#),
        (#"command+shift+n"#, #"cmd"#),
        (#"Themes/paper.json"#, #"../theme.json"#),
        (#"Schemas/preferences.json"#, #"themes/PAPER.JSON"#),
        (#"Schemas/preferences.json"#, #"./schema"#),
        (#""version": 1,"#, #""version": 0,"#),
        (#""memoryMiB": 64"#, #""memoryMiB": -1"#),
        (#""timeoutSeconds": 30"#, #""timeoutSeconds": 0"#),
        (#""maxProcesses": 1"#, #""maxProcesses": -1"#),
        (#""operation": "read""#, #""operation": "*""#),
        (#"Display notes for this project."#, #""#),
        (#""permissionID": "example.notes.read""#, #""permissionID": "example.notes.missing""#),
        (#"Display project notes."#, #" "#),
    ])
    func rejectsInvalidDeclaration(_ original: String, _ invalid: String) throws {
        let source = try fixture()
        let replacement = source.replacingOccurrences(of: original, with: invalid)
        try #require(replacement != source)
        let plugin = try decode(replacement)
        #expect(throws: DeclarationError.self) { try plugin.validate() }
    }

    @Test(arguments: [
        (#""channel": "stable","#, ""),
        (#""onDisable": "retain""#, #""onDisable": "grant""#),
        (#""scope": "project""#, #""scope": "everyone""#),
    ])
    func rejectsIncompleteOrInvalidWireShape(_ original: String, _ invalid: String) throws {
        let source = try fixture()
        let replacement = source.replacingOccurrences(of: original, with: invalid)
        try #require(replacement != source)
        #expect(throws: DecodingError.self) { try decode(replacement) }
    }

    @Test(arguments: [
        (#""kind": "toggle""#, #""kind": "toggle", "required": "unknown""#),
        (#""license": "MIT""#, #""license": "MIT", "tier": "system""#),
    ])
    func rejectsUnknownFieldsAtEveryLevel(_ original: String, _ invalid: String) throws {
        let source = try fixture()
        let replacement = source.replacingOccurrences(of: original, with: invalid)
        try #require(replacement != source)
        #expect(throws: ManifestJSON.Failure.unsupported) { try decode(replacement) }
    }

    @Test func explicitlyMigratesWithExactProvenance() throws {
        let plugin = try decode(fixture())
        let legacy = Data(try fixture("legacy").utf8)
        #expect(try PluginDeclaration.migrate(from: legacy, supplement: plugin) == plugin)
        #expect(throws: DecodingError.self) { try ManifestJSON.decode(PluginDeclaration.self, from: legacy) }
    }

    @Test(arguments: [
        ("workshop-plugin@1", "workshop-plugin@3"), ("1.2.3", "1.2.4"), ("0.8.0", "0.8.1"),
        ("0.1.0", "0.1.1"), ("^0.2.0", "^0.2.1"), ("false", "true"), ("note.text", "plus"),
        ("Connect a notes provider", "Connect another provider"), ("/notes", "/changed"),
        ("aaaaaaaa", "untrusted"),
    ])
    func migrationRejectsRewrittenHistory(_ original: String, _ replacement: String) throws {
        let plugin = try decode(fixture())
        let source = try fixture("legacy")
        let changed = source.replacingOccurrences(of: original, with: replacement)
        try #require(source != changed)
        #expect(throws: DeclarationError.migrationConflict) {
            try PluginDeclaration.migrate(from: Data(changed.utf8), supplement: plugin)
        }
    }
}

extension DeclarationTests {
    @Test func authorsCompleteConsumerReleaseUsingPublicInitializers() throws {
        let plugin = PluginDeclaration(
            id: "example.notes", publisherID: "publisher-example", organizationID: "org-example",
            name: "Notes", summary: "Review notes for the current project.", version: "1.2.3",
            channel: "stable", license: "MIT", repositoryURL: "https://github.com/example/notes",
            sourceRevision: "0123456789abcdef0123456789abcdef01234567", workshopRange: ">=0.1.0",
            sdk: SDKRelease(version: "0.8.0", abiEpoch: 1, interfaceSHA256: String(repeating: "a", count: 64)),
            platforms: ["macOS"], architectures: ["arm64", "x86_64"],
            discovery: Discovery(consumers: [
                .init(
                    contract: "example@0.2", contractRange: "^0.2.0", operations: ["list"],
                    requiredFeatures: [], cardinality: .singleton, required: false, fallback: .disabled,
                    failure: .failClosed, degradedHint: "Connect a notes provider to list notes."
                )
            ]),
            contributions: Contributions(
                stages: [
                    Stage(
                        id: "example.notes.stage", pluginID: "example.notes", title: "Notes",
                        iconSystemName: "note.text", breadcrumbLabel: "Notes", shortcutKey: "n"
                    )
                ],
                slots: [
                    Slot(id: "example.notes.list", parentID: "example.notes.stage"),
                    Slot(id: "example.notes.detail", parentID: "example.notes.list"),
                ],
                actions: [Action(id: "example.notes.open", title: "Open notes")],
                menus: [Menu(id: "example.notes.menu", title: "Notes", actionID: "example.notes.open")],
                settings: [Setting(id: "example.notes.wrap", title: "Wrap lines", kind: .toggle)],
                slashCommands: [
                    SlashCommand(
                        command: "/notes", pluginID: "example.notes", summary: "Open project notes",
                        actionID: "example.notes.open"
                    )
                ],
                shortcuts: [
                    Shortcut(id: "example.notes.shortcut", keys: "command+shift+n", actionID: "example.notes.open")
                ],
                themes: [Theme(id: "example.notes.paper", path: "Themes/paper.json")]
            ),
            storage: [
                StorageSchema(
                    id: "example.notes.preferences", version: 1, scope: .project,
                    schemaPath: "Schemas/preferences.json"
                )
            ],
            resources: ResourceBudget(memoryMiB: 64, maxProcesses: 1, timeoutSeconds: 30),
            permissions: [
                PermissionRequest(
                    id: "example.notes.read", operation: "read", scope: .project,
                    reason: "Display notes for this project."
                )
            ],
            dataUse: [
                DataUse(
                    category: .projectContent, purpose: "Display project notes.", retention: .session,
                    permissionID: "example.notes.read"
                )
            ],
            lifecycle: Lifecycle(
                onDisable: .retain, onUninstall: .confirmPurge, onUpdate: .migrate, rollback: .restoreSnapshot
            )
        )
        try plugin.validate()
        #expect(try plugin == decode(fixture()))
    }

    @Test func migrationPreservesProviderIdentityAndEntrypoint() throws {
        let provider = try decode(fixture("provider"))
        let consumer = try fixture("legacy")
        let start = try #require(consumer.range(of: #""providedContracts""#))
        let end = try #require(consumer.range(of: #""stages""#))
        let offer = """
            "providedContracts": [{"contract":"example@0.2","version":"0.2.4","entrypoint":"bin/notes"}],
            "consumedContracts": [],
            """
        let source = consumer.replacingCharacters(in: start.lowerBound..<end.lowerBound, with: offer)
        #expect(try PluginDeclaration.migrate(from: Data(source.utf8), supplement: provider) == provider)
        let changed = source.replacingOccurrences(of: "bin/notes", with: "bin/other")
        #expect(throws: DeclarationError.migrationConflict) {
            try PluginDeclaration.migrate(from: Data(changed.utf8), supplement: provider)
        }
        let alias = try decode(
            fixture("provider").replacingOccurrences(of: "bin/notes", with: "Themes/paper.json"))
        #expect(throws: DeclarationError.invalidPath) { try alias.validate() }
    }

    @Test func deniesConflictingBindingsRegardlessOfModifierOrder() throws {
        let fixture = try fixture()
        let second =
            #""shortcuts": [{"id":"example.notes.extra","keys":"shift+command+n","actionID":"example.notes.open"},"#
        let plugin = try decode(fixture.replacingOccurrences(of: #""shortcuts": ["#, with: second))
        #expect(throws: DeclarationError.invalidShortcut) { try plugin.validate() }
    }

    @Test func rejectsDuplicateSlashCommands() throws {
        let fixture = try fixture()
        let second =
            #""slashCommands": [{"command":"/notes","pluginID":"example.notes","summary":"Other","actionID":"example.notes.open"},"#
        let plugin = try decode(fixture.replacingOccurrences(of: #""slashCommands": ["#, with: second))
        #expect(throws: DeclarationError.invalidCommand) { try plugin.validate() }
    }

    @Test func strictMigrationRejectsUnknownLegacyFieldsAndInvalidSupplements() throws {
        let supplement = try decode(fixture())
        let legacy = try fixture("legacy")
        let modified = legacy.replacingOccurrences(
            of: #""sdkAbiEpoch": 1"#, with: #""sdkAbiEpoch": 1, "trust": true"#)
        #expect(throws: ManifestJSON.Failure.unsupported) {
            try PluginDeclaration.migrate(from: Data(modified.utf8), supplement: supplement)
        }
        let invalid = try decode(fixture().replacingOccurrences(of: "org-example", with: "*"))
        #expect(throws: DeclarationError.invalidIdentity) {
            try PluginDeclaration.migrate(from: Data(legacy.utf8), supplement: invalid)
        }
    }
}

extension DeclarationTests {
    @Test func migratesIdentifiersWithoutCaseFolding() throws {
        let legacy = try fixture("legacy").replacingOccurrences(of: "example.notes", with: "Example.Notes")
        let supplement = try decode(fixture().replacingOccurrences(of: "example.notes", with: "Example.Notes"))
        let migrated = try PluginDeclaration.migrate(from: Data(legacy.utf8), supplement: supplement)
        #expect(migrated.id == "Example.Notes")
        #expect(migrated.contributions.slots.first?.parentID == "Example.Notes.stage")
    }

    @Test(arguments: ["NUL", "bin/aux.json", "Themes/PrN", "Schemas/CON", "LPT4/other", "COM1.ext"])
    func rejectsDeviceAliases(_ name: String) {
        #expect(!DeclarationRules.isSafePath(name))
    }

    @Test(arguments: ["Themes", "themes/paper.json/next"])
    func rejectsFileDirectoryAliases(_ name: String) throws {
        let plugin = try decode(fixture().replacingOccurrences(of: "Schemas/preferences.json", with: name))
        #expect(throws: DeclarationError.invalidPath) { try plugin.validate() }
    }

    @Test func rejectsProviderClaimingAnActionID() throws {
        let plugin = try decode(
            fixture("provider").replacingOccurrences(of: #""fixture""#, with: #""example.notes.open""#))
        #expect(throws: DeclarationError.ambiguousOwnership) { try plugin.validate() }
    }
}

extension DeclarationTests {
    @Test func slotsMayPrecedeParentsAndShortcutHintsMayBeAbsent() throws {
        let text = try fixture()
            .replacingOccurrences(of: #", "shortcutKey": "n""#, with: "")
            .replacingOccurrences(
                of: #""parentID": "example.notes.list""#, with: #""parentID": "example.notes.stage""#
            )
            .replacingOccurrences(
                of: #""id": "example.notes.list", "parentID": "example.notes.stage""#,
                with: #""id": "example.notes.list", "parentID": "example.notes.detail""#)
        let plugin = try decode(text)
        try plugin.validate()
        #expect(plugin.contributions.stages.first?.shortcutKey == nil)
        #expect(plugin.contributions.slots.first?.parentID == "example.notes.detail")
    }

    @Test func sharingTheSameExecutableRequiresExactSpelling() throws {
        let source = try fixture("provider")
        let offer = """
            "offers": [{"contract":"other@1","contractVersion":"1.0.0",
                        "schemaDigest":"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa",
                        "id":"other","operations":["run"],"features":[],"transport":"exec","entrypoint":"bin/notes"},
            """
        let plugin = try decode(source.replacingOccurrences(of: #""offers": ["#, with: offer))
        try plugin.validate()
        #expect(plugin.discovery.offers.count == 2)
        let alias = offer.replacingOccurrences(of: "bin/notes", with: "BIN/notes")
        let changed = try decode(source.replacingOccurrences(of: #""offers": ["#, with: alias))
        #expect(throws: DeclarationError.invalidPath) { try changed.validate() }
    }
}

extension DeclarationTests {
    private func declaring(notices path: String) throws -> PluginDeclaration {
        try decode(fixture().replacingOccurrences(
            of: #""license": "MIT","#, with: #""license": "MIT", "thirdPartyNotices": "\#(path)","#))
    }

    @Test func listsTheThirdPartyNotices() throws {
        let plugin = try declaring(notices: "THIRD_PARTY_NOTICES")
        try plugin.validate()
        #expect(plugin.thirdPartyNotices == "THIRD_PARTY_NOTICES")
        let encoded = try ManifestJSON.encode(plugin)
        #expect(try ManifestJSON.decode(PluginDeclaration.self, from: encoded) == plugin)
    }

    @Test func releasesWithoutNoticesKeepTheirBytes() throws {
        let plugin = try decode(fixture())
        #expect(plugin.thirdPartyNotices == nil)
        #expect(!String(decoding: try ManifestJSON.encode(plugin), as: UTF8.self).contains("thirdPartyNotices"))
    }

    @Test(arguments: ["", "NOTICE", "third_party_notices", "legal/THIRD_PARTY_NOTICES", "../THIRD_PARTY_NOTICES"])
    func rejectsNoticesOutsideTheArchiveRoot(_ path: String) throws {
        let plugin = try declaring(notices: path)
        #expect(throws: DeclarationError.invalidPath) { try plugin.validate() }
    }

    @Test func noticesNeverShareAPathWithAnotherMember() throws {
        let source = try fixture().replacingOccurrences(
            of: #""license": "MIT","#, with: #""license": "MIT", "thirdPartyNotices": "THIRD_PARTY_NOTICES","#)
        for path in ["third_party_notices", "THIRD_PARTY_NOTICES/schema.json"] {
            let plugin = try decode(source.replacingOccurrences(of: "Schemas/preferences.json", with: path))
            #expect(throws: DeclarationError.invalidPath) { try plugin.validate() }
        }
    }
}

extension DeclarationTests {
    private func declaring(guide path: String) throws -> PluginDeclaration {
        try decode(fixture().replacingOccurrences(
            of: #""license": "MIT","#, with: #""license": "MIT", "assistantGuide": "\#(path)","#))
    }

    @Test func listsTheAssistantGuide() throws {
        let plugin = try declaring(guide: "ASSISTANT_GUIDE.md")
        try plugin.validate()
        #expect(plugin.assistantGuide == "ASSISTANT_GUIDE.md")
        let encoded = try ManifestJSON.encode(plugin)
        #expect(try ManifestJSON.decode(PluginDeclaration.self, from: encoded) == plugin)
    }

    @Test func releasesWithoutAGuideKeepTheirBytes() throws {
        let plugin = try decode(fixture())
        #expect(plugin.assistantGuide == nil)
        #expect(!String(decoding: try ManifestJSON.encode(plugin), as: UTF8.self).contains("assistantGuide"))
    }

    @Test(arguments: ["", "GUIDE.md", "assistant_guide.md", "docs/ASSISTANT_GUIDE.md", "../ASSISTANT_GUIDE.md"])
    func rejectsAGuideOutsideTheArchiveRoot(_ path: String) throws {
        let plugin = try declaring(guide: path)
        #expect(throws: DeclarationError.invalidPath) { try plugin.validate() }
    }

    @Test func theGuideNeverSharesAPathWithAnotherMember() throws {
        let source = try fixture().replacingOccurrences(
            of: #""license": "MIT","#, with: #""license": "MIT", "assistantGuide": "ASSISTANT_GUIDE.md","#)
        for path in ["assistant_guide.md", "ASSISTANT_GUIDE.md/schema.json"] {
            let plugin = try decode(source.replacingOccurrences(of: "Schemas/preferences.json", with: path))
            #expect(throws: DeclarationError.invalidPath) { try plugin.validate() }
        }
    }

    @Test func readsOnlyABoundedPlainTextGuide() throws {
        #expect(try PluginDeclaration.readAssistantGuide(Data("# Setup\n\n\tAsk first.\n".utf8)) == "# Setup\n\n\tAsk first.\n")
        #expect(try PluginDeclaration.readAssistantGuide(Data(repeating: 0x61, count: 16 * 1024)).utf8.count == 16 * 1024)
        let refused = [Data(), Data(" \n".utf8), Data([0xFF, 0xFE]), Data("a\u{0}b".utf8), Data("a\rb".utf8),
                       Data("a\u{202E}b".utf8), Data(repeating: 0x61, count: 16 * 1024 + 1)]
        for data in refused {
            #expect(throws: DeclarationError.invalidResource) { try PluginDeclaration.readAssistantGuide(data) }
        }
    }
}
