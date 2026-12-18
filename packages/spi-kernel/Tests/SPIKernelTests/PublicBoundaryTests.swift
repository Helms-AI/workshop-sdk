import SPIKernel
import Testing

@Suite("Disconnected authoring")
struct PublicBoundaryTests {
    @Test func detachedWritesFailWhenUnbound() async throws {
        let port = DetachedTurnRunnerPort(providers: [])
        let event = DetachedTurnEvent(turnID: "fixture", seq: 1, kind: .completed, payload: "")
        do {
            try await port.appendEvent(event, to: "fixture")
            Issue.record("Unexpected journal success")
        } catch let error as SpiProviderError {
            #expect(error.code == "UNAVAILABLE")
        }
    }

    @Test func missingProvidersNeverGrantTrustOrReportSync() {
        let inspection = EmptyPluginInstallerFallback().inspectRepository(repoRef: "example/project")
        #expect(inspection.hostDerivedTier == "unknown")
        #expect(!inspection.attestationVerified)
        #expect(!inspection.compatible)
        #expect(!EmptyNorthstarRoadmapFallback().validateAndSync(repoPath: nil, dryRun: false).ok)
        #expect(StaticVoiceProfileFallback().listProfiles().isEmpty)
        #expect(SettingsSchemaPort.builtInSchemas.isEmpty)
        #expect(WorkspaceWindowPolicyPort.builtInPresets.isEmpty)
        #expect(ThemeAppearancePort.builtInThemePacks.isEmpty)
    }

    @Test func rejectsMalformedVersionsAndRanges() {
        for value in ["1.0.0+", "1.0.0-@", "1.0.0+one..two", "1.0.0+☃"] {
            #expect(SpiSemver.parse(value) == nil)
        }
        for range in [">=1 || ", "^01.0.0", "^", "1..0", "1.x.5", ">=", "||1"] {
            #expect(!SpiSemver.satisfies("1.0.0", range: range))
        }
        #expect(SpiSemver.compare("1.0.0-18446744073709551616", "1.0.0-2") == 1)
    }

    @Test func preservesVersionOnInjectedResponses() throws {
        let descriptor = SpiProviderDescriptor(contract: "example@1", contractVersion: "1.0.0", id: "mock", transport: "static")
        let demo = StaticDemoSpiTransport()
        let ping = try demo.invoke(descriptor: descriptor, op: "spi.ping", params: [:])
        #expect(ping.contractVersion == descriptor.contractVersion)
        let unsupported = try demo.invoke(descriptor: descriptor, op: "missing", params: [:])
        #expect(unsupported.contractVersion == descriptor.contractVersion)
        #expect(unsupported.error?.code == "UNSUPPORTED_OP")
    }
}

extension PublicBoundaryTests {
    @Test func unboundWritesCannotSucceed() {
        let offline = SpiContainer()
        let theme = ThemeAppearancePort(container: offline, injectedProviders: [])
        #expect(throws: SpiProviderError.self) { try theme.setAppearance(.default) }
        let policy = WorkspaceWindowPolicyPort(container: offline, injectedProviders: [])
        #expect(throws: SpiProviderError.self) { try policy.setPolicy(.default) }
    }
}
