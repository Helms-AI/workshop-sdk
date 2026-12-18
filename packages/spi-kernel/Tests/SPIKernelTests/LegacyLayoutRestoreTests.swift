import SPIKernel
import Testing

@Suite("Legacy layout restore")
struct LegacyLayoutRestoreTests {
    @Test func legacyLayoutWithoutAttachmentsDoesNotReplayRuns() throws {
        let root = TerminalWallTreeOps.buildGrid(.oneByOne, workingDirectory: "sample")
        let preset = TerminalWallPreset(id: "single", name: "Single", root: root)
        let saved = TerminalWallViewportSize(width: 800, height: 508)
        let snapshot = try SpiJsonValue.object([
            "preset": payload(preset), "savedViewport": payload(saved)
        ]).decode(TerminalWallPresetSnapshot.self)
        let taller = TerminalWallViewportSize(width: saved.width, height: saved.height + saved.cellHeight)
        let plan = TerminalWallTreeOps.planRestore(snapshot: snapshot, into: taller)
        #expect(plan.attachments.isEmpty)
        #expect(plan.replayRequests.isEmpty)
        #expect(plan.resizeDeltas.count == 1)
        let delta = try #require(plan.resizeDeltas.first)
        #expect(delta.didChange)
        #expect(delta.previousCols == delta.targetCols)
        #expect(delta.previousRows == delta.targetRows - 1)
        #expect(delta.resizeRequest == nil)
    }

    @Test func legacyAttachmentReplaysFromTheBeginning() throws {
        let root = TerminalWallTreeOps.buildGrid(.oneByOne, workingDirectory: "sample")
        let preset = TerminalWallPreset(id: "single", name: "Single", root: root)
        let saved = TerminalWallViewportSize(width: 800, height: 508)
        let attachment = try SpiJsonValue.object([
            "paneID": .string(root.id), "runID": .string("run")
        ]).decode(TerminalPaneAttachmentSnapshot.self)
        let snapshot = TerminalWallPresetSnapshot(preset: preset, savedViewport: saved, attachments: [attachment])
        let plan = TerminalWallTreeOps.planRestore(snapshot: snapshot, into: saved)
        #expect(plan.resizeDeltas.isEmpty)
        #expect(plan.replayRequests == [TerminalReplayRequest(runID: "run", afterSeq: 0)])
    }
}
