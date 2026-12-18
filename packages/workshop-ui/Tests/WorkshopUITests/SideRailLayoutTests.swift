import Foundation
import SwiftUI
import Testing
import UIBase
import WorkshopTheme
@testable import WorkshopUI

struct SideRailStateTests {
    @Test func clampsInitialWidthIntoRange() {
        #expect(SideRailState(width: 50, minimumWidth: 200, maximumWidth: 400).width == 200)
        #expect(SideRailState(width: 900, minimumWidth: 200, maximumWidth: 400).width == 400)
        #expect(SideRailState(width: 300, minimumWidth: 200, maximumWidth: 400).width == 300)
    }

    @Test func swapsAnInvertedRange() {
        let rail = SideRailState(width: 300, minimumWidth: 400, maximumWidth: 200)
        #expect(rail.minimumWidth == 200)
        #expect(rail.maximumWidth == 400)
    }

    @Test func toggleExpandsAndCollapses() {
        var rail = SideRailState(isExpanded: false)
        rail.toggle()
        #expect(rail.isExpanded)
        rail.toggle()
        #expect(!rail.isExpanded)
    }

    @Test func presentationFollowsExpandAndPin() {
        var rail = SideRailState(isExpanded: false, isPinned: true, width: 280)
        #expect(rail.presentation == .hidden)
        rail.isExpanded = true
        #expect(rail.presentation == .docked(width: 280))
        rail.isPinned = false
        #expect(rail.presentation == .overlay(width: 280))
    }

    @Test func togglePinKeepsThePanelOpen() {
        var rail = SideRailState(isExpanded: false, isPinned: false)
        rail.togglePin()
        #expect(rail.isPinned)
        #expect(rail.isExpanded)
        rail.togglePin()
        #expect(!rail.isPinned)
        #expect(rail.isExpanded)
    }

    @Test func dismissTransientCollapsesOnlyUnpinned() {
        var floating = SideRailState(isExpanded: true, isPinned: false)
        floating.dismissTransient()
        #expect(!floating.isExpanded)

        var pinned = SideRailState(isExpanded: true, isPinned: true)
        pinned.dismissTransient()
        #expect(pinned.isExpanded)
    }

    @Test(arguments: [
        (SideRailEdge.leading, 40.0, 340.0),
        (SideRailEdge.leading, -40.0, 260.0),
        (SideRailEdge.trailing, 40.0, 260.0),
        (SideRailEdge.trailing, -40.0, 340.0),
    ])
    func dragGrowsTowardTheMainZone(edge: SideRailEdge, translation: Double, expected: Double) {
        let rail = SideRailState(width: 300, minimumWidth: 200, maximumWidth: 500)
        #expect(rail.resized(from: 300, translation: translation, edge: edge).width == expected)
    }

    @Test func resizeClampsToRange() {
        var rail = SideRailState(width: 300, minimumWidth: 200, maximumWidth: 400)
        rail.resize(to: 10)
        #expect(rail.width == 200)
        rail.resize(to: 10_000)
        #expect(rail.width == 400)
    }

    @Test func stepAdjustsByTheGivenAmount() {
        var rail = SideRailState(width: 300, minimumWidth: 200, maximumWidth: 400)
        rail.step(by: 16)
        #expect(rail.width == 316)
        rail.step(by: -500)
        #expect(rail.width == 200)
    }

    @Test func decodingClampsAnOutOfRangeWidth() throws {
        let json = Data(#"{"isExpanded":true,"isPinned":true,"width":9000,"minimumWidth":200,"maximumWidth":400}"#.utf8)
        let rail = try JSONDecoder().decode(SideRailState.self, from: json)
        #expect(rail.width == 400)
    }
}

struct SideRailLayoutTests {
    @Test func subscriptReadsAndWritesEachEdge() {
        var layout = SideRailLayout()
        layout[.leading].isPinned = false
        layout[.trailing].resize(to: 333)
        #expect(!layout.leading.isPinned)
        #expect(layout.trailing.width == 333)
    }

    @Test func roundTripsThroughJSON() throws {
        var layout = SideRailLayout()
        layout.leading.isExpanded = false
        layout.trailing.isPinned = false
        layout.trailing.resize(to: 360)
        let decoded = try JSONDecoder().decode(SideRailLayout.self, from: JSONEncoder().encode(layout))
        #expect(decoded == layout)
    }

    @Test func dismissTransientLeavesPinnedRailsOpen() {
        var layout = SideRailLayout(
            leading: SideRailState(isExpanded: true, isPinned: false),
            trailing: SideRailState(isExpanded: true, isPinned: true)
        )
        layout.dismissTransient()
        #expect(!layout.leading.isExpanded)
        #expect(layout.trailing.isExpanded)
    }

