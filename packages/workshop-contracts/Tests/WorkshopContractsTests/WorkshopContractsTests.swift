import Foundation
import Testing
import WorkshopContracts
import WorkshopTheme

private struct StubTypographyProvider: TypographyProvider {
    let providerID: String
    let priority: Int
    let tokens: ADETypographyTokens

    func currentTokens() async -> ADETypographyTokens {
        tokens
    }

    func updateTokens(_ tokens: ADETypographyTokens) async {}

    func resetToDefaults() async -> ADETypographyTokens {
        .helmsDefault
    }
}

@Suite("WorkshopContracts")
struct WorkshopContractsTests {
    // MARK: - PluginPanel

    @Test("PluginPanel infers lowest contract version and validates events and slots")
    func pluginPanelContractLevelsAndValidation() throws {
        let v1Panel = PluginPanel(
            revision: 1,
            root: .init(
                "root",
                .column,
                children: [
                    .init("title", .label("Status", .primary)),
                    .init("refresh", .button("Refresh")),
                    .init("detail-slot", .slot),
                ]
            )
        )
        #expect(v1Panel.contract == PluginPanel.contractID)
        #expect(v1Panel.contract == "ade/panel@0.1")
        #expect(v1Panel.valid)
        #expect(v1Panel.offers(slot: "detail-slot"))
        #expect(!v1Panel.offers(slot: "missing-slot"))
        #expect(v1Panel.accepts(.init(control: "refresh", revision: 1, input: .press)))
        #expect(!v1Panel.accepts(.init(control: "refresh", revision: 2, input: .press)))

        let v2Panel = PluginPanel(
            revision: 2,
            root: .init(
                "root",
                .column,
                children: [
                    .init("health", .light(.ok, "Healthy")),
                    .init("danger-action", .confirm("Delete", question: "Delete item?", verb: "Delete")),
                ]
            )
        )
        #expect(v2Panel.contract == PluginPanel.currentID)
        #expect(v2Panel.contract == "ade/panel@0.2")
        #expect(v2Panel.valid)
        #expect(v2Panel.accepts(.init(control: "danger-action", revision: 2, input: .press)))

        let personOption = PluginPanel.Option(
            id: "alice",
            label: "Alice",
            status: .init(.live, "Online"),
            card: .init(handle: "@alice", contacts: [.message])
        )
        let v3Panel = PluginPanel(
            revision: 3,
            root: .init(
                "root",
                .column,
                children: [
                    .init(
                        "find",
                        .search(prompt: "Find teammate", query: "ali", options: [personOption], action: "Select")
                    ),
                    .init("owner", .person(personOption)),
                ]
            )
        )
        #expect(v3Panel.contract == PluginPanel.latestID)
        #expect(v3Panel.contract == "ade/panel@0.3")
        #expect(v3Panel.valid)
        #expect(v3Panel.accepts(.init(control: "find", revision: 3, input: .choose("alice"))))
        #expect(v3Panel.accepts(.init(control: "find", revision: 3, input: .query("bob"))))
        #expect(
            v3Panel.accepts(
                .init(
                    control: "owner",
                    revision: 3,
                    input: .contact(option: "alice", kind: .message, subject: "Hello", body: "Line 1\nLine 2")
                )
            )
        )
        #expect(!PluginPanel.acceptsQuery(String(repeating: "a", count: PluginPanel.queryLimit + 1)))
        #expect(!PluginPanel.acceptsContact(subject: "   ", body: "Body"))

