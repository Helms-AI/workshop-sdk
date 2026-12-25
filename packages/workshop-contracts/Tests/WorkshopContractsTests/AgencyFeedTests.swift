import Foundation
import Testing
import WorkshopContracts

@Suite("Agency feed")
struct AgencyFeedTests {
    private func ticket(
        _ number: Int, client: String = "bakery", turn: AgencyTurn = .agency, urgent: Bool = false, since: TimeInterval? = nil
    ) -> AgencyTicket {
        AgencyTicket(
            id: AgencyTicketID(clientID: client, number: number), title: "Ticket \(number)", status: "Needs a price", turn: turn,
            isUrgent: urgent, since: since.map(Date.init(timeIntervalSince1970:))
        )
    }

    @Test func urgentTicketsComeFirstThenTheLongestWait() {
        let feed = AgencyFeed(revision: 1, connection: .live, tickets: [
            ticket(1, since: 30), ticket(2, since: 10), ticket(3), ticket(4, urgent: true, since: 40),
            ticket(5, turn: .client, since: 1), ticket(6, turn: .working, since: 1), ticket(7, turn: .done, since: 1)
        ])
        #expect(feed.needsPerson.map(\.id.number) == [4, 2, 1, 3])
    }

    @Test func equalWaitsKeepOneOrder() {
        let tickets = [ticket(2, client: "b"), ticket(9, client: "a"), ticket(1, client: "b")]
        let forward = AgencyFeed(revision: 1, connection: .live, tickets: tickets).needsPerson
        let backward = AgencyFeed(revision: 1, connection: .live, tickets: tickets.reversed()).needsPerson
        #expect(forward == backward)
        #expect(forward.map(\.id.number) == [9, 1, 2])
    }

    @Test func theClientKeepsEqualNumbersApart() {
        #expect(AgencyTicketID(clientID: "a", number: 1) != AgencyTicketID(clientID: "b", number: 1))
    }

    @Test func anUnavailableFeedIsEmpty() {
        #expect(AgencyFeed.unavailable.connection == .unavailable)
        #expect(AgencyFeed.unavailable.clients.isEmpty && AgencyFeed.unavailable.tickets.isEmpty)
        #expect(AgencyFeed.unavailable.checkedAt == nil)
    }

    @Test func theFeedSurvivesARoundTrip() throws {
        let feed = AgencyFeed(
            revision: 3, connection: .stale, name: "Agency", checkedAt: Date(timeIntervalSince1970: 5),
            clients: [AgencyClient(id: "bakery", name: "Bakery", signal: .needsPerson)], tickets: [ticket(1, since: 2)]
        )
        #expect(try JSONDecoder().decode(AgencyFeed.self, from: JSONEncoder().encode(feed)) == feed)
        #expect(AgencySignal.needsPerson.rawValue == "needs-person")
        #expect(AgencyConnection.signedOut.rawValue == "signed-out")
    }
}
