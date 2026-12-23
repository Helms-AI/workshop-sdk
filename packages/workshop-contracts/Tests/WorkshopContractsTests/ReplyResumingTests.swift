import Foundation
import Testing
import WorkshopContracts

@Suite("A host continues a cut-off reply through a port")
struct ReplyResumingTests {
    private let chat = ResumableChat(archive: "owner/web", threadID: "main")
    private let route = ResumableRoute(modelID: "claude/opus", accountID: nil)

    @Test func theReasonsKeepTheirNamesInSavedDataAndContracts() {
        #expect(RecoveryReason.allCases.map(\.rawValue) == ["reply-cut-off", "background-work-lost"])
    }

    @Test(arguments: RecoveryReason.allCases) func everyMessageAsksAgainBeforeAConfirmedAction(reason: RecoveryReason) {
        #expect(reason.message.hasPrefix("Workshop restarted"))
        #expect(reason.message.contains("not from the person, and it approves nothing"))
        #expect(reason.message.contains("Ask again before any action that needed the person's confirmation"))
    }

    @Test func theMessagesDiffer() {
        #expect(RecoveryReason.replyCutOff.message != RecoveryReason.backgroundWorkLost.message)
    }

    @Test func aChatAndItsRouteSurviveSaving() throws {
        #expect(try JSONDecoder().decode(ResumableChat.self, from: JSONEncoder().encode(chat)) == chat)
        #expect(try JSONDecoder().decode(ResumableRoute.self, from: JSONEncoder().encode(route)) == route)
        #expect(chat != ResumableChat(archive: "owner/web", threadID: "other"))
    }

    @Test @MainActor func aHostReachesThePolicyThroughTheProvider() throws {
        let markers = try #require(URL(string: "memory:markers"))
        let provider: any ReplyResumingProvider = OneOfferProvider(offer: RecoveryOffer(reason: .replyCutOff, turnID: "t1", route: route))
        let on = provider.open(fileURL: markers, isEnabled: { true })
        #expect(on.claim(in: chat) == RecoveryOffer(reason: .replyCutOff, turnID: "t1", route: route))
        #expect(on.waiting(in: chat) == nil)
        #expect(on.replyBegan(in: chat, projectID: "web", turnID: "t2", route: route, at: .now))
        let off = provider.open(fileURL: markers, isEnabled: { false })
        #expect(off.claim(in: chat) == nil)
    }
}

private struct OneOfferProvider: ReplyResumingProvider {
    let offer: RecoveryOffer
    func open(fileURL: URL, isEnabled: @escaping @MainActor () -> Bool) -> any ReplyResuming {
        OneOfferPolicy(offer: isEnabled() ? offer : nil)
    }
}

@MainActor private final class OneOfferPolicy: ReplyResuming {
    let settlingTime = Duration.seconds(1)
    private var offer: RecoveryOffer?
    private var isClaimed = false

    init(offer: RecoveryOffer?) { self.offer = offer }

    func replyBegan(in chat: ResumableChat, projectID: String, turnID: String, route: ResumableRoute, at date: Date) -> Bool { isClaimed }
    func replyMoved(in chat: ResumableChat, turnID: String, to route: ResumableRoute) {}
    func replyEnded(in chat: ResumableChat, turnID: String, hasOpenWork: Bool) {}
    func replyWasUnreachable(in chat: ResumableChat, turnID: String) {}
    func backgroundWorkEnded(in chat: ResumableChat) {}
    func forget(_ chat: ResumableChat) { offer = nil }
    func appIsClosing(stoppingReplies: Bool) {}
    func waiting(in chat: ResumableChat) -> RecoveryOffer? { offer }
    func claim(in chat: ResumableChat) -> RecoveryOffer? {
        guard let taken = offer else { return nil }
        offer = nil
        isClaimed = true
        return taken
    }
    func recoveryRefused(in chat: ResumableChat) {}
    func recoverySettled(in chat: ResumableChat) {}
}
