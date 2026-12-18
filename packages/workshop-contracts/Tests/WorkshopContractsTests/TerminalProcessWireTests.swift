import Foundation
import Testing
import WorkshopContracts

struct TerminalProcessWireTests {
    @Test func scopedRunsAndCombinedBytesSurviveRoundTrip() throws {
        let project = WorkshopProcessScope(projectID: "fixture")
        let worktree = WorkshopProcessScope(projectID: project.projectID, worktreePath: "trees/one")
        #expect(Set([project, worktree]).count == 2)
        let run = WorkshopProcessRunDescriptor(
            runID: "run", origin: .shell, initiatingSurface: "Terminal Wall", revision: 3,
            command: "sh", lifecycle: .running, startedAt: "2026-12-17T00:00:00Z",
            scope: worktree, sourceRevision: "1.2.3"
        )
        let bytes = Data([0x1B, 0x5B, 0x41, 0xE2, 0x82])
        let frame = WorkshopProcessByteFrame(
            runID: run.id, seq: 7, channel: .ptyCombined,
            dataBase64: bytes.base64EncodedString(), timestamp: run.startedAt
        )
        let decoded = try JSONDecoder().decode(
            WorkshopProcessRunDescriptor.self, from: JSONEncoder().encode(run)
        )
        let output = try JSONDecoder().decode(
            WorkshopProcessByteFrame.self, from: JSONEncoder().encode(frame)
        )
        #expect(decoded == run)
        #expect(decoded.scope == worktree)
        #expect(decoded.sourceRevision == "1.2.3")
        #expect(output.runID == run.id)
        #expect(output.channel.rawValue == "ptyCombined")
        #expect(output.decodedData == bytes)
    }

    @Test func legacyRunsDoNotInheritAnActiveWorktree() throws {
        let payload = Data("""
        {"runID":"old","origin":"shell","initiatingSurface":"Processes","revision":1,
         "command":"sh","lifecycle":"exited","startedAt":"2026-12-16T00:00:00Z"}
        """.utf8)
        let descriptor = try JSONDecoder().decode(WorkshopProcessRunDescriptor.self, from: payload)
        #expect(descriptor.id == "old")
        #expect(descriptor.scope == nil)
        #expect(descriptor.sourceRevision == nil)
        #expect(descriptor.lifecycle.isFinished)
    }
}
