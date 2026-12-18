import Foundation
import Testing
import SPIKernel

@Suite("NotificationsPort (ade/notifications@1)")
struct NotificationsPortTests {
    private actor RecordingProvider: NotificationProvider {
        let providerID = "test.notifications"
        let priority = 100
        var delivered: [NotificationRequest] = []
        var cleared = false

        func deliver(_ request: NotificationRequest) async -> NotificationReceipt {
            delivered.append(request)
            return NotificationReceipt(id: request.id, accepted: true)
        }

        func dismiss(id: String, by scope: NotificationCallerScope) async -> Bool { true }
        func clearAll(by scope: NotificationCallerScope) async -> Bool { cleared = true; return true }
    }

    @Test func enforcesInternalVsExternalSeamCapabilities() async {
        let provider = RecordingProvider()
        let port = NotificationsPort(providers: [provider])
        #expect(NotificationsPort.contract == "ade/notifications@1")

        // External caller requesting privileged features gets cleanly clamped
        let extReq = NotificationRequest(
            scope: .external(pluginID: "community.linter"),
            tone: .system,
            priority: .critical,
            title: "Lint done",
            message: "Found 2 warnings",
            durationSeconds: 60,
            persistent: true,
            actions: [
                NotificationAction(id: "a1", label: "View", style: .primary),
                NotificationAction(id: "a2", label: "Fix All", style: .quiet),
            ],
            progress: 0.5
        )
        let extReceipt = await port.post(extReq)
        #expect(extReceipt.accepted)
        #expect(!extReceipt.clampedReasons.isEmpty)

        let deliveredExt = await provider.delivered[0]
        #expect(!deliveredExt.persistent)
        #expect(deliveredExt.priority == .high)
        #expect(deliveredExt.durationSeconds == 12.0)
        #expect(deliveredExt.actions.count == 1)
        #expect(deliveredExt.progress == nil)

        // External caller cannot clear all notifications
        #expect(!(await port.clearAll(by: .external(pluginID: "community.linter"))))

        // Internal caller keeps full capabilities
        let intReq = NotificationRequest(
            dedupeKey: "example.update",
            scope: .internalSystem(subsystem: "HotReload"),
            tone: .system,
            priority: .critical,
            title: "Update Ready",
            message: "New build staged",
            persistent: true,
            actions: [
                NotificationAction(id: "reload", label: "Reload Now", style: .primary),
                NotificationAction(id: "later", label: "Later", style: .quiet),
            ],
            progress: 1.0
        )
        let intReceipt = await port.post(intReq)
        #expect(intReceipt.accepted)
        #expect(intReceipt.clampedReasons.isEmpty)

        let deliveredInt = await provider.delivered[1]
        #expect(deliveredInt.persistent)
        #expect(deliveredInt.priority == .critical)
        #expect(deliveredInt.actions.count == 2)
        #expect(await port.clearAll(by: .internalSystem(subsystem: "HotReload")))
    }
}

extension NotificationsPortTests {
    @Test func replacementAndUnavailability() async {
        let scope = NotificationCallerScope.internalSystem(subsystem: "sample")
        let offline = NotificationsPort()
        #expect(await offline.post(Wire.notificationRequest).accepted == false)
        #expect(await offline.dismiss(id: "sample", by: scope) == false)
        #expect(await offline.clearAll(by: scope) == false)
        let recorder = RecordingProvider()
        let port = NotificationsPort(providers: [RecordingProvider(), RecordingProvider()])
        await port.register(recorder)
        #expect(await port.activeProviderID == "test.notifications")
        #expect(await port.post(Wire.notificationRequest).accepted)
        #expect(await recorder.delivered.count == 1)
        #expect(await port.dismiss(id: "sample", by: scope))
    }
}
