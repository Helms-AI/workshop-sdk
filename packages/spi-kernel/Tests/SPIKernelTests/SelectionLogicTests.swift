import SPIKernel
import Testing

@Suite("Offline selection and validation")
struct SelectionLogicTests {
    @Test func rootExamples() {
        #expect(ProjectRootDeriver.derive(from: [" "]).sampleCount == 0)
        #expect(ProjectRootDeriver.derive(from: ["/a/b/code/project/"]).rootDirectory == "/a/b/code")
        #expect(ProjectRootDeriver.derive(from: ["/a/b/c/d"]).rootDirectory == "/a/b")
        #expect(ProjectRootDeriver.derive(from: ["~/demo"]).rootDirectory == "~")
        #expect(ProjectRootDeriver.derive(from: ["/a/b", "/a/b"]).rootDirectory == "/a")
        #expect(ProjectRootDeriver.derive(from: ["/a/b/c", "/a/d/e"]).ownerScopedLayout)
        #expect(ProjectRootDeriver.derive(from: ["/a", "/b"]).confidence == .low)
    }

    @Test func settingValidation() {
        func valid(_ kind: SettingsControlKind, _ value: SpiJsonValue) -> Bool {
            let control = SettingsFieldControl(
                kind: kind, options: [.init(value: .string("a"), label: "A")], minimum: 0, maximum: 10
            )
            let field = SettingsSchemaField(
                id: "sample", section: .general, title: "Sample", summary: "", control: control,
                defaultValue: .string("a"), scopes: [.personal]
            )
            let doc = SettingsSchemaDocument(id: "test", namespace: "test", version: "1.0.0", fields: [field])
            return SettingsSchemaPort.validateLocally(fieldID: "sample", value: value, schemas: [doc]).valid
        }
        #expect(valid(.text, .string("text")))
        #expect(!valid(.path, .int(2)))
        #expect(valid(.toggle, .bool(true)))
        #expect(!valid(.toggle, .int(1)))
        #expect(valid(.number, .int(3)))
        #expect(!valid(.number, .double(-1)))
        #expect(!valid(.number, .int(11)))
        #expect(!valid(.number, .double(.nan)))
        #expect(!valid(.choice, .string("b")))
        #expect(valid(.multiChoice, .array([.string("a")])))
        #expect(!valid(.multiChoice, .array([.string("missing")])))
        #expect(!valid(.multiChoice, .int(4)))
        #expect(valid(.action, .null))
    }

    @Test func accountRanking() {
        func account(_ id: String, _ provider: String, _ quota: Int, _ priority: Int = 1) -> AccountPoolEntry {
            AccountPoolEntry(accountID: id, providerID: provider, displayName: id, priority: priority, remainingQuotaPercent: quota)
        }
        let entries = [
            account("a", "local", 0), account("b", "local", 40), account("c", "local", 40),
            account("d", "local", 40, 2), account("e", "remote", 90),
        ]
        func run(
            _ provider: String, local: Bool = false, prefer: Bool = true,
            mode: AccountCrossProviderMode = .pauseForReview
        ) -> AccountFailoverSimulationResult {
            let policy = AccountContinuationPolicy(preferSameProviderFirst: prefer, crossProviderMode: mode)
            return AccountPoolPort.evaluateFailover(
                pool: .init(projectID: "p", entries: entries, continuationPolicy: policy),
                request: .init(projectID: "p", exhaustedAccountIDs: [], currentProviderID: provider, localOnlyTurn: local)
            )
        }
        #expect(run("local").selectedAccountID == "b")
        #expect(run("local", local: true).selectedAccountID == "b")
        #expect(run("missing", local: true).exhausted)
        #expect(run("local", prefer: false).pausedForReview)
        #expect(run("missing", mode: .sameProviderOnly).exhausted)
        #expect(run("local", prefer: false, mode: .sameProviderOnly).selectedAccountID == "b")
        #expect(run("local", prefer: false, mode: .permittedHistory).selectedAccountID == "e")
        #expect(run("remote", prefer: false).switchedProvider == false)
    }
}
