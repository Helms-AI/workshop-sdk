import Foundation
import SPIKernel
import Testing

@Suite("Terminal SPI contracts, ports, stream assembly, and layout planning")
struct TerminalContractsCoverageTests {
    @Test("Byte stream assembler orders frames, detects gaps, skips evicted ranges, and rejects anomalies")
    func byteStreamAssemblerLifecycleAndAnomalies() {
        var assembler = TerminalByteStreamAssembler(runID: "run-1", initialSeq: 0, maxPendingFrames: 2)
        #expect(assembler.expectedNextSeq == 1)
        #expect(assembler.pendingCount == 0)
        #expect(assembler.currentGap == nil)
        #expect(assembler.detectedGaps.isEmpty)

        // No-op skip when there is no gap
        let emptySkip = assembler.skipCurrentGapAndDrain()
        #expect(emptySkip.releasedChunks.isEmpty)
        #expect(emptySkip.gaps.isEmpty)

        let crossRun = TerminalByteFrame(
            runID: "other-run",
            seq: 1,
            channel: .ptyCombined,
            dataBase64: Data("x".utf8).base64EncodedString(),
            timestamp: "2026-12-17T00:00:00Z"
        )
        let invalidSeq = TerminalByteFrame(
            runID: "run-1",
            seq: 0,
            channel: .ptyCombined,
            dataBase64: Data("x".utf8).base64EncodedString(),
            timestamp: "2026-12-17T00:00:00Z"
        )
        let invalidB64 = TerminalByteFrame(
            runID: "run-1",
            seq: 1,
            channel: .ptyCombined,
            dataBase64: "%%%not-base64%%%",
            timestamp: "2026-12-17T00:00:00Z"
        )
        let seq3 = TerminalByteFrame(
            runID: "run-1",
            seq: 3,
            channel: .ptyCombined,
            dataBase64: Data("C".utf8).base64EncodedString(),
            timestamp: "2026-12-17T00:00:01Z"
        )
        let seq5 = TerminalByteFrame(
            runID: "run-1",
            seq: 5,
            channel: .ptyCombined,
            dataBase64: Data("E".utf8).base64EncodedString(),
            timestamp: "2026-12-17T00:00:02Z"
        )
        let seq6Overflow = TerminalByteFrame(
            runID: "run-1",
            seq: 6,
            channel: .ptyCombined,
            dataBase64: Data("F".utf8).base64EncodedString(),
            timestamp: "2026-12-17T00:00:03Z"
        )

        #expect(seq3.id == "run-1#3")
        let firstPass = assembler.ingest([crossRun, invalidSeq, invalidB64, seq3, seq3, seq5, seq6Overflow])
        #expect(firstPass.releasedChunks.isEmpty)
        #expect(firstPass.bufferedCount == 2)
        #expect(assembler.pendingSequenceNumbers == [3, 5])
        #expect(assembler.currentGap?.missingCount == 2)
        #expect(firstPass.gaps.count == 2)
        #expect(firstPass.anomalies.count == 5)

        // Skip first gap (1..2) -> releases seq 3, leaves gap at 4 before seq 5
        let skipped = assembler.skipCurrentGapAndDrain()
        #expect(skipped.releasedChunks.map(\.seq) == [3])
        #expect(skipped.releasedChunks.first?.id == "run-1#3")
        #expect(String(decoding: skipped.concatenatedBytes, as: UTF8.self) == "C")
        #expect(assembler.lastDeliveredSeq == 3)
        #expect(assembler.pendingCount == 1)

        // Deliver seq 4 -> drains 4 and buffered 5 in order
        let seq4 = TerminalByteFrame(
            runID: "run-1",
            seq: 4,
            channel: .ptyCombined,
            dataBase64: Data("D".utf8).base64EncodedString(),
            timestamp: "2026-12-17T00:00:04Z"
        )
        let drained = assembler.ingest(seq4)
        #expect(String(decoding: drained.concatenatedBytes, as: UTF8.self) == "DE")
        #expect(assembler.lastDeliveredSeq == 5)
        #expect(assembler.totalBytesReleased == 3)

        // Batch ingestion: cross-run empty, cross-run non-empty, and truncated earliestAvailableSeq gap
        let wrongDescriptor = TerminalRunDescriptor(
            runID: "wrong",
            projectID: "proj",
            paneID: "pane-1",
            origin: .shell,
            command: "sample-shell",
            workingDirectory: "/example",
            lifecycle: .running,
            startedAt: "2026-12-17T00:00:00Z"
        )
        #expect(wrongDescriptor.id == "wrong")
        let wrongEmptyBatch = TerminalReplayBatch(run: wrongDescriptor, frames: [], latestSeq: 9)
        #expect(assembler.ingest(wrongEmptyBatch).anomalies.count == 1)

        let wrongFrameBatch = TerminalReplayBatch(run: wrongDescriptor, frames: [crossRun], latestSeq: 1)
        #expect(assembler.ingest(wrongFrameBatch).anomalies.count == 1)

        let rightDescriptor = TerminalRunDescriptor(
            runID: "run-1",
            projectID: "proj",
            paneID: "pane-1",
            origin: .shell,
            command: "sample-shell",
            workingDirectory: "/example",
            lifecycle: .running,
            startedAt: "2026-12-17T00:00:00Z"
        )
        let truncatedBatch = TerminalReplayBatch(
            run: rightDescriptor,
            frames: [],
            latestSeq: 10,
            earliestAvailableSeq: 9,
            truncated: true,
            hasMore: false,
            captureSource: .osPTY
        )
        let batchResult = assembler.ingest(truncatedBatch)
        #expect(batchResult.gaps == [TerminalStreamGap(runID: "run-1", expectedSeq: 6, observedSeq: 9)])

        assembler.reset(toSeq: 10)
        #expect(assembler.lastDeliveredSeq == 10)
        #expect(assembler.pendingCount == 0)
    }