    @Test func dockedWidthsKeepTheMainZoneAtItsMinimum() {
        let layout = SideRailLayout(
            leading: SideRailState(isExpanded: true, isPinned: true, width: 400, minimumWidth: 200, maximumWidth: 600),
            trailing: SideRailState(isExpanded: true, isPinned: true, width: 400, minimumWidth: 200, maximumWidth: 600),
            mainMinimumWidth: 300
        )
        let fitted = layout.fittedWidths(available: 900)
        #expect(fitted.leading == 300)
        #expect(fitted.trailing == 300)
        #expect(900 - fitted.leading - fitted.trailing >= 300)
    }

    @Test func fittedWidthsNeverDropBelowARailMinimum() {
        let layout = SideRailLayout(
            leading: SideRailState(isExpanded: true, isPinned: true, width: 400, minimumWidth: 200, maximumWidth: 600),
            trailing: SideRailState(isExpanded: true, isPinned: true, width: 400, minimumWidth: 200, maximumWidth: 600),
            mainMinimumWidth: 300
        )
        let fitted = layout.fittedWidths(available: 500)
        #expect(fitted.leading == 200)
        #expect(fitted.trailing == 200)
    }

    @Test func fittedWidthsIgnoreFloatingAndHiddenRails() {
        let layout = SideRailLayout(
            leading: SideRailState(isExpanded: true, isPinned: false, width: 400),
            trailing: SideRailState(isExpanded: false, isPinned: true, width: 400),
            mainMinimumWidth: 300
        )
        let fitted = layout.fittedWidths(available: 500)
        #expect(fitted.leading == 0)
        #expect(fitted.trailing == 0)
    }

    @Test func fittedWidthsKeepRequestedWidthsWhenTheyFit() {
        let layout = SideRailLayout(
            leading: SideRailState(isExpanded: true, isPinned: true, width: 260),
            trailing: SideRailState(isExpanded: true, isPinned: true, width: 320),
            mainMinimumWidth: 300
        )
        let fitted = layout.fittedWidths(available: 1400)
        #expect(fitted.leading == 260)
        #expect(fitted.trailing == 320)
    }

    @Test func edgeAccessibilityNamesAreDistinct() {
        #expect(SideRailEdge.leading.accessibilityName != SideRailEdge.trailing.accessibilityName)
        #expect(SideRailEdge.allCases == [.leading, .trailing])
    }

    @Test func stringJSONHelpersRoundTripAndFallback() {
        let original = SideRailLayout(
            leading: SideRailState(isExpanded: true, isPinned: false, width: 295, minimumWidth: 220, maximumWidth: 400),
            trailing: SideRailState(isExpanded: false, isPinned: true, width: 340, minimumWidth: 260, maximumWidth: 440),
            mainMinimumWidth: 360
        )
        let encoded = original.encodeJSON()
        #expect(!encoded.isEmpty)
        let decoded = SideRailLayout.decodeJSON(encoded)
        #expect(decoded == original)

        let outOfRangeJSON = #"{"leading":{"isExpanded":true,"isPinned":false,"width":999,"minimumWidth":220,"maximumWidth":400},"trailing":{"isExpanded":true,"isPinned":true,"width":10,"minimumWidth":260,"maximumWidth":440},"mainMinimumWidth":360}"#
        let clamped = SideRailLayout.decodeJSON(outOfRangeJSON)
        #expect(clamped.leading.width == 400)
        #expect(clamped.trailing.width == 260)

        let fallback = SideRailLayout(mainMinimumWidth: 410)
        #expect(SideRailLayout.decodeJSON("", fallback: fallback) == fallback)
        #expect(SideRailLayout.decodeJSON("{bad json", fallback: fallback) == fallback)
    }

    @MainActor
    @Test(arguments: [
        SideRailLayout(
            leading: SideRailState(isExpanded: true, isPinned: true, width: 200),
            trailing: SideRailState(isExpanded: true, isPinned: true, width: 220)
        ),
        SideRailLayout(
            leading: SideRailState(isExpanded: true, isPinned: false, width: 200),
            trailing: SideRailState(isExpanded: true, isPinned: false, width: 220)
        ),
        SideRailLayout(
            leading: SideRailState(isExpanded: false, isPinned: true, width: 200),
            trailing: SideRailState(isExpanded: false, isPinned: false, width: 220)
        ),
    ])
    func shellRendersAcrossDockedOverlayAndHiddenStates(_ initial: SideRailLayout) throws {
        let shell = ThemedSample(theme: .helms) {
            SideRailShell(
                layout: .constant(initial),
                leadingTitle: "Rooms",
                trailingTitle: "Inspector",
                leading: { Text("Rooms content") },
                main: { Text("Main stage") },
                trailing: { Text("Inspector content") }
            )
        }
        .frame(width: 960, height: 320)
        let renderer = ImageRenderer(content: shell)
        renderer.scale = 1
        let image = try #require(renderer.cgImage)
        #expect(image.width == 960)
        #expect(image.height == 320)
    }
}
