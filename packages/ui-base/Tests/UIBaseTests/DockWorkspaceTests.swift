import Foundation
import Testing
import UIBase

struct DockWorkspaceTests {
    @Test(arguments: [DockLocation.leading, .trailing, .bottom])
    func oneClaimPerEdge(_ edge: DockLocation) throws {
        var workspace = DockWorkspace<String>()
        workspace.reconcile([.init("first", at: edge)])
        workspace.resize(edge, to: 460)
        #expect(workspace.size(edge, default: 400) == 460)
        workspace.reconcile([.init("first", at: edge), .init("second", at: edge)])
        #expect(workspace.group(at: edge).selection == "second")
        #expect(workspace.size(edge, default: 400) == 460)
        workspace.select("first", at: edge)
        #expect(workspace.group(at: edge).selection == "first")
        let data = try JSONEncoder().encode(workspace.preferences)
        var restored = DockWorkspace<String>(preferences: try JSONDecoder().decode(DockPreferences<String>.self, from: data))
        restored.reconcile([.init("second", at: edge), .init("first", at: edge)])
        #expect(restored.group(at: edge).selection == "first")
        restored.reconcile([.init("second", at: edge)])
        #expect(!restored.group(at: edge).showsTabs)
        #expect(restored.size(edge, default: 400) == 460)
        restored.reconcile([])
        #expect(restored.size(edge, default: 400) == nil)
        restored.reconcile([.init("new", at: edge)])
        #expect(restored.size(edge, default: 400) == 460)
        #expect(restored.group(at: edge).selection == "new")
    }

    @Test func moveBetweenEdgesAndRejectDuplicateClaims() {
        var workspace = DockWorkspace<Int>()
        workspace.reconcile([.init(1, at: .leading), .init(2, at: .trailing)])
        workspace.resize(.leading, to: 440)
        workspace.resize(.trailing, to: 510)
        workspace.reconcile([.init(1, at: .trailing), .init(2, at: .trailing), .init(1, at: .leading)])
        #expect(workspace.group(at: .leading).items.isEmpty)
        #expect(workspace.group(at: .trailing).selection == 1)
        workspace.select(55, at: .trailing)
        workspace.resize(.trailing, to: .infinity)
        workspace.resize(.trailing, to: -1)
        #expect(workspace.size(.trailing, default: 400) == 510)
        #expect(workspace.group(at: .trailing).selection == 1)
        workspace.reconcile([.init(1, at: .floating), .init(2, at: .trailing)])
        #expect(workspace.group(at: .floating).items == [1])
        #expect(workspace.size(.floating, default: 300) == nil)
        #expect(workspace.group(at: .trailing).selection == 2)
        #expect(workspace.size(.bottom, default: 300) == nil)
        workspace.reconcile([.init(1, at: .bottom)])
        #expect(workspace.size(.bottom, default: 300) == 300)
    }
}
