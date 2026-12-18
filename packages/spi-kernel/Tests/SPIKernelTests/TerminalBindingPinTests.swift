import SPIKernel
import Testing

@Suite("Explicit terminal provider selection")
struct TerminalBindingPinTests {
    @Test(arguments: [
        TerminalWallLayoutPort.contract, TerminalSurfacePort.contract, TerminalProcessPort.contract,
        HarnessDiscoveryPort.contract, SessionWakeupPort.contract,
        "local/terminal-launch-profile@1", "local/terminal-mailbox@1"
    ])
    func missingPinsNeverFallThroughToAnImplicitProvider(_ contract: String) {
        let container = SpiContainer(
            pins: [contract: "missing"],
            transport: StaticDemoSpiTransport()
        )
        let plan = container.resolve(contract: contract)
        #expect(plan.selected.isEmpty)
        #expect(plan.directive == "missing")
        #expect(plan.tier == "explicit")
    }
}
