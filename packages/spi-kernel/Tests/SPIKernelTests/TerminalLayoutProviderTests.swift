import Foundation
import SPIKernel
import Testing

@Suite("Terminal layout provider interoperability")
struct TerminalLayoutProviderTests {
    private let storageFeatures = ["loadActiveLayout", "saveActiveLayout", "clearActiveLayout"]
    private let root = TerminalWallTreeOps.buildGrid(.oneByOne, workingDirectory: "/project")

    private func provider(_ id: String, features: [String], priority: Int = 10) -> SpiProviderDescriptor {
        SpiProviderDescriptor(
            contract: TerminalWallLayoutPort.contract, contractVersion: "1.0.0",
            id: id, priority: priority, features: features, transport: "static"
        )
    }

    @Test func pinningStorageKeepsReadsAndWritesOnTheSameProvider() throws {
        let readOnly = provider("reader", features: ["loadActiveLayout"], priority: 100)
        let writable = provider("store", features: storageFeatures)
        let layout = TerminalWallActiveLayout(projectID: "destination", root: root, updatedAt: "revision")
        let transport = StaticDemoSpiTransport(handlers: [
            writable.id: [
                "saveActiveLayout": { _, fields in
                    let incoming = try SpiJsonValue.object(fields).decode(TerminalWallActiveLayout.self)
                    #expect(incoming == layout)
                    return .object(fields)
                },
                "loadActiveLayout": { _, fields in
                    #expect(fields["projectID"] == .string("destination"))
                    return .object(["layout": try SpiJsonValue.fromEncodable(layout)])
                },
                "clearActiveLayout": { _, fields in
                    .object(["cleared": .bool(fields["projectID"] == .string("destination"))])
                }
            ]
        ])
        let catalog = TerminalWallLayoutPort(
            container: SpiContainer(transport: transport), injectedProviders: [readOnly, writable]
        )
        #expect(catalog.activePlan().selected == [readOnly])
        #expect(catalog.pinned(requiring: []) == nil)
        #expect(catalog.pinned(requiring: ["savePreset"]) == nil)
        let bound = try #require(catalog.pinned(requiring: storageFeatures))
        #expect(bound.activePlan(requiredFeatures: ["loadActiveLayout"]).selected == [writable])
        let draft = TerminalWallActiveLayout(projectID: "source", root: root, updatedAt: layout.updatedAt)
        #expect(try bound.saveActiveLayout(draft, projectID: "destination") == layout)
        #expect(bound.loadActiveLayout(projectID: "destination") == layout)
        #expect(try bound.clearActiveLayout(projectID: "destination"))
        #expect(try bound.clearActiveLayout(projectID: "other") == false)
    }

    @Test func emptyAndLegacyRepliesKeepTheirDistinctMeaning() throws {
        let legacy = TerminalWallActiveLayout(projectID: "legacy", root: root, updatedAt: "revision")
        let empty = TerminalWallActiveLayout(projectID: "empty", tabs: [], activeTabID: nil, updatedAt: "revision")
        let transport = StaticDemoSpiTransport(defaultHandlers: [
            "loadActiveLayout": { _, fields in
                switch fields["projectID"] {
                case .string("legacy"):
                    return .object([
                        "root": try SpiJsonValue.fromEncodable(legacy.root), "tabs": .array([]),
                        "projectID": .string("legacy"), "updatedAt": .string(legacy.updatedAt)
                    ])
                case .string("empty"): return try SpiJsonValue.fromEncodable(empty)
                case .string("missing"): return .null
                case .string("deleted"): return .object(["layout": .null])
                default: return .object(["tabs": .array([])])
                }
            }
        ])
        let port = TerminalWallLayoutPort(
            container: SpiContainer(transport: transport), injectedProviders: [provider("legacy", features: storageFeatures)]
        )
        #expect(port.loadActiveLayout(projectID: "legacy") == legacy)
        let decoded = try #require(port.loadActiveLayout(projectID: "empty"))
        #expect(decoded == empty)
        #expect(TerminalWallTreeOps.detectGridPreset(in: decoded.root) == .oneByOne)
        #expect(decoded.focusedPaneID == nil)
        #expect(decoded.zoomedPaneID == nil)
        for key in ["missing", "deleted", "malformed"] {
            #expect(port.loadActiveLayout(projectID: key) == nil)
        }
    }

    @Test func offlineMutationProposalsDoNotAuthorizeLocalEdits() throws {
        let container = SpiContainer(transport: StaticDemoSpiTransport())
        let port = TerminalWallLayoutPort(container: container, injectedProviders: [])
        let next = TerminalPaneSpec(id: "new", title: "Build", workingDirectory: "/project")
        let draft = TerminalWallActiveLayout(root: root)
        let preset = TerminalWallPreset(id: "profile", name: "Build", root: root)
        #expect(throws: SpiProviderError.self) { _ = try port.savePreset(preset) }
        #expect(throws: SpiProviderError.self) { _ = try port.saveActiveLayout(draft, projectID: "p") }
        #expect(try port.clearActiveLayout(projectID: "p") == false)
        #expect(port.proposeApplyGridPreset(.twoByOne, workingDirectory: "/project") == nil)
        #expect(port.proposeSplitPane(in: root, paneID: root.id, axis: .horizontal, newPane: next) == nil)
        let pair = port.applyGridPreset(.twoByOne, workingDirectory: "/project")
        #expect(TerminalWallTreeOps.detectGridPreset(in: pair) == .twoByOne)
        let split = port.splitPane(in: root, paneID: root.id, axis: .vertical, newPane: next)
        #expect(TerminalWallTreeOps.detectGridPreset(in: split) == .oneByTwo)
        #expect(port.closePane(in: pair, paneID: "pane-2") == nil)
        let builtin = TerminalWallLayoutPort(
            container: SpiContainer(
                transport: StaticDemoSpiTransport()
            )
        )
        #expect(builtin.closePane(in: pair, paneID: "pane-2") == root)
    }

