import Testing
import WorkshopContracts
import WorkshopTheme

private actor MemoryTypography: TypographyProvider {
    let providerID = "sample"
    let priority = 1
    var tokens = ADETypographyTokens.helmsDefault

    func currentTokens() -> ADETypographyTokens { tokens }
    func updateTokens(_ value: ADETypographyTokens) { tokens = value }
    func resetToDefaults() -> ADETypographyTokens {
        tokens = .helmsDefault
        return tokens
    }
}

struct IsolationTests {
    @Test func disconnectedConsumersHaveNoImplicitProvider() async throws {
        let port = TypographyPort()
        #expect(await port.activeProviderID == nil)
        #expect(await port.currentTokens() == .helmsDefault)
        await #expect(throws: BindingIssue.unavailable) {
            try await port.updateTokens(.helmsDefault)
        }
        await #expect(throws: BindingIssue.unavailable) {
            try await port.resetToDefaults()
        }
        #expect(throws: BindingIssue.unavailable) {
            try ADENameGeneratorPort().generate(for: .init())
        }
    }

    @Test func injectedStateIsLocal() async throws {
        let port = TypographyPort(providers: [MemoryTypography()])
        let other = TypographyPort(providers: [MemoryTypography()])
        var custom = ADETypographyTokens.helmsDefault
        custom.application.sizeDelta = 2
        try await port.updateTokens(custom)
        #expect(await port.currentTokens() == custom)
        #expect(await other.currentTokens() == .helmsDefault)
        #expect(try await port.resetToDefaults() == .helmsDefault)
        #expect(await port.currentTokens() == .helmsDefault)
    }

    @Test func stampsUseTheReleaseDefinition() {
        let stamp = WorkshopPluginBuildStamp()
        #expect(stamp.sdkVersion == WorkshopSDKRelease.version)
        #expect(stamp.sdkAbiEpoch == WorkshopSDKRelease.abiEpoch)
        #expect(stamp.sdkInterfaceSHA256 == WorkshopSDKRelease.interfaceDigest)
        #expect(HostContractCatalog().acceptedSdkInterfaceDigests == [stamp.sdkInterfaceSHA256])
    }
}
