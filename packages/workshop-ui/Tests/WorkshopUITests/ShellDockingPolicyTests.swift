@testable import WorkshopUI
import Foundation
import Testing

@Suite("Wave 1: shell docking policy")
struct ShellDockingPolicyTests {
    typealias Claim = ADEShellDockingPolicy.Claim

    @Test func centerWidthSubtractsEveryDockedClaim() {
        let claims = [Claim(id: "assistant", width: 420, priority: 2), Claim(id: "bus", width: 380, priority: 1)]
        #expect(ADEShellDockingPolicy.centerWidth(total: 1400, claims: claims) == 600)
    }

    @Test func nothingCollapsesWhenTheCenterFits() {
        let claims = [Claim(id: "assistant", width: 420, priority: 2)]
        #expect(ADEShellDockingPolicy.idsToCollapse(total: 1000, claims: claims).isEmpty)
    }

    @Test func lowestPriorityDrawerCollapsesFirst() {
        let claims = [Claim(id: "assistant", width: 420, priority: 2), Claim(id: "bus", width: 380, priority: 1)]
        // 1100 - 800 = 300 < 480. Dropping bus gives 680.
        #expect(ADEShellDockingPolicy.idsToCollapse(total: 1100, claims: claims) == ["bus"])
    }

    @Test func collapsesMoreDrawersUntilTheCenterReaches480() {
        let claims = [Claim(id: "assistant", width: 420, priority: 2), Claim(id: "bus", width: 380, priority: 1)]
        #expect(ADEShellDockingPolicy.idsToCollapse(total: 700, claims: claims) == ["bus", "assistant"])
    }

    @Test func minimumCenterIs480() {
        #expect(ADEShellDockingPolicy.minimumCenterWidth == 480)
    }

    @Test func toastClearsAnOpenRightDrawerHeader() {
        #expect(ADEShellDockingPolicy.toastTopInset(rightDrawerOpen: false) == 0)
        #expect(ADEShellDockingPolicy.toastTopInset(rightDrawerOpen: true) >= 48)
    }

    @Test func dockModeMemoryRestoresThePriorModeOnce() {
        var memory = ADEDockModeMemory<String>()
        memory.remember("floating")
        memory.remember("dockedLeading") // second call must not overwrite
        #expect(memory.restore() == "floating")
        #expect(memory.restore() == nil)
    }
}