    @Test func authorizedLayoutProposalsPreserveScopeAndProviderGeometry() throws {
        let next = TerminalPaneSpec(id: "new", title: "Build", workingDirectory: "/project")
        let proposed = TerminalSplitNode.split(
            id: "provider", axis: .horizontal, ratio: 0.7, first: root, second: .pane(next)
        )
        let transport = StaticDemoSpiTransport(defaultHandlers: [
            "applyGridPreset": { _, fields in
                #expect(fields["worktreePath"] == .string("/feature"))
                #expect(fields["workingDirectory"] == .string("/project"))
                #expect(fields["gridPreset"] == .string("twoByOne"))
                return try SpiJsonValue.fromEncodable(proposed)
            },
            "splitPane": { _, fields in
                #expect(fields["splitID"] == .string("provider"))
                #expect(try fields["newPane"]?.decode(TerminalPaneSpec.self) == next)
                return try SpiJsonValue.fromEncodable(proposed)
            }
        ])
        let port = TerminalWallLayoutPort(
            container: SpiContainer(transport: transport),
            injectedProviders: [provider("planner", features: ["applyGridPreset", "splitPane"])]
        )
        #expect(port.proposeApplyGridPreset(
            .twoByOne, workingDirectory: "/project", worktreePath: "/feature"
        ) == proposed)
        #expect(port.proposeSplitPane(
            in: root, paneID: root.id, axis: .horizontal, newPane: next, splitID: "provider"
        ) == proposed)
    }

    @Test func equivalentGridsRecognizedAcrossBothColumnGroupings() {
        func join(_ first: TerminalSplitNode, _ second: TerminalSplitNode) -> TerminalSplitNode {
            .split(id: "group-\(first.id)", axis: .horizontal, ratio: 0.4, first: first, second: second)
        }
        func column(_ number: Int) -> TerminalSplitNode {
            let top = TerminalPaneSpec(id: "\(number)-top", title: "Top", workingDirectory: "/project")
            let bottom = TerminalPaneSpec(id: "\(number)-bottom", title: "Bottom", workingDirectory: "/project")
            return .split(id: "\(number)", axis: .vertical, ratio: 0.6, first: .pane(top), second: .pane(bottom))
        }
        let first = column(1)
        let last = column(3)
        let pair = join(first, column(2))
        #expect(TerminalWallTreeOps.detectGridPreset(in: pair) == .twoByTwo)
        #expect(TerminalWallTreeOps.detectGridPreset(in: join(pair, last)) == .threeByTwo)
        #expect(TerminalWallTreeOps.detectGridPreset(in: join(first, join(column(2), last))) == .threeByTwo)
        #expect(TerminalWallTreeOps.detectGridPreset(in: join(join(first, root), last)) == nil)
    }

    @Test func asymmetricRowsDoNotMasqueradeAsACompleteGrid() {
        func stacked(_ top: TerminalSplitNode, _ bottom: TerminalSplitNode) -> TerminalSplitNode {
            .split(id: "rows", axis: .vertical, ratio: 0.6, first: top, second: bottom)
        }
        let pair = TerminalWallTreeOps.buildGrid(.twoByOne, workingDirectory: "/project")
        let last = TerminalPaneSpec(id: "third", title: "Last", workingDirectory: "/project")
        let wide = TerminalSplitNode.split(id: "wide", axis: .horizontal, ratio: 0.65, first: pair, second: .pane(last))
        #expect(TerminalWallTreeOps.detectGridPreset(in: stacked(wide, root)) == nil)
        #expect(TerminalWallTreeOps.detectGridPreset(in: stacked(root, pair)) == nil)
        #expect(TerminalWallTreeOps.detectGridPreset(in: stacked(pair, root)) == nil)
    }

    @Test func directionalFocusResolvesTiesIndependentlyOfTraversalOrder() {
        func pane(_ id: String, x: Double, y: Double, extent: Double) -> TerminalPaneGeometry {
            TerminalPaneGeometry(paneID: id, x: x, y: y, width: extent, height: extent, cols: 8, rows: 4)
        }
        let source = pane("source", x: 0, y: 0, extent: 100)
        func assertClosest(
            _ expected: TerminalPaneGeometry, over other: TerminalPaneGeometry, direction: TerminalFocusDirection = .right
        ) {
            for candidates in [[expected, other], [other, expected]] {
                let focused = TerminalWallTreeOps.focusNeighbor(
                    from: source.paneID, direction: direction, geometries: [source] + candidates
                )
                #expect(focused == expected.paneID)
            }
        }
        assertClosest(pane("wider", x: 110, y: 30, extent: 70), over: pane("narrow", x: 110, y: 0, extent: 20))
        assertClosest(pane("centered", x: 110, y: 40, extent: 20), over: pane("edge", x: 110, y: 0, extent: 20))
        assertClosest(pane("near", x: 110, y: 115, extent: 30), over: pane("far", x: 110, y: 150, extent: 20))
        assertClosest(pane("closer", x: 110, y: 115, extent: 20), over: pane("offset", x: 110, y: 115, extent: 40))
        assertClosest(pane("upper", x: 110, y: -35, extent: 20), over: pane("lower", x: 110, y: 115, extent: 20))
        assertClosest(pane("left", x: 0, y: 110, extent: 50), over: pane("right", x: 50, y: 110, extent: 50), direction: .down)
    }
}