        let encoded = try JSONEncoder().encode(v3Panel)
        let decoded = try JSONDecoder().decode(PluginPanel.self, from: encoded)
        #expect(decoded == v3Panel)
    }

    // MARK: - TagPath

    @Test("TagPath normalizes segments, checks subtree inclusion, and rejects invalid paths")
    func tagPathNormalizationAndHierarchy() {
        let parent = TagPath("Helms AI > PlatformTools")
        let child = TagPath("helms-ai > platform-tools > Café Core")
        let sibling = TagPath("helms-ai > platform-tools-extra")

        #expect(parent?.segments == ["helms-ai", "platform-tools"])
        #expect(parent?.id == "helms-ai > platform-tools")
        #expect(child?.segments == ["helms-ai", "platform-tools", "cafe-core"])
        #expect(child?.ancestors == [
            "helms-ai",
            "helms-ai > platform-tools",
            "helms-ai > platform-tools > cafe-core",
        ])

        if let parent, let child, let sibling {
            #expect(parent.includes(child))
            #expect(!parent.includes(sibling))
            #expect(!child.includes(parent))
            #expect(parent < child)
        } else {
            Issue.record("Expected valid TagPath instances")
        }

        #expect(TagPath("") == nil)
        #expect(TagPath("a > ") == nil)
        #expect(TagPath(Array(repeating: "seg", count: 17).joined(separator: " > ")) == nil)
        #expect(TagPath(String(repeating: "a", count: 513)) == nil)
    }

    // MARK: - ExtensionPoint

    @Test("ExtensionPoint validates contract/operation identifiers and PluginReply encodes cleanly")
    func extensionPointValidation() throws {
        let validPoint = ExtensionPoint<String, Int>(
            contract: "ade/panel@0.3",
            operation: "render",
            audience: [.system, .firstParty]
        )
        #expect(validPoint.valid)

        let invalidLeadingZero = ExtensionPoint<String, Int>(
            contract: "ade/panel@01.0",
            operation: "render"
        )
        #expect(!invalidLeadingZero.valid)

        let invalidContract = ExtensionPoint<String, Int>(
            contract: "ade/panel",
            operation: "render"
        )
        #expect(!invalidContract.valid)

        let invalidOperation = ExtensionPoint<String, Int>(
            contract: "ade/panel@1.0",
            operation: "bad op!"
        )
        #expect(!invalidOperation.valid)

        let reply = PluginReply(id: "req-1", value: "ok")
        let data = try JSONEncoder().encode(reply)
        let decoded = try JSONDecoder().decode(PluginReply<String>.self, from: data)
        #expect(decoded.id == "req-1")
        #expect(decoded.value == "ok")
    }

    // MARK: - DebugInspectorContract

    @Test("DebugInspectorContract preserves wire IDs and provider backing mapping")
    func debugInspectorContractMetadata() {
        #expect(DebugInspectorContract.contractID == "ade/debug-inspector@0.1")
        #expect(DebugInspectorContract.modeContractID == "ade/debug-inspector-mode@0.1")

        #expect(ProviderBacking.live.implementationState == .live)
        #expect(ProviderBacking.fixture.implementationState == .fixture)
        #expect(ProviderBacking.unimplemented.implementationState == .unimplemented)

        #expect(DebugDeveloperLevel.external.badge == "EXT DEV")
        #expect(DebugDeveloperLevel.internalDeveloper.badge == "INT DEV")
        #expect(DebugDeveloperLevel.system.badge == "SYS DEV")

        let seam = DebugSeamDescriptor(
            contract: DebugInspectorContract.contractID,
            operation: "inspect",
            publicContract: true,
            spiVersion: "0.1",
            audience: [.system]
        )
        #expect(seam.contract == "ade/debug-inspector@0.1")
        #expect(seam.publicContract)
    }

    @Test("TypographyPort selects the highest priority provider")
    func typographyPortPriority() async throws {
        #expect(TypographyPort.contract == "ade/typography@1")
        let fallback = StubTypographyProvider(providerID: "fallback", priority: 100, tokens: .helmsDefault)
        var overrideTokens = ADETypographyTokens.helmsDefault
        overrideTokens.chat.sizeDelta = 4
        let highPriority = StubTypographyProvider(
            providerID: "plugin.override",
            priority: 200,
            tokens: overrideTokens
        )
        let port = TypographyPort(providers: [fallback, highPriority])
        #expect(await port.activeProviderID == "plugin.override")
        #expect(await port.currentTokens() == overrideTokens)
    }
}
