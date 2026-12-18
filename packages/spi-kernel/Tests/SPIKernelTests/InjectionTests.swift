import SPIKernel
import Testing

@Suite("Injected providers")
struct InjectionTests {
    private let echo = SpiProviderDescriptor(
        contract: "echo@0.2", contractVersion: "0.2.1", id: "echo", features: ["run"],
        transport: "static", staticPayload: .string("done")
    )

    @Test func onlyExplicitInMemoryInputsParticipate() throws {
        let container = SpiContainer(providers: [echo])
        #expect(container.resolve(contract: echo.contract).selected == [echo])
        #expect(container.resolve(contract: echo.contract, requiredFeatures: ["invalid"]).selected.isEmpty)
        #expect(container.resolve(contract: echo.contract, contractRange: "0.2.3").selected.isEmpty)
        #expect(container.resolve(contract: "unbound@1").selected.isEmpty)
        let response = try container.invokeSingleton(contract: echo.contract, op: "run", requiredFeatures: ["run"])
        #expect(response.result == .string("done"))
        #expect(response.contractVersion == echo.contractVersion)
        let fresh = SpiContainer()
        #expect(throws: SpiProviderError.self) { try fresh.invokeSingleton(contract: echo.contract, op: "run") }
    }

    @Test func missingOrDuplicateIdentitiesCannotRebind() {
        let pinned = SpiContainer(providers: [echo], pins: [echo.contract: "missing"])
        #expect(pinned.resolve(contract: echo.contract).selected.isEmpty)
        let ambiguous = SpiContainer(providers: [echo, echo])
        #expect(ambiguous.resolve(contract: echo.contract).selected.isEmpty)
    }

    @Test(arguments: ["state", "exec", "hybrid", "in-process", "custom"])
    func noImplicitLiveTransports(_ transport: String) throws {
        let descriptor = SpiProviderDescriptor(
            contract: echo.contract, contractVersion: echo.contractVersion,
            id: echo.id, transport: transport, staticPayload: .bool(true)
        )
        let container = SpiContainer(providers: [descriptor])
        do {
            _ = try container.invokeSingleton(contract: echo.contract, op: "run")
            Issue.record("Unexpected provider success")
        } catch let failure as SpiProviderError {
            #expect(failure.code == "UNAVAILABLE")
        }
    }

    @Test func noAmbientProviders() async throws {
        #expect(await HotReloadPort().activeProviderID == nil)
        #expect(await DetachedTurnRunnerPort().activeProvider == nil)
        #expect(await CompanionCharacterPort().allCharacters().isEmpty)
        #expect(await CompanionBrainPort().activeProviderID() == nil)
        #expect(await CompanionMemoryPort().activeProvider() == nil)
        #expect(AssistantChatPort(container: SpiContainer()).resolveDisplayValidator() == nil)
    }
}