    @Test("TerminalProcessPort enforces provider and replay contracts")
    func terminalProcessPortAndReplay() throws {
        let unboundContainer = SpiContainer(
            transport: StaticDemoSpiTransport()
        )
        let unboundPort = TerminalProcessPort(container: unboundContainer)
        let spawnReq = TerminalRunSpawnRequest(
            projectID: "proj-1",
            paneID: "pane-1",
            worktreePath: "/example/wt",
            origin: .harness,
            revision: "rev-1",
            command: "sample-shell",
            args: ["-l"],
            workingDirectory: "/example",
            cols: 80,
            rows: 24,
            environment: ["TERM": "xterm-256color"]
        )
        #expect(throws: SpiProviderError.self) { _ = try unboundPort.spawn(spawnReq) }
        #expect(throws: SpiProviderError.self) { _ = try unboundPort.listRuns(projectID: "proj-1") }
        #expect(throws: SpiProviderError.self) { _ = try unboundPort.replay(runID: "r1", afterSeq: 0) }
        #expect(throws: SpiProviderError.self) {
            _ = try unboundPort.resize(TerminalResizeRequest(runID: "r1", cols: 100, rows: 30))
        }
        #expect(throws: SpiProviderError.self) {
            _ = try unboundPort.writeInput(TerminalInputRequest(runID: "r1", dataBase64: "YQ=="))
        }
        #expect(throws: SpiProviderError.self) { _ = try unboundPort.terminate(runID: "r1") }
        #expect(unboundPort.pinned(to: "missing") == nil)

        // Bound in-memory SPI transport exercising replay constraints
        let runDesc = TerminalRunDescriptor(
            runID: "run-42",
            projectID: "proj-1",
            paneID: "pane-1",
            origin: .shell,
            command: "sample-shell",
            workingDirectory: "/example",
            lifecycle: .exited,
            exitCode: 0,
            startedAt: "2026-12-17T00:00:00Z"
        )
        let frames = [
            TerminalByteFrame(
                runID: "run-42",
                seq: 1,
                channel: .stdout,
                dataBase64: Data("hello".utf8).base64EncodedString(),
                timestamp: "2026-12-17T00:00:01Z"
            ),
            TerminalByteFrame(
                runID: "run-42",
                seq: 2,
                channel: .stderr,
                dataBase64: Data("warn".utf8).base64EncodedString(),
                timestamp: "2026-12-17T00:00:02Z"
            ),
            TerminalByteFrame(
                runID: "run-42",
                seq: 3,
                channel: .stdout,
                dataBase64: Data("world!".utf8).base64EncodedString(),
                timestamp: "2026-12-17T00:00:03Z"
            )
        ]
        let descriptor = SpiProviderDescriptor(
            contract: TerminalProcessPort.contract,
            contractVersion: "1.0.0",
            id: "test.proc",
            priority: 100,
            features: ["spawn", "listRuns", "replay", "resize", "writeInput", "terminate"],
            transport: "in-process"
        )
        let transport = StaticDemoSpiTransport(handlers: [
            "test.proc": [
                "spawn": { _, _ in try SpiJsonValue.fromEncodable(runDesc) },
                "listRuns": { _, _ in .object(["runs": try SpiJsonValue.fromEncodable([runDesc])]) },
                "replay": { _, _ in
                    try SpiJsonValue.fromEncodable(
                        TerminalReplayBatch(run: runDesc, frames: frames, latestSeq: 3, captureSource: .fixture)
                    )
                },
                "resize": { _, _ in
                    try SpiJsonValue.fromEncodable(TerminalResizeResult(ok: true, runID: "run-42", cols: 90, rows: 30))
                },
                "writeInput": { _, _ in
                    try SpiJsonValue.fromEncodable(TerminalInputResult(accepted: true, bytesWritten: 2))
                },
                "terminate": { _, _ in
                    try SpiJsonValue.fromEncodable(
                        TerminalTerminateResult(runID: "run-42", alreadyFinished: true, lifecycle: .exited, exitCode: 0)
                    )
                }
            ]
        ])
        let boundContainer = SpiContainer(
            transport: transport
        )
        let boundPort = TerminalProcessPort(container: boundContainer, injectedProviders: [descriptor])
        #expect(boundPort.pinned(to: "test.proc") != nil)
        #expect(boundPort.pinned(to: "other") == nil)
        #expect(try boundPort.spawn(spawnReq).runID == "run-42")
        #expect(try boundPort.listRuns(projectID: "proj-1").count == 1)
        #expect(try boundPort.resize(TerminalResizeRequest(runID: "run-42", cols: 90, rows: 30)).ok)
        #expect(try boundPort.writeInput(TerminalInputRequest(runID: "run-42", dataBase64: "aGk=")).accepted)
        #expect(try boundPort.terminate(runID: "run-42").alreadyFinished)

        // Constrained replay: channel filter + maxBytes + maxFrames
        let byteLimited = try boundPort.replay(
            TerminalReplayRequest(runID: "run-42", afterSeq: 0, maxFrames: 5, maxBytes: 5, channels: [.stdout])
        )
        #expect(byteLimited.frames.map(\.seq) == [1])
        #expect(byteLimited.hasMore == true)

        let frameLimited = try boundPort.replay(
            TerminalReplayRequest(runID: "run-42", afterSeq: 0, maxFrames: 1)
        )
        #expect(frameLimited.frames.count == 1)
        #expect(frameLimited.hasMore == true)

        // JSON decoding of minimal TerminalReplayRequest (defaulting afterSeq)
        let decodedReq = try JSONDecoder().decode(
            TerminalReplayRequest.self,
            from: Data(#"{"runID":"run-42"}"#.utf8)
        )
        #expect(decodedReq.afterSeq == 0)
    }

    @Test("TerminalWallLayoutPort, TerminalWallTreeOps restore planning, and TerminalSurfacePort cover wire and fallback paths")
    func terminalWallLayoutAndSurfacePorts() throws {
        // Codable round-trips for viewport, attachments, preset snapshot, and resize delta
        let viewportJSON = Data(#"{"width":1200,"height":800}"#.utf8)
        let viewport = try JSONDecoder().decode(TerminalWallViewportSize.self, from: viewportJSON)
        #expect(viewport.minCols == 20)
        #expect(viewport.maxRows == 160)

        let grid = TerminalWallTreeOps.buildGrid(.twoByTwo, workingDirectory: "/workspace", worktreePath: "/workspace/wt")
        #expect(grid.id == "grid-2x2")
        let preset = TerminalWallPreset(id: "p-1", name: "Quad", projectID: "proj", gridPreset: .twoByTwo, root: grid)
        let snapshot = TerminalWallPresetSnapshot(
            preset: preset,
            savedViewport: TerminalWallViewportSize(width: 800, height: 600),
            focusedPaneID: "stale-focus",
            zoomedPaneID: "stale-zoom",
            attachments: [
                TerminalPaneAttachmentSnapshot(paneID: "pane-1", runID: "run-1", lastDeliveredSeq: 5, lastCols: 40, lastRows: 12),
                TerminalPaneAttachmentSnapshot(paneID: "pane-2", runID: nil, lastDeliveredSeq: 0)
            ],
            capturedAt: "2026-12-17T00:00:00Z"
        )
        #expect(snapshot.id == "p-1")
        let snapshotData = try JSONEncoder().encode(snapshot)
        let decodedSnapshot = try JSONDecoder().decode(TerminalWallPresetSnapshot.self, from: snapshotData)
        #expect(decodedSnapshot.attachments.first?.id == "pane-1")

        let plan = TerminalWallTreeOps.planRestore(snapshot: decodedSnapshot, into: viewport)
        #expect(plan.focusedPaneID == "pane-1")
        #expect(plan.zoomedPaneID == nil)
        #expect(plan.geometries.first?.id == "pane-1")
        #expect(!plan.resizeDeltas.isEmpty)
        let firstDelta = try #require(plan.resizeDeltas.first)
        #expect(firstDelta.id == firstDelta.paneID)
        #expect(firstDelta.didChange)
        #expect(firstDelta.resizeRequest?.runID == "run-1")
        let noRunDelta = TerminalWallResizeDelta(paneID: "pane-2", runID: nil, targetCols: 80, targetRows: 24)
        #expect(noRunDelta.resizeRequest == nil)
        #expect(plan.replayRequests == [TerminalReplayRequest(runID: "run-1", afterSeq: 5)])

        // Tree ops: close, normalizeRatios (.nan), detectGridPreset (column-oriented 2x2 & 3x2), focusNeighbor non-overlapping gap
        let closedOne = try #require(TerminalWallTreeOps.close(node: grid, paneID: "pane-4"))
        #expect(TerminalWallTreeOps.allPanes(in: closedOne).count == 3)
        #expect(TerminalWallTreeOps.detectGridPreset(in: closedOne) == nil)

        let p1 = TerminalSplitNode.pane(TerminalPaneSpec(id: "c1", title: "1", workingDirectory: "~"))
        let p2 = TerminalSplitNode.pane(TerminalPaneSpec(id: "c2", title: "2", workingDirectory: "~"))
        let p3 = TerminalSplitNode.pane(TerminalPaneSpec(id: "c3", title: "3", workingDirectory: "~"))
        let p4 = TerminalSplitNode.pane(TerminalPaneSpec(id: "c4", title: "4", workingDirectory: "~"))
        let p5 = TerminalSplitNode.pane(TerminalPaneSpec(id: "c5", title: "5", workingDirectory: "~"))
        let p6 = TerminalSplitNode.pane(TerminalPaneSpec(id: "c6", title: "6", workingDirectory: "~"))
        let col1 = TerminalSplitNode.split(id: "v1", axis: .vertical, ratio: .nan, first: p1, second: p2)
        let col2 = TerminalSplitNode.split(id: "v2", axis: .vertical, ratio: 0.99, first: p3, second: p4)
        let col3 = TerminalSplitNode.split(id: "v3", axis: .vertical, ratio: 0.01, first: p5, second: p6)
        let colTwoByTwo = TerminalSplitNode.split(id: "h-2x2", axis: .horizontal, ratio: 0.5, first: col1, second: col2)
        #expect(TerminalWallTreeOps.detectGridPreset(in: colTwoByTwo) == .twoByTwo)
        let colThreeByTwo = TerminalSplitNode.split(id: "h-3x2", axis: .horizontal, ratio: 0.33, first: col1, second: colTwoByTwo)
        #expect(TerminalWallTreeOps.detectGridPreset(in: colThreeByTwo) == .threeByTwo)
        let normalized = TerminalWallTreeOps.normalizeRatios(in: col3)
        if case .split(_, _, let clampedRatio, _, _) = normalized {
            #expect(clampedRatio == TerminalWallTreeOps.minRatio)
        }

        // Non-overlapping diagonal geometries for focusNeighbor perpendicularGap tie-breaker
        let diagonalGeos = [
            TerminalPaneGeometry(paneID: "origin", x: 0, y: 0, width: 100, height: 100, cols: 20, rows: 10),
            TerminalPaneGeometry(paneID: "far-diag", x: 110, y: 250, width: 100, height: 100, cols: 20, rows: 10),
            TerminalPaneGeometry(paneID: "near-diag", x: 110, y: 120, width: 100, height: 100, cols: 20, rows: 10)
        ]
        #expect(TerminalWallTreeOps.focusNeighbor(from: "origin", direction: .right, geometries: diagonalGeos) == "near-diag")

        // Unbound TerminalWallLayoutPort fail-open / fail-closed semantics
        let emptyContainer = SpiContainer(transport: StaticDemoSpiTransport())
        let unboundLayoutPort = TerminalWallLayoutPort(container: emptyContainer)
        #expect(unboundLayoutPort.pinned(requiring: ["listPresets"]) == nil)
        #expect(unboundLayoutPort.listPresets(projectID: "proj").first?.id == "builtin-single")
        #expect(throws: SpiProviderError.self) { _ = try unboundLayoutPort.savePreset(preset) }
        #expect(try unboundLayoutPort.deletePreset(id: "p-1") == false)
        #expect(unboundLayoutPort.proposeApplyGridPreset(.twoByOne, workingDirectory: "/example", worktreePath: "/example/wt") == nil)
        #expect(TerminalWallTreeOps.allPanes(
            in: unboundLayoutPort.applyGridPreset(.twoByOne, workingDirectory: "/example")
        ).count == 2)
        let extraSpec = TerminalPaneSpec(id: "extra", title: "Extra", workingDirectory: "/example")
        #expect(unboundLayoutPort.proposeSplitPane(in: p1, paneID: "c1", axis: .horizontal, newPane: extraSpec, splitID: "sp-1") == nil)
        let fallbackSplit = unboundLayoutPort.splitPane(in: p1, paneID: "c1", axis: .horizontal, newPane: extraSpec, splitID: "sp-1")
        #expect(TerminalWallTreeOps.allPanes(in: fallbackSplit).count == 2)
        #expect(unboundLayoutPort.closePane(in: fallbackSplit, paneID: "extra") == p1)
        #expect(unboundLayoutPort.loadActiveLayout(projectID: "proj") == nil)
        let sampleActive = TerminalWallActiveLayout(projectID: "proj", root: p1, focusedPaneID: "c1", updatedAt: "2026-12-17T00:00:00Z")
        #expect(throws: SpiProviderError.self) { _ = try unboundLayoutPort.saveActiveLayout(sampleActive, projectID: "proj") }
        #expect(try unboundLayoutPort.clearActiveLayout(projectID: "proj") == false)

        // Bound TerminalWallLayoutPort & TerminalSurfacePort
        let layoutDesc = SpiProviderDescriptor(
            contract: TerminalWallLayoutPort.contract,
            contractVersion: "1.0.0",
            id: "test.layout",
            priority: 100,
            features: [
                "listPresets", "savePreset", "deletePreset", "applyGridPreset",
                "splitPane", "closePane", "loadActiveLayout", "saveActiveLayout", "clearActiveLayout"
            ],
            transport: "in-process"
        )
        let surfaceDesc = SpiProviderDescriptor(
            contract: TerminalSurfacePort.contract,
            contractVersion: "1.0.0",
            id: "test.surface",
            priority: 100,
            features: ["capabilities", "health", "themeTokens"],
            transport: "in-process"
        )
        let caps = TerminalSurfaceCapabilities(
            providerID: "test.surface",
            engineKind: .appKitBasic,
            displayName: "Test Surface",
            version: "1.0.0",
            gpuAccelerated: false,
            supportsTrueColor: true,
            supportsTextInjection: true,
            supportsThemeSync: true
        )
        let health = TerminalSurfaceHealth(ready: true, engineKind: .appKitBasic, summary: "Ready")
        let tokens = TerminalSurfaceThemeTokens(
            themeID: "helms.default",
            backgroundHex: "#111111",
            foregroundHex: "#EEEEEE",
            cursorHex: "#00FFAA",
            selectionHex: "#334455"
        )
        let combinedTransport = StaticDemoSpiTransport(handlers: [
            "test.layout": [
                "listPresets": { _, _ in .object(["presets": try SpiJsonValue.fromEncodable([preset])]) },
                "savePreset": { _, _ in try SpiJsonValue.fromEncodable(preset) },
                "deletePreset": { _, _ in .object(["deleted": .bool(true), "id": .string("p-1")]) },
                "applyGridPreset": { _, _ in try SpiJsonValue.fromEncodable(p1) },
                "splitPane": { _, _ in try SpiJsonValue.fromEncodable(fallbackSplit) },
                "closePane": { _, _ in .object(["remaining": try SpiJsonValue.fromEncodable(p1)]) },
                "loadActiveLayout": { _, params in
                    if params["projectID"] == .string("null-proj") {
                        return .null
                    }
                    if params["projectID"] == .string("direct-proj") {
                        return try SpiJsonValue.fromEncodable(sampleActive)
                    }
                    return .object(["layout": try SpiJsonValue.fromEncodable(sampleActive)])
                },
                "saveActiveLayout": { _, _ in try SpiJsonValue.fromEncodable(sampleActive) },
                "clearActiveLayout": { _, _ in .object(["cleared": .bool(true)]) }
            ],
            "test.surface": [
                "capabilities": { _, _ in try SpiJsonValue.fromEncodable(caps) },
                "health": { _, _ in try SpiJsonValue.fromEncodable(health) },
                "themeTokens": { _, _ in try SpiJsonValue.fromEncodable(tokens) }
            ]
        ])
        let boundContainer = SpiContainer(transport: combinedTransport)
        let boundLayout = TerminalWallLayoutPort(container: boundContainer, injectedProviders: [layoutDesc])
        #expect(boundLayout.pinned(requiring: ["listPresets", "saveActiveLayout"]) != nil)
        #expect(boundLayout.listPresets(projectID: "proj").count == 1)
        #expect(try boundLayout.savePreset(preset).id == "p-1")
        #expect(try boundLayout.deletePreset(id: "p-1"))
        #expect(boundLayout.applyGridPreset(.oneByOne, workingDirectory: "/example", worktreePath: "/example/wt") == p1)
        #expect(boundLayout.splitPane(in: p1, paneID: "c1", axis: .horizontal, newPane: extraSpec, splitID: "sp-1") == fallbackSplit)
        #expect(boundLayout.closePane(in: fallbackSplit, paneID: "extra") == p1)
        #expect(boundLayout.loadActiveLayout(projectID: "proj") == sampleActive)
        #expect(boundLayout.loadActiveLayout(projectID: "direct-proj") == sampleActive)
        #expect(boundLayout.loadActiveLayout(projectID: "null-proj") == nil)
        #expect(try boundLayout.saveActiveLayout(sampleActive, projectID: "proj") == sampleActive)
        #expect(try boundLayout.clearActiveLayout(projectID: "proj"))

        let unboundSurface = TerminalSurfacePort(container: emptyContainer)
        #expect(throws: SpiProviderError.self) { _ = try unboundSurface.capabilities() }
        #expect(throws: SpiProviderError.self) { _ = try unboundSurface.health() }
        #expect(throws: SpiProviderError.self) { _ = try unboundSurface.themeTokens(themeID: "helms.default") }

        let boundSurface = TerminalSurfacePort(container: boundContainer, injectedProviders: [surfaceDesc])
        #expect(try boundSurface.capabilities() == caps)
        #expect(try boundSurface.health() == health)
        #expect(try boundSurface.themeTokens(themeID: "helms.default") == tokens)
    }

    @Test func snapshotDecodingDefaultsAndResizeDeltaChanges() throws {
        // Default lastDeliveredSeq when omitted from JSON.
        let minimalAttachment = try JSONDecoder().decode(
            TerminalPaneAttachmentSnapshot.self,
            from: Data(#"{"paneID":"pane-1"}"#.utf8)
        )
        #expect(minimalAttachment.lastDeliveredSeq == 0)

        // Default attachments array when omitted from JSON.
        let spec = TerminalPaneSpec(id: "pane-1", title: "Shell 1", launchKind: .shell, workingDirectory: "/example")
        let preset = TerminalWallPreset(id: "p-min", name: "Min", projectID: "proj", root: .pane(spec))
        let presetData = try JSONEncoder().encode(preset)
        let presetJSON = String(decoding: presetData, as: UTF8.self)
        let snapshotJSON = #"{"preset":\#(presetJSON),"savedViewport":{"width":800,"height":600}}"#
        let decodedSnap = try JSONDecoder().decode(
            TerminalWallPresetSnapshot.self,
            from: Data(snapshotJSON.utf8)
        )
        #expect(decodedSnap.attachments.isEmpty)

        // Resize delta reports didChange == true when rows differ even if cols match.
        let rowOnlyDelta = TerminalWallResizeDelta(
            paneID: "pane-1",
            runID: "run-1",
            previousCols: 80,
            previousRows: 24,
            targetCols: 80,
            targetRows: 30
        )
        #expect(rowOnlyDelta.didChange == true)

        let unchangedDelta = TerminalWallResizeDelta(
            paneID: "pane-1",
            runID: "run-1",
            previousCols: 80,
            previousRows: 24,
            targetCols: 80,
            targetRows: 24
        )
        #expect(unchangedDelta.didChange == false)

        // Semver wildcard minor expansion and isolated collection execution.
        #expect(SpiSemver.satisfies("1.2.3", range: "1.*") == true)
        let contributor = try JSONDecoder().decode(
            SpiCollectionContributor.self,
            from: Data(#"{"id":"a","ok":true}"#.utf8)
        )
        let isolated = SpiCollection.executeIsolated(contributors: [contributor])
        #expect(isolated.successIds == ["a"])

        // Restore planning with an attachment missing saved dimensions, plus focused/zoomed/runID.
        let restoreSnapshot = TerminalWallPresetSnapshot(
            preset: preset,
            savedViewport: TerminalWallViewportSize(width: 800, height: 600),
            focusedPaneID: "pane-1",
            zoomedPaneID: "pane-1",
            attachments: [
                TerminalPaneAttachmentSnapshot(paneID: "pane-1", runID: "run-1", lastDeliveredSeq: 2, lastCols: nil, lastRows: nil)
            ]
        )
        let restorePlan = TerminalWallTreeOps.planRestore(
            snapshot: restoreSnapshot,
            into: TerminalWallViewportSize(width: 1000, height: 700)
        )
        #expect(restorePlan.attachments.count == 1)
        #expect(restorePlan.focusedPaneID == "pane-1")
        #expect(restorePlan.zoomedPaneID == "pane-1")
        #expect(restorePlan.replayRequests.count == 1)

        // Semver wildcard variations.
        #expect(SpiSemver.satisfies("1.2.3", range: "1.x") == true)
        #expect(SpiSemver.satisfies("1.2.3", range: "1.2.*") == true)
        #expect(SpiSemver.satisfies("2.0.0", range: "1.*") == false)

        // Replay batch with invalid base64 frame hits fallback byte count branch in applyReplayConstraints.
        let badFrame = TerminalByteFrame(
            runID: "run-gap",
            seq: 1,
            channel: .stdout,
            dataBase64: "!!!not-base64!!!",
            timestamp: "2026-12-18T00:00:01Z"
        )
        let badBatch = TerminalReplayBatch(
            run: TerminalRunDescriptor(
                runID: "run-gap",
                projectID: "proj",
                paneID: "pane-1",
                origin: .shell,
                command: "/bin/zsh",
                workingDirectory: "/example",
                lifecycle: .running,
                startedAt: "2026-12-18T00:00:00Z"
            ),
            frames: [badFrame],
            latestSeq: 1
        )
        let procDesc = SpiProviderDescriptor(
            contract: TerminalProcessPort.contract, contractVersion: "1.0.0", id: "bad-proc",
            features: ["replay"], transport: "injected"
        )
        let procContainer = SpiContainer(
            providers: [procDesc],
            pins: [TerminalProcessPort.contract: procDesc.id],
            transport: StaticDemoSpiTransport(defaultHandlers: [
                "replay": { _, _ in try SpiJsonValue.fromEncodable(badBatch) }
            ])
        )
        let badPort = TerminalProcessPort(container: procContainer)
        let limited = try badPort.replay(
            TerminalReplayRequest(runID: "run-gap", afterSeq: 0, maxBytes: 4)
        )
        #expect(limited.hasMore == true)
        let unchanged = try badPort.replay(
            TerminalReplayRequest(runID: "run-gap", afterSeq: 0, channels: [.stdout])
        )
        #expect(unchanged.frames.count == 1)

        // Replay batch with evicted earliest seq triggers gap detection without crashing.
        let runDesc = TerminalRunDescriptor(
            runID: "run-gap",
            projectID: "proj",
            paneID: "pane-1",
            origin: .shell,
            command: "/bin/zsh",
            workingDirectory: "/example",
            lifecycle: .running,
            startedAt: "2026-12-18T00:00:00Z"
        )
        var assembler = TerminalByteStreamAssembler(runID: "run-gap")
        let gapBatch = TerminalReplayBatch(
            run: runDesc,
            frames: [
                TerminalByteFrame(
                    runID: "run-gap",
                    seq: 6,
                    channel: .stdout,
                    dataBase64: Data("hi".utf8).base64EncodedString(),
                    timestamp: "2026-12-18T00:00:01Z"
                )
            ],
            latestSeq: 6,
            earliestAvailableSeq: 5
        )
        let gapResult = assembler.ingest(gapBatch)
        #expect(!gapResult.gaps.isEmpty)
    }
}
