import Foundation
import Testing
import WorkshopContracts

struct ProjectionTests {
    private func roundTrip<T: Codable>(_ value: T) throws -> T {
        try JSONDecoder().decode(T.self, from: JSONEncoder().encode(value))
    }

    @Test func descriptorsRemainCompatibleWithLegacyFrames() throws {
        let legacy = Data(#"{"spiVersion":"0.2","id":"notes","contract":"example/notes@1","version":"1.0.0","transport":"injected","features":["list"]}"#.utf8)
        let descriptor = try JSONDecoder().decode(ProviderDescriptor.self, from: legacy)
        #expect(descriptor.backing == .live)
        #expect(try roundTrip(descriptor) == descriptor)
        let snapshot = CacheStorage.Snapshot(updated: Date(timeIntervalSince1970: 100), value: PublishedData.Artwork(icons: [:]))
        let decoded = try roundTrip(snapshot)
        #expect(decoded.updated == snapshot.updated)
        #expect(decoded.value.icons.isEmpty)
        let avatar = Registration.Avatar(sha256: String(repeating: "a", count: 64), mime: "image/png")
        #expect(try roundTrip(avatar) == avatar)
        #expect(SettingsSectionID.voice.id == "voice")
    }

    @Test func processHistoryOnlyProjectsSuppliedData() throws {
        #expect(WorkshopProcessOrigin.allCases.map(\.displayName) == ["Shell", "Harness", "Build", "Test", "Plugin", "Sandbox", "Remote"])
        #expect(!WorkshopProcessLifecycle.running.isFinished)
        #expect(WorkshopProcessLifecycle.cancelled.isFinished)
        let run = WorkshopProcessRunDescriptor(runID: "old", origin: .test, initiatingSurface: "Tests", revision: 1,
                                                command: "test", lifecycle: .exited, exitCode: 0, startedAt: "2026-01-01T00:00:00Z")
        let frame = WorkshopProcessByteFrame(runID: run.id, seq: 2, channel: .stdout, dataBase64: "aGk=", timestamp: run.startedAt)
        let batch = WorkshopProcessReplayBatch(run: run, frames: [frame], latestSeq: 2)
        #expect(try roundTrip(batch) == batch)
        #expect(frame.id == "old#2")
        let line = WorkshopProcessDecodedLine(number: 1, channel: .stdout, text: "hi", isStructuredRecord: false)
        #expect(line.id == 1)
        let record = WorkshopPluginMaintenanceRecord(trigger: .pluginDisable, action: "Disable", pluginID: "notes",
                                                      outcome: .simulated, detail: "Preview", timestamp: run.startedAt)
        #expect(try roundTrip(record) == record)
        #expect(record.formattedSummary() == "[Disable] notes · simulated — Preview")
        let global = WorkshopPluginMaintenanceRecord(trigger: .startup, action: "Check", outcome: .completed, detail: "", timestamp: run.startedAt)
        #expect(global.formattedSummary() == "[Check] startup · completed")
    }

    @Test func contributionsKeepDeclaredOwners() throws {
        let stage = WorkshopPluginStageContribution(id: "notes.editor", pluginID: "notes", title: "Notes",
                                                    iconSystemName: "note", breadcrumbLabel: "Notes", shortcutKey: "n")
        let slash = WorkshopPluginSlashCommandContribution(command: "/note", pluginID: "notes", summary: "Open notes")
        #expect(slash.id == "/note")
        let manifest = WorkshopPluginManifest(id: "notes", name: "Notes", version: "1.0.0",
                                              tier: .externalPublic, stages: [stage], slashCommands: [slash])
        #expect(try roundTrip(manifest) == manifest)
        #expect(manifest.stages.first?.pluginID == manifest.id)
        #expect(manifest.slashCommands.first?.pluginID == manifest.id)
    }

    @Test func identityValidationExplainsFailures() {
        func validate(_ name: String?, handle: String = "sample", repo: String = "notes") throws -> ADEBusCanonicalIdentity {
            try ADEBusAdmissionGate.admit(name: name, operatorHandle: handle, operatorName: "", repository: repo,
                                          kind: .agent, policy: .init(maxLength: 5))
        }
        #expect(throws: ADEBusAdmissionError.missingName) { try validate(nil) }
        #expect(throws: ADEBusAdmissionError.missingOperatorHandle) { try validate("Sam", handle: " ") }
        #expect(throws: ADEBusAdmissionError.missingRepository) { try validate("Sam", repo: "!") }
        #expect(throws: ADEBusAdmissionError.invalidName(.tooLong(max: 5))) { try validate("Longer") }
        #expect(ADENameableValidator.slugify(" One---Two!! ") == "one-two")
        #expect(ADENameGeneratorRequest().style == .callsign)
        let failures: [ADEBusAdmissionError] = [.missingName, .missingOperatorHandle, .missingRepository,
                                                .invalidName(.empty), .invalidName(.noAlphanumericContent), .invalidName(.tooLong(max: 5))]
        #expect(Set(failures.compactMap(\.errorDescription)).count == failures.count)
        let message = ADEBusRoomMessage(id: "a", from: "sample", room: "notes", subject: "Review", body: "Hello", addressed: true)
        #expect(message.addressed)
    }

    @Test func panelEventsAreBoundToTheirActualControl() throws {
        let card = PluginPanel.Card(handle: "@sam", rows: [.init(id: "work", label: "Work", status: .init(.ok, "Ready"))],
                                     contacts: [.mention])
        let member = PluginPanel.Option(id: "sam", label: "Sam", detail: "Editor", card: card)
        let root = PluginPanel.Node("list", .section("Options"), children: [
            .init("state", .toggle("Enable", false)),
            .init("user", .choice(prompt: "Name", options: [member], action: "Select")),
            .init("query", .search(prompt: "Find", query: "", options: [member], action: "Invite")),
        ])
        let panel = PluginPanel(revision: 1, root: root)
        #expect(panel.contract == PluginPanel.latestID)
        #expect(panel.accepts(.init(control: "state", revision: 1, input: .change(true))))
        #expect(!panel.accepts(.init(control: "state", revision: 1, input: .change(false))))
        #expect(!panel.accepts(.init(control: "state", revision: 1, input: .press)))
        #expect(panel.accepts(.init(control: "user", revision: 1, input: .choose("sam"))))
        #expect(!panel.accepts(.init(control: "user", revision: 1, input: .choose("other"))))
        let contact = PluginPanel.Input.contact(option: "sam", kind: .mention, subject: "Help", body: "Hello")
        #expect(panel.accepts(.init(control: "query", revision: 1, input: contact)))
        #expect(!panel.accepts(.init(control: "user", revision: 1, input: contact)))
        #expect(!PluginPanel(revision: 1, root: .init("zero", .section(" "), children: [root])).valid)
        #expect(!PluginPanel(revision: 1, root: .init("one", .row, children: [root, root])).valid)
        let stale = String(decoding: try JSONEncoder().encode(panel), as: UTF8.self)
            .replacingOccurrences(of: "@0.3", with: "@0.1")
        #expect(try !JSONDecoder().decode(PluginPanel.self, from: Data(stale.utf8)).valid)
    }
}
