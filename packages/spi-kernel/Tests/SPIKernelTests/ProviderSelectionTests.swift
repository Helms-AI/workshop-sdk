import SPIKernel
import Testing

@Suite("Descriptor selection")
struct ProviderSelectionTests {
    struct Route: Sendable, CustomStringConvertible {
        let contract: String
        let resolve: @Sendable (SpiContainer, [SpiProviderDescriptor]?) -> SpiSelectionPlan

        var description: String { contract }

        init(_ contract: String, resolve: @escaping @Sendable (SpiContainer, [SpiProviderDescriptor]?) -> SpiSelectionPlan) {
            self.contract = contract
            self.resolve = resolve
        }
    }

    static let routes: [Route] = [
        Route(ADEHarnessContractPort.contract) { ADEHarnessContractPort(container: $0, injectedProviders: $1).activePlan() },
        Route(AccountPoolPort.contract) { AccountPoolPort(container: $0, injectedProviders: $1).activePlan() },
        Route(AgentMessagingPort.contract) { AgentMessagingPort(container: $0, injectedProviders: $1).activePlan() },
        Route(CollaborationPolicyPort.contract) { CollaborationPolicyPort(container: $0, injectedProviders: $1).activePlan() },
        Route(ContextProviderPort.contract) { ContextProviderPort(container: $0, injectedProviders: $1).activePlan() },
        Route(DLPSanitizerPort.contract) { DLPSanitizerPort(container: $0, injectedProviders: $1).activePlan() },
        Route(GitHubSettingsSyncPort.contract) { GitHubSettingsSyncPort(container: $0, injectedProviders: $1).activePlan() },
        Route(HarnessAuthPort.contract) { HarnessAuthPort(container: $0, injectedProviders: $1).activePlan() },
        Route(HarnessDiscoveryPort.contract) { HarnessDiscoveryPort(container: $0, injectedProviders: $1).activePlan() },
        Route(HarnessInstallerPolicyPort.contract) { HarnessInstallerPolicyPort(container: $0, injectedProviders: $1).activePlan() },
        Route(HarnessLifecyclePort.contract) { HarnessLifecyclePort(container: $0, injectedProviders: $1).activePlan() },
        Route(IdentityAttestorPort.contract) { IdentityAttestorPort(container: $0, injectedProviders: $1).activePlan(forIssuer: "sample") },
        Route(InviteHookPort.contract) { InviteHookPort(container: $0, injectedProviders: $1).activePlan() },
        Route(InviteTargetPort.contract) { InviteTargetPort(container: $0, injectedProviders: $1).activePlan(forTargetContract: "sample@1") },
        Route(NorthstarRoadmapPort.contract) { NorthstarRoadmapPort(container: $0, injectedProviders: $1).activePlan() },
        Route(PluginInstallerPort.contract) { PluginInstallerPort(container: $0, injectedProviders: $1).activePlan() },
        Route(PolicyGuardPort.contract) { PolicyGuardPort(container: $0, injectedProviders: $1).activePlan() },
        Route(ProjectRegistryPort.contract) { ProjectRegistryPort(container: $0, injectedProviders: $1).activePlan() },
        Route(ProjectSourcePort.contract) { ProjectSourcePort(container: $0, injectedProviders: $1).activePlan() },
        Route(ProjectTemplatePort.contract) { ProjectTemplatePort(container: $0, injectedProviders: $1).activePlan() },
        Route(RulebookEnginePort.contract) { RulebookEnginePort(container: $0, injectedProviders: $1).activePlan() },
        Route(SCMProviderPort.contract) { SCMProviderPort(container: $0, injectedProviders: $1).activePlan() },
        Route(SecretProviderPort.contract) { SecretProviderPort(container: $0, injectedProviders: $1).activePlan() },
        Route(SessionWakeupPort.contract) { SessionWakeupPort(container: $0, injectedProviders: $1).activePlan() },
        Route(SettingsDestinationPort.contract) { SettingsDestinationPort(container: $0, injectedProviders: $1).activePlan() },
        Route(SettingsSchemaPort.contract) { SettingsSchemaPort(container: $0, injectedProviders: $1).activePlan() },
        Route(ShellSlotPort.contract) { ShellSlotPort(container: $0, injectedProviders: $1).activePlan() },
        Route(DebugInspectorPort.contract) { DebugInspectorPort(container: $0, injectedProviders: $1).activePlan() },
        Route(TerminalProcessPort.contract) { TerminalProcessPort(container: $0, injectedProviders: $1).activePlan() },
        Route(TerminalSurfacePort.contract) { TerminalSurfacePort(container: $0, injectedProviders: $1).activePlan() },
        Route(TerminalWallLayoutPort.contract) { TerminalWallLayoutPort(container: $0, injectedProviders: $1).activePlan() },
        Route(ThemeAppearancePort.contract) { ThemeAppearancePort(container: $0, injectedProviders: $1).activePlan() },
        Route(VoiceProfilePort.contract) { VoiceProfilePort(container: $0, injectedProviders: $1).activePlan() },
        Route(WikiProvisionerPort.contract) { WikiProvisionerPort(container: $0, injectedProviders: $1).activePlan() },
        Route(WorkspaceWindowPolicyPort.contract) { WorkspaceWindowPolicyPort(container: $0, injectedProviders: $1).activePlan() },
        Route(WorktreeLifecyclePort.contract) { WorktreeLifecyclePort(container: $0, injectedProviders: $1).activePlan() },
    ]

    @Test(arguments: routes)
    func checksBothCatalogs(_ route: Route) throws {
        let channel = try #require(SpiSemver.contractChannelEpoch(route.contract))
        let version = channel + (channel.hasPrefix("0.") ? ".0" : ".0.0")
        func provider(id: String = "example", spi: String = spiVersion, enabled: Bool = true) -> SpiProviderDescriptor {
            SpiProviderDescriptor(
                spiVersion: spi, contract: route.contract, contractVersion: version, id: id, enabled: enabled,
                features: ["target:sample@1", "issuer:sample"], transport: "static"
            )
        }
        let example = provider()
        let container = SpiContainer(providers: [example])
        let catalog = route.resolve(container, nil)
        #expect(catalog.contract == route.contract)
        #expect(catalog.selected == [example])
        #expect(route.resolve(container, []).selected.isEmpty)
        #expect(route.resolve(SpiContainer(), [example]).selected == [example])
        let pinned = SpiContainer(providers: [example], pins: [route.contract: "missing"])
        #expect(route.resolve(pinned, nil).selected.isEmpty)

        for invalid in [[example, example], [provider(id: "")], [provider(enabled: false)], [provider(spi: "unknown")]] {
            #expect(route.resolve(SpiContainer(providers: invalid), nil).selected.isEmpty)
            #expect(route.resolve(SpiContainer(), invalid).selected.isEmpty)
        }
    }

    @Test func missingExplicitProviderCannotFallThroughDuringInvocation() {
        let fixture = SpiProviderDescriptor(
            contract: ADEHarnessContractPort.contract, contractVersion: "2.0.0", id: "other",
            transport: "static", staticPayload: .bool(true)
        )
        let container = SpiContainer(providers: [fixture])
        for catalog in [[fixture], nil] {
            let harness = ADEHarnessContractPort(container: container, injectedProviders: catalog, explicitProvider: "missing")
            #expect(harness.activePlan().selected.isEmpty)
            #expect(throws: SpiProviderError.self) {
                try harness.invoke(op: "test", params: [String: String](), as: Bool.self)
            }
        }
    }
}
