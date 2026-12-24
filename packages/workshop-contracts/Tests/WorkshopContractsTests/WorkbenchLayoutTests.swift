import Foundation
import Testing
@testable import WorkshopContracts

@Suite("Workbench layout")
struct WorkbenchLayoutTests {
    private func place(_ id: String, current: Bool = false) -> WorkbenchPlace {
        WorkbenchPlace(id: id, title: id, symbol: "circle", isCurrent: current)
    }

    @Test func anEmptyLayoutKeepsTheHostsOrder() {
        let places = [place("code"), place("terminals"), place("home")]
        #expect(WorkbenchLayout().arranged(places) == places)
    }

    @Test func aPlaceThatWasNeverListedFollowsTheListedOnes() {
        let layout = WorkbenchLayout(placeOrder: ["home", "gone", "code", "home"])
        let shown = layout.arranged([place("code"), place("office"), place("terminals"), place("home")])
        #expect(shown.map(\.id) == ["home", "code", "office", "terminals"])
    }

    @Test func aHiddenPlaceShowsOnlyWhileThePersonIsThere() {
        let layout = WorkbenchLayout(hiddenPlaces: ["terminals"])
        #expect(layout.arranged([place("code"), place("terminals")]).map(\.id) == ["code"])
        #expect(layout.arranged([place("code"), place("terminals", current: true)]).map(\.id) == ["code", "terminals"])
    }

    @Test func aLayoutSurvivesSaving() throws {
        let layout = WorkbenchLayout(titleBar: .short, placeOrder: ["home"], hiddenPlaces: ["rooms"], assistant: .trailing)
        let copy = try JSONDecoder().decode(WorkbenchLayout.self, from: JSONEncoder().encode(layout))
        #expect(copy == layout)
    }
}
