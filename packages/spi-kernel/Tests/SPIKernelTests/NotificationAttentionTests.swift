import Foundation
import SPIKernel
import Testing

@Suite("Attention requests (ade/notifications@1)")
struct NotificationAttentionTests {
    private static let plugin = NotificationCallerScope.external(pluginID: "community.linter")
    private static let target = NotificationTarget(
        surfaceID: "assistant", projectID: "p1", worktreePath: "/w", threadID: "t1"
    )

    private actor Provider: NotificationProvider {
        let providerID = "test.attention"
        let priority = 1
        private(set) var delivered: [NotificationRequest] = []
        private(set) var withdrawn: [String] = []

        func deliver(_ request: NotificationRequest) async -> NotificationReceipt {
            delivered.append(request)
            return NotificationReceipt(id: request.id, accepted: true)
        }
        func dismiss(id: String, by scope: NotificationCallerScope) async -> Bool { false }
        func clearAll(by scope: NotificationCallerScope) async -> Bool { false }
        func withdraw(correlationID: String, by scope: NotificationCallerScope) async -> Bool {
            guard delivered.contains(where: { $0.scope == scope && $0.attention?.correlationID == correlationID }) else {
                return false
            }
            withdrawn.append(correlationID)
            return true
        }
    }

    /// A provider and a destination written before withdrawal existed.
    private struct Legacy: NotificationProvider, NotificationDestinationProvider {
        let providerID = "test.legacy"
        let priority = 1
        let descriptor = NotificationDestinationDescriptor(id: "legacy", displayName: "Legacy", detail: "", symbol: "bell")

        func deliver(_ request: NotificationRequest) async -> NotificationReceipt { .init(id: request.id, accepted: true) }
        func dismiss(id: String, by scope: NotificationCallerScope) async -> Bool { true }
        func clearAll(by scope: NotificationCallerScope) async -> Bool { true }
        func isAvailable() async -> Bool { true }
        func present(_ request: NotificationRequest) async -> Bool { true }
    }

    private static func request(_ correlationID: String, scope: NotificationCallerScope = plugin) -> NotificationRequest {
        NotificationRequest(scope: scope, title: "Lint", message: "Which rule?")
            .requestingAttention(.init(kind: .question, correlationID: correlationID, target: target))
    }

    @Test(arguments: [
        (NotificationAttentionKind.question, true), (.approval, true), (.finished, false), (.failed, false),
    ])
    func onlyQuestionsAndApprovalsWaitOnThePerson(kind: NotificationAttentionKind, waits: Bool) {
        #expect(kind.isWaitingOnPerson == waits)
    }

    @Test func requestsWithoutAttentionStayAsTheyWere() throws {
        let plain = NotificationRequest(scope: Self.plugin, title: "Hello", message: "")
        #expect(plain.attention == nil)
        let encoded = try JSONEncoder().encode(plain)
        #expect(!String(decoding: encoded, as: UTF8.self).contains("attention"))
        #expect(try JSONDecoder().decode(NotificationRequest.self, from: encoded) == plain)
    }

    @Test func attentionSurvivesEncodingAndThePluginSeam() async throws {
        let request = Self.request("q1")
        #expect(try JSONDecoder().decode(NotificationRequest.self, from: JSONEncoder().encode(request)) == request)

        let provider = Provider()
        let receipt = await NotificationsPort(providers: [provider]).post(request)
        #expect(receipt.clampedReasons.isEmpty)
        #expect(await provider.delivered.first?.attention == request.attention)
    }

    @Test(arguments: ["", String(repeating: "x", count: 129)])
    func pluginAttentionNeedsAUsableCorrelationID(correlationID: String) {
        let (request, reasons) = Self.request(correlationID).sanitizedForSeam()
        #expect(request.attention == nil)
        #expect(reasons == ["attention needs a correlation ID of 1 to 128 bytes"])
    }

    @Test func onlyTheOwnerCanWithdraw() async {
        let provider = Provider()
        let port = NotificationsPort(providers: [provider])
        await port.post(Self.request("q1"))
        #expect(await port.withdraw(correlationID: "q1", by: .external(pluginID: "other")) == false)
        #expect(await port.withdraw(correlationID: "q1", by: Self.plugin))
        #expect(await provider.withdrawn == ["q1"])
        #expect(await NotificationsPort().withdraw(correlationID: "q1", by: Self.plugin) == false)
    }

    @Test func olderImplementationsKeepWorking() async {
        let legacy = Legacy()
        #expect(await NotificationsPort(providers: [legacy]).withdraw(correlationID: "q1", by: Self.plugin) == false)
        #expect(await legacy.withdraw(correlationID: "q1", from: Self.plugin) == false)
    }
}
