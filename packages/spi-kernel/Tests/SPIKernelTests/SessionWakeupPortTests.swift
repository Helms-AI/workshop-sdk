import Foundation
import Testing
import SPIKernel

@Suite("Session Wakeup SPI Port (session-wakeup@1)")
struct SessionWakeupPortTests {
    @Test func requestIdValidationAndDeterministicDerivation() {
        #expect(!SessionWakeupRequestID.isValid(""))
        #expect(!SessionWakeupRequestID.isValid("abc"))
        #expect(!SessionWakeupRequestID.isValid(String(repeating: "A", count: 64)))
        #expect(!SessionWakeupRequestID.isValid(String(repeating: "g", count: 64)))
        #expect(SessionWakeupRequestID.isValid(String(repeating: "0a", count: 32)))

        let id1 = SessionWakeupRequestID.derive(namespace: "workshop-wake:pane-1", eventKey: "msg-42")
        let id2 = SessionWakeupRequestID.derive(namespace: "workshop-wake:pane-1", eventKey: "msg-42")
        let id3 = SessionWakeupRequestID.derive(namespace: "workshop-wake:pane-1", eventKey: "msg-43")

        #expect(id1 == id2)
        #expect(id1 != id3)
        #expect(SessionWakeupRequestID.isValid(id1))
    }

    @Test func failClosedUnboundAndInvalidRequestIdErrors() throws {
        let unboundContainer = ADESpiMode.staticDemo(transport: StaticDemoSpiTransport()).makeContainer()
        let unboundPort = SessionWakeupPort(container: unboundContainer)
        #expect(throws: SpiProviderError.self) {
            try unboundPort.capabilities()
        }

        let validID = SessionWakeupRequestID.derive(namespace: "ns", eventKey: "1")
        do {
            _ = try unboundPort.wake(requestId: validID, mode: .notify)
            Issue.record("Expected UNBOUND error")
        } catch let error as SpiProviderError {
            #expect(error.code == "UNBOUND")
        }

        do {
            _ = try unboundPort.wake(requestId: "not-hex", mode: .notify)
            Issue.record("Expected INVALID_PARAMS error")
        } catch let error as SpiProviderError {
            #expect(error.code == "INVALID_PARAMS")
        }

        do {
            _ = try unboundPort.status(requestId: "short")
            Issue.record("Expected INVALID_PARAMS error on status")
        } catch let error as SpiProviderError {
            #expect(error.code == "INVALID_PARAMS")
        }
    }

    @Test func capabilitiesWakeAndStatusRoundTripThroughSpiContainer() throws {
        let requestID = SessionWakeupRequestID.derive(namespace: "workshop", eventKey: "evt-100")
        let providerId = "test.wakeup"
        let transport = StaticDemoSpiTransport(handlers: [
            providerId: [
                "capabilities": { _, _ in
                    try SpiJsonValue.fromEncodable(SessionWakeupCapabilities(modes: [.notify, .resume]))
                },
                "wake": { _, params in
                    guard case .string(let req) = params["requestId"] else {
                        throw SpiProviderError(code: "INVALID_PARAMS", message: "Missing requestId")
                    }
                    return try SpiJsonValue.fromEncodable(WakeReceipt(requestId: req, state: .accepted))
                },
                "status": { _, params in
                    guard case .string(let req) = params["requestId"] else {
                        throw SpiProviderError(code: "INVALID_PARAMS", message: "Missing requestId")
                    }
                    return try SpiJsonValue.fromEncodable(WakeReceipt(requestId: req, state: .unknown))
                }
            ]
        ])

        let desc = SpiProviderDescriptor(
            contract: SessionWakeupPort.contract,
            contractVersion: "1.0.0",
            id: providerId,
            priority: 100,
            features: ["capabilities", "wake", "status"],
            transport: "static"
        )
        let container = ADESpiMode.staticDemo(transport: transport).makeContainer()
        let port = SessionWakeupPort(container: container, injectedProviders: [desc])

        let caps = try port.capabilities()
        #expect(caps.modes == [.notify, .resume])

        let status = try port.status(requestId: requestID)
        #expect(status == WakeReceipt(requestId: requestID, state: .unknown))

        let wake = try port.wake(requestId: requestID, mode: .resume)
        #expect(wake == WakeReceipt(requestId: requestID, state: .accepted))
    }

    @Test func terminalModelsPreserveBackwardCompatibleCodableWithWakeFields() throws {
        let legacyJSON = """
        {
          "id": "pane-1",
          "title": "Shell 1",
          "launchKind": "shell",
          "workingDirectory": "/example/demo"
        }
        """
        let decodedLegacy = try JSONDecoder().decode(TerminalPaneSpec.self, from: Data(legacyJSON.utf8))
        #expect(decodedLegacy.autoWakeEnabled == nil)
        #expect(decodedLegacy.autoWakeMailbox == nil)
        #expect(decodedLegacy.autoWakeMode == nil)
        #expect(decodedLegacy.autoWakeMentionedOnly == nil)

        let wakeSpec = TerminalPaneSpec(
            id: "pane-2",
            title: "Claude",
            launchKind: .harness,
            harnessID: "claude",
            workingDirectory: "/example/demo",
            autoWakeEnabled: true,
            autoWakeMailbox: "workshop-pane-2",
            autoWakeMode: .resume,
            autoWakeMentionedOnly: false
        )
        let encoded = try JSONEncoder().encode(wakeSpec)
        let roundTripped = try JSONDecoder().decode(TerminalPaneSpec.self, from: encoded)
        #expect(roundTripped == wakeSpec)

        let spawn = TerminalRunSpawnRequest(
            projectID: "p1",
            paneID: "pane-2",
            command: "sample-shell",
            workingDirectory: "/example/demo",
            environment: ["SAMPLE_KEY": "workshop-pane-2"]
        )
        let spawnData = try JSONEncoder().encode(spawn)
        let decodedSpawn = try JSONDecoder().decode(TerminalRunSpawnRequest.self, from: spawnData)
        #expect(decodedSpawn.environment?["SAMPLE_KEY"] == "workshop-pane-2")
    }
}
