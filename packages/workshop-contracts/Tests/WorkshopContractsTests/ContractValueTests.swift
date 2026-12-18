import WorkshopContracts
import Foundation
import Testing

private func descriptor(id: String = "fixture", contract: String = "ade/fixture@0.1", version: String = "1.0.0",
                        features: [String] = ["use"]) -> ProviderDescriptor {
    ProviderDescriptor(id: id, contract: contract, version: version, features: features)
}

struct AssistantCommandsTests {
    private func entry(_ id: String = "open-tests", name: String = "Open tests", feature: String = "tests",
                       contract: String = "ade/tests@0.1", revision: Int = 1,
                       status: AssistantCommands.Availability = .ready) -> AssistantCommands.Entry {
        .init(id: id, name: name, feature: feature, contract: contract, revision: revision, status: status)
    }

    @Test func identifiersAcceptOnlyLowercaseDashedWords() {
        #expect(AssistantCommands.identifier("open-tests-2"))
        for bad in ["", "Open", "open--tests", "-open", "open-", "open tests", "ö", String(repeating: "a", count: 129)] {
            #expect(!AssistantCommands.identifier(bad), "\(bad)")
        }
    }

    @Test func entriesValidateEveryField() {
        #expect(entry().valid)
        #expect(!entry("Bad").valid)
        #expect(!entry(name: " ").valid)
        #expect(!entry(feature: "tab\u{7}").valid)
        #expect(!entry(contract: "no-version").valid)
        #expect(!entry(revision: -1).valid)
    }

    @Test func catalogMatchesSlashTermsAcrossIdNameAndFeature() throws {
        let catalog = AssistantCommands.Catalog(entries: [entry(), entry("run-build", name: "Run build", feature: "build")])
        #expect(catalog.valid)
        #expect(catalog.contract == AssistantCommands.contract)
        #expect(catalog.matching("/").map(\.id) == ["open-tests", "run-build"])
        #expect(catalog.matching("/OPEN tests").map(\.id) == ["open-tests"])
        #expect(catalog.matching("/build").map(\.id) == ["run-build"])
        #expect(catalog.matching("/nothing").isEmpty)
        #expect(catalog.matching("open").isEmpty, "Only a slash starts a command search")
        let duplicate = AssistantCommands.Catalog(entries: [entry(), entry()])
        #expect(!duplicate.valid)
        #expect(duplicate.matching("/").isEmpty)
        let invalid = AssistantCommands.Catalog(entries: [entry(revision: -1)])
        #expect(!invalid.valid)
        let tooMany = AssistantCommands.Catalog(entries: (0...100).map { entry("cmd-\($0)") })
        #expect(!tooMany.valid)
        let decoded = try JSONDecoder().decode(AssistantCommands.Catalog.self, from: JSONEncoder().encode(catalog))
        #expect(decoded == catalog)
    }

    @Test func deliveryFollowsOnlyTheDeclaredPhaseOrder() {
        func delivery(_ phase: AssistantCommands.Delivery.Phase, correlation: String = "c1") -> AssistantCommands.Delivery {
            .init(correlation: correlation, audience: "team", reference: "main", phase: phase)
        }
        #expect(delivery(.accepted).valid)
        #expect(delivery(.accepted).following)
        #expect(delivery(.reviewing).following)
        #expect(!delivery(.paused).following)
        #expect(!delivery(.complete).following)
        #expect(delivery(.reviewing).follows(delivery(.accepted), action: ""))
        #expect(delivery(.reviewing).follows(delivery(.accepted), action: "check"))
        #expect(!delivery(.reviewing).follows(delivery(.accepted), action: "pause"))
        #expect(delivery(.complete).follows(delivery(.reviewing), action: "check"))
        #expect(delivery(.paused).follows(delivery(.accepted), action: "pause"))
        #expect(delivery(.paused).follows(delivery(.reviewing), action: "pause"))
        #expect(!delivery(.paused).follows(delivery(.reviewing), action: ""))
        #expect(delivery(.reviewing).follows(delivery(.paused), action: "resume"))
        #expect(!delivery(.reviewing).follows(delivery(.paused), action: "check"))
        #expect(!delivery(.accepted).follows(delivery(.complete), action: ""))
        #expect(!delivery(.reviewing).follows(delivery(.accepted, correlation: "c2"), action: ""))
        #expect(!delivery(.reviewing, correlation: " ").follows(delivery(.accepted), action: ""))
        #expect(!delivery(.reviewing).follows(delivery(.accepted, correlation: ""), action: ""))
        let selection = AssistantCommands.Selection(turn: "t", product: "p", action: "a", revision: 2)
        #expect(selection.revision == 2 && selection.turn == "t" && selection.product == "p" && selection.action == "a")
    }
}

struct BindingTreeTests {
    @Test func mountsResolvesAndHonoursDisabledAncestors() throws {
        var tree = BindingTree<String>()
        try tree.mount(descriptor(id: "root", contract: "ade/root@0.1"), under: nil, value: "root")
        try tree.mount(descriptor(id: "child", contract: "ade/child@0.1"), under: "ade/root@0.1", value: "child")
        #expect(tree.resolve("ade/child@0.1", feature: "use") == "child")
        #expect(tree.resolve("ade/child@0.1", feature: "other") == nil)
        #expect(tree.resolve("ade/missing@0.1", feature: "use") == nil)
        #expect(tree.resolve("ade/child@0.1", feature: "use", disabled: ["root"]) == nil, "A disabled parent hides its child")
        #expect(tree.resolve("ade/root@0.1", feature: "use", disabled: ["child"]) == "root", "Siblings keep their bindings")
        #expect(tree.descriptor(for: "ade/child@0.1")?.id == "child")
        #expect(tree.descriptor(for: "ade/none@0.1") == nil)
    }

    @Test func refusesIncompatibleDuplicateAndOrphanBindings() throws {
        var tree = BindingTree<Int>()
        #expect(throws: BindingIssue.incompatible) { try tree.mount(descriptor(id: ""), under: nil, value: 1) }
        #expect(throws: BindingIssue.incompatible) { try tree.mount(descriptor(version: ""), under: nil, value: 1) }
        #expect(throws: BindingIssue.incompatible) { try tree.mount(descriptor(contract: "no-version"), under: nil, value: 1) }
        #expect(throws: BindingIssue.incompatible) { try tree.mount(descriptor(features: []), under: nil, value: 1) }
        #expect(throws: BindingIssue.unknownParent) { try tree.mount(descriptor(), under: "ade/none@0.1", value: 1) }
        try tree.mount(descriptor(), under: nil, value: 1)
        #expect(throws: BindingIssue.duplicate) { try tree.mount(descriptor(), under: nil, value: 2) }
    }

    @Test func replacementKeepsTheParentAndRequiresEveryOldFeature() throws {
        var tree = BindingTree<String>()
        try tree.mount(descriptor(id: "root", contract: "ade/root@0.1"), under: nil, value: "root")
        try tree.mount(descriptor(id: "a", contract: "ade/child@0.1", features: ["use"]), under: "ade/root@0.1", value: "a")
        try tree.replace(descriptor(id: "b", contract: "ade/child@0.1", features: ["use", "more"]), value: "b")
        #expect(tree.resolve("ade/child@0.1", feature: "more") == "b")
        #expect(tree.resolve("ade/child@0.1", feature: "use", disabled: ["root"]) == nil)
        #expect(throws: BindingIssue.incompatible) {
            try tree.replace(descriptor(id: "c", contract: "ade/child@0.1", features: ["more"]), value: "c")
        }
        #expect(throws: BindingIssue.incompatible) {
            try tree.replace(descriptor(id: "d", contract: "ade/absent@0.1"), value: "d")
        }
        #expect(throws: BindingIssue.incompatible) {
            try tree.replace(descriptor(id: "", contract: "ade/child@0.1", features: ["use", "more"]), value: "e")
        }
        #expect(tree.resolve("ade/child@0.1", feature: "use") == "b", "A refused replacement keeps the old value")
    }
}

struct DirectoryContractTests {
    @Test func requestsValidateAgainstTheirDescriptor() throws {
        let projects = descriptor(contract: DirectoryContract.projects, features: ["list"])
        try Request(id: "r1", contract: DirectoryContract.projects, op: "list", params: ProjectQuery())
            .validate(for: projects, operation: "list")
        for request in [Request(id: "", contract: DirectoryContract.projects, op: "list", params: ProjectQuery()),
                        Request(id: "r", contract: DirectoryContract.accounts, op: "list", params: ProjectQuery()),
                        Request(id: "r", contract: DirectoryContract.projects, op: "drop", params: ProjectQuery())] {
            #expect(throws: BindingIssue.incompatible) { try request.validate(for: projects, operation: "list") }
        }
        #expect(throws: BindingIssue.incompatible) {
            try Request(id: "r", contract: DirectoryContract.projects, op: "drop", params: ProjectQuery())
                .validate(for: projects, operation: "drop")
        }
        #expect(DirectoryContract.assignments == "ade/project-accounts@0.1")
    }

    @Test func assignmentProposalsRejectMixedOrRepeatedChanges() throws {
        let change = Assignment(projectID: "p1", accountID: "a1", role: .primary)
        let proposal = try AssignmentProposal(revision: 0, accountID: "a1", changes: [change])
        let decoded = try JSONDecoder().decode(AssignmentProposal.self, from: JSONEncoder().encode(proposal))
        #expect(decoded == proposal)
        for (revision, account, changes) in [(-1, "a1", [change]), (0, "", [change]), (0, "a1", []),
                                             (0, "a2", [change]), (0, "a1", [change, change]),
                                             (0, "a1", [Assignment(projectID: "", accountID: "a1", role: .off)])] {
            #expect(throws: BindingIssue.incompatible) {
                try AssignmentProposal(revision: revision, accountID: account, changes: changes)
            }
        }
        let forged = #"{"revision":0,"accountID":"a1","changes":[{"projectID":"p1","accountID":"a2","role":"attached"}]}"#
        #expect(throws: BindingIssue.incompatible) { try JSONDecoder().decode(AssignmentProposal.self, from: Data(forged.utf8)) }
    }

    @Test func summariesKeepTheirDisplayFields() {
        let project = ProjectSummary(id: "p", name: "Project", branch: "main")
        let account = AccountSummary(id: "a", name: "Account", provider: "github", target: "cli", limited: true)
        let reply = DirectoryReply(id: "r", entries: [project])
        #expect(reply.entries == [project] && reply.id == "r")
        #expect(account.limited && account.provider == "github" && account.target == "cli")
        #expect(AccountQuery(provider: "github", target: "cli").target == "cli")
    }
}

struct MenuRegistryTests {
    private let provider = descriptor(id: "notes", contract: MenuRegistry<Int>.contract, features: ["contribute"])

    @Test func registersAllowlistedActionsPerSlot() throws {
        var registry = MenuRegistry<Int>()
        try registry.register(provider, items: [
            MenuContribution(id: "notes.open", slot: .project, title: "Open notes", command: "open"),
            MenuContribution(id: "notes.share", slot: .team, title: "Share", command: "share")
        ], allowed: ["open": 1, "share": 2])
        #expect(registry.actions(for: .project).map(\.command) == [1])
        #expect(registry.actions(for: .team).map(\.id) == ["notes.share"])
        #expect(registry.actions(for: .account).isEmpty)
        #expect(registry.actions(for: .project, disabled: ["notes"]).isEmpty)
        #expect(throws: BindingIssue.duplicate) {
            try registry.register(provider, items: [MenuContribution(id: "notes.open", slot: .project, title: "Again", command: "open")],
                                  allowed: ["open": 1])
        }
    }

    @Test func refusesUnboundOrForeignContributions() {
        var registry = MenuRegistry<Int>()
        let bad: [(ProviderDescriptor, MenuContribution)] = [
            (descriptor(id: "notes", contract: "ade/other@0.1", features: ["contribute"]),
             MenuContribution(id: "notes.open", slot: .project, title: "Open", command: "open")),
            (descriptor(id: "notes", contract: MenuRegistry<Int>.contract, features: ["use"]),
             MenuContribution(id: "notes.open", slot: .project, title: "Open", command: "open")),
            (provider, MenuContribution(id: "other.open", slot: .project, title: "Open", command: "open")),
            (provider, MenuContribution(id: "notes.open", slot: .project, title: "", command: "open")),
            (provider, MenuContribution(id: "notes.open", slot: .project, title: "Open", command: "delete"))
        ]
        for (descriptor, item) in bad {
            #expect(throws: BindingIssue.incompatible) { try registry.register(descriptor, items: [item], allowed: ["open": 1]) }
        }
        #expect(registry.actions(for: .project).isEmpty)
    }
}

struct ProjectExtensionTests {
    private func manifest(name: String = "Notes", version: String = "1.2.3", features: [String] = ["contribute"],
                          panel: String = "ade/panel@0.1", menuID: String = "notes.open", command: String = "open",
                          slot: MenuContribution.Slot = .team, access: [ProjectExtension.Access] = [.reviewMetadata],
                          files: [String] = ["Notes.swift", "notes.json"]) -> ProjectExtension.Manifest {
        .init(name: name, provider: descriptor(id: "notes", contract: MenuRegistry<String>.contract, version: version, features: features),
              panel: panel, menu: MenuContribution(id: menuID, slot: slot, title: "Open notes", command: command),
              access: access, files: files)
    }

    @Test func acceptsAWellFormedManifest() {
        let ext = ProjectExtension(project: "app", manifest: manifest(), mode: .additional, revision: 0)
        #expect(ext.valid)
        #expect(ext.id == "notes")
        #expect(ext.contract == ProjectExtension.contractID)
    }

    @Test func refusesEachMalformedField() {
        let bad: [ProjectExtension] = [
            .init(project: "App", manifest: manifest(), mode: .off, revision: 0),
            .init(project: "app", manifest: manifest(), mode: .off, revision: -1),
            .init(project: "app", manifest: manifest(name: " "), mode: .off, revision: 0),
            .init(project: "app", manifest: manifest(version: "1.2"), mode: .off, revision: 0),
            .init(project: "app", manifest: manifest(version: "1.x.3"), mode: .off, revision: 0),
            .init(project: "app", manifest: manifest(features: ["contribute", "run"]), mode: .off, revision: 0),
            .init(project: "app", manifest: manifest(panel: "ade/panel@0.3"), mode: .off, revision: 0),
            .init(project: "app", manifest: manifest(slot: .project), mode: .off, revision: 0),
            .init(project: "app", manifest: manifest(menuID: "notes.other"), mode: .off, revision: 0),
            .init(project: "app", manifest: manifest(access: [.linkedDiff, .linkedDiff]), mode: .off, revision: 0),
            .init(project: "app", manifest: manifest(files: []), mode: .off, revision: 0),
            .init(project: "app", manifest: manifest(files: ["a.swift", "a.swift"]), mode: .off, revision: 0),
            .init(project: "app", manifest: manifest(files: ["run.sh"]), mode: .activity, revision: 0),
            .init(project: "app", manifest: manifest(files: [String(repeating: "a", count: 70) + ".swift"]), mode: .off, revision: 0)
        ]
        for item in bad { #expect(!item.valid, "\(item.manifest)") }
    }
}

struct RegistrationContractTests {
    @Test func profileValuesAndDocumentSnapshots() throws {
        let id = Registration.ExternalID(issuer: "github", subject: "42")
        let connection = Registration.Connection(id: id, handle: "octo", suggestedName: "Octo", details: [.init("plan", "free")])
        let profile = Registration.Profile(id: UUID(), name: "Octo", fields: [.init("team", "core")], accounts: [connection])
        #expect(profile.fields.first?.id == "team")
        let receipt = Registration.Receipt(id: "r", revision: 1, profile: profile)
        #expect(receipt.profile == profile)
        let change = Registration.Change(.create(name: "Octo", fields: [], using: id), revision: 0)
        #expect(change.action == .create(name: "Octo", fields: [], using: id))
        let assertion = Registration.Assertion(id: "a", purpose: .link(profile.id), account: connection)
        #expect(assertion.purpose == .link(profile.id))
        #expect(Registration.Consent(purpose: .signIn, selection: "octo").selection == "octo")
        #expect(Registration.Provider(id: "github", name: "GitHub").name == "GitHub")
        let snapshot = DocumentStorage.Snapshot(version: "v1", value: 3)
        #expect(snapshot.version == "v1" && snapshot.value == 3)
    }
}

struct ReviewBriefTests {
    private func field(_ kind: ReviewBrief.Kind, source: String = "brief-source", name: String = "Brief",
                       revision: Int = 1, included: Bool = true) -> ReviewBrief.Field {
        .init(kind: kind, source: kind == .criterion ? source : source + "-focus", name: name, label: "Label",
              text: "Text", revision: revision, included: included)
    }

    @Test func validatesFieldsAndDerivedText() {
        let criterion = field(.criterion)
        #expect(criterion.id == .criterion)
        #expect(criterion.control == "brief-criterion")
        #expect(criterion.line == "Label · Text")
        #expect(criterion.selecting(false).included == false)
        #expect(ReviewBrief(project: "app", reference: "main", editable: false, fields: [criterion]).valid)
        let invalid: [ReviewBrief] = [
            .init(project: "App", reference: "main", editable: false, fields: [criterion]),
            .init(project: "app", reference: " main", editable: false, fields: [criterion]),
            .init(project: "app", reference: "main", editable: false, fields: []),
            .init(project: "app", reference: "main", editable: false, fields: [criterion, criterion]),
            .init(project: "app", reference: "main", editable: false, fields: [field(.criterion, name: "two\nlines")]),
            .init(project: "app", reference: "main", editable: false, fields: [field(.criterion, revision: -1)])
        ]
        for brief in invalid { #expect(!brief.valid) }
    }

    @Test func matchesOnlyReadyCatalogEntriesAtTheSameRevision() {
        let brief = ReviewBrief(project: "app", reference: "main", editable: false, fields: [field(.criterion)])
        func catalog(_ status: AssistantCommands.Availability = .ready, revision: Int = 1) -> AssistantCommands.Catalog {
            .init(entries: [.init(id: "brief-source", name: "Brief", feature: "review", contract: "ade/review@0.1",
                                  revision: revision, status: status)])
        }
        #expect(brief.matches(project: "app", catalog: catalog()))
        #expect(!brief.matches(project: "other", catalog: catalog()))
        #expect(!brief.matches(project: "app", catalog: catalog(.disabled)))
        #expect(!brief.matches(project: "app", catalog: catalog(revision: 2)))
        #expect(!brief.matches(project: "app", catalog: .init(entries: [])))
    }

    @Test func followsAppendsAndEditableToggles() {
        let first = ReviewBrief(project: "app", reference: "main", editable: false, fields: [field(.criterion)])
        #expect(first.follows(nil, from: "brief-source", action: "add"))
        #expect(!first.follows(nil, from: "other", action: "add"))
        #expect(!first.follows(nil, from: "brief-source", action: "brief-criterion"))
        let second = ReviewBrief(project: "app", reference: "main", editable: false,
                                 fields: [field(.criterion), field(.focus)])
        #expect(second.follows(first, from: "brief-source-focus", action: "add"))
        let moved = ReviewBrief(project: "app", reference: "other", editable: false,
                                fields: [field(.criterion), field(.focus)])
        #expect(!moved.follows(first, from: "brief-source-focus", action: "add"))
        let editable = ReviewBrief(project: "app", reference: "main", editable: true, fields: [field(.criterion)])
        let toggled = ReviewBrief(project: "app", reference: "main", editable: true, fields: [field(.criterion, included: false)])
        #expect(toggled.follows(editable, from: "anything", action: "brief-criterion"))
        #expect(!toggled.follows(editable, from: "anything", action: "brief-focus"))
        #expect(!first.follows(editable, from: "anything", action: "brief-criterion"))
        let invalid = ReviewBrief(project: "App", reference: "main", editable: false, fields: [field(.criterion)])
        #expect(!invalid.follows(nil, from: "brief-source", action: "add"))
        #expect(!first.follows(invalid, from: "brief-source", action: "add"))
    }
}

struct TagContractTests {
    private struct Tags: TagsSPI {
        let descriptor = ProviderDescriptor(id: "tags", contract: "ade/tags@0.1", version: "1.0.0", features: ["tag"])
        func normalize(_ input: String) -> String? { TagPath(input)?.id }
        func shared(_ left: TagSnapshot, _ right: TagSnapshot) -> [String] {
            Array(Set(effective(left)).intersection(effective(right))).sorted()
        }
        func propose(_ request: Request<TagChange>, current: TagSnapshot) throws -> TagChange { request.params }
    }

    @Test func pathsNormaliseEverySegment() throws {
        let path = try #require(TagPath("Design System > ButtonGroup >  Café_2"))
        #expect(path.segments == ["design-system", "button-group", "cafe-2"])
        #expect(path.id == "design-system > button-group > cafe-2")
        #expect(path.ancestors == ["design-system", "design-system > button-group", "design-system > button-group > cafe-2"])
        #expect(TagPath("HTTPServer")?.segments == ["httpserver"])
        #expect(TagPath("a1B")?.segments == ["a1-b"])
        for bad in ["", "a >", "> a", "!!!", String(repeating: "a", count: 513), String(repeating: "a>", count: 16) + "a",
                    String(repeating: "a", count: 65)] {
            #expect(TagPath(bad) == nil, "\(bad.prefix(20))")
        }
    }

    @Test func parentsIncludeDescendantsButNotPrefixSiblings() throws {
        let design = try #require(TagPath("design"))
        let child = try #require(TagPath("design > buttons"))
        let sibling = try #require(TagPath("designer"))
        #expect(design.includes(child))
        #expect(design.includes(design))
        #expect(!child.includes(design))
        #expect(!design.includes(sibling))
        #expect(design < child && child < sibling)
    }

    @Test func effectiveTagsExpandSelectedSubtrees() throws {
        let subject = TagSubject(kind: "account", id: "a1")
        let snapshot = TagSnapshot(subject: subject, revision: 1, selected: ["Design"],
                                   options: ["design > buttons", "designer", "ops", "!!"])
        let tags = Tags()
        #expect(tags.effective(snapshot) == ["design", "design > buttons"])
        let other = TagSnapshot(subject: TagSubject(kind: "project", id: "p1"), revision: 0, selected: ["design > buttons"], options: [])
        #expect(tags.shared(snapshot, other) == ["design > buttons"])
        #expect(tags.normalize("Ops ") == "ops")
        let change = TagChange(subject: subject, revision: 2, tags: ["ops"])
        #expect(try tags.propose(Request(id: "r", contract: "ade/tags@0.1", op: "propose", params: change), current: snapshot) == change)
        #expect(tags.effective(TagSnapshot(subject: subject, revision: 0, selected: [], options: ["ops"])).isEmpty)
    }
}

struct TestEvidenceTests {
    private func evidence(project: String = "app", name: String = "unit", exitCode: Int = 0,
                          cases: [TestEvidence.Result] = [.init(id: "a", passed: true, detail: "ok")]) -> TestEvidence {
        .init(project: project, reference: "main", run: "run-1", name: name, exitCode: exitCode, cases: cases)
    }

    @Test func exitCodeMustAgreeWithFailures() {
        #expect(evidence().valid)
        #expect(evidence().failures == 0)
        let failed = evidence(exitCode: 1, cases: [.init(id: "a", passed: false, detail: "boom"), .init(id: "b", passed: true, detail: "ok")])
        #expect(failed.valid)
        #expect(failed.failures == 1)
        #expect(!evidence(exitCode: 1).valid)
        #expect(!evidence(exitCode: 0, cases: failed.cases).valid)
        #expect(!evidence(exitCode: 256, cases: failed.cases).valid)
    }

    @Test func refusesUnreadableOrUnboundedResults() {
        #expect(!evidence(project: "App").valid)
        #expect(!evidence(name: " unit").valid)
        #expect(!evidence(cases: []).valid)
        #expect(!evidence(cases: [.init(id: "a", passed: true, detail: "ok"), .init(id: "a", passed: true, detail: "ok")]).valid)
        #expect(!evidence(cases: [.init(id: "a", passed: true, detail: "line\nbreak")]).valid)
        #expect(!evidence(cases: (0...32).map { .init(id: "c\($0)", passed: true, detail: "ok") }).valid)
    }
}

struct ExtensionPointAndMarketplaceTests {
    @Test func extensionPointsRequireAPathAndMajorMinor() {
        #expect(ExtensionPoint<String, String>(contract: "ade/panel@0.3", operation: "render").valid)
        for (contract, operation) in [("ade/panel@0.03", "render"), ("ade/panel@0", "render"), ("panel@0.3", "render"),
                                      ("ade/panel", "render"), ("ade/Panel@0.3", "render"), ("ade/panel@0.3", "Render"),
                                      ("ade/panel@x.3", "render")] {
            #expect(!ExtensionPoint<String, String>(contract: contract, operation: operation).valid, "\(contract) \(operation)")
        }
        #expect(PluginReply(id: "r", value: 2).value == 2)
    }

    @Test func stableCatalogRejectsUnrepresentableComponents() {
        for version in ["1.x.0", "1.0.0-rc", "1..1", "1.0.-1", "4294967296.0.0"] {
            #expect(!Marketplace.release(version))
            #expect(!Marketplace.newer(version, than: "1.0.0"))
        }
        #expect(Marketplace.release("4294967295.0.0"))
    }

    @Test func releasesCompareNumerically() {
        #expect(Marketplace.release("10.0.1"))
        #expect(!Marketplace.release("01.0.0"))
        #expect(!Marketplace.release("1.0"))
        #expect(Marketplace.newer("1.10.0", than: "1.9.9"))
        #expect(!Marketplace.newer("1.0.0", than: "1.0.0"))
        #expect(!Marketplace.newer("2", than: "1.0.0"))
    }

    @Test func readRejectsWrongContractUnknownFieldsAndOversize() throws {
        let catalog = #"{"contract":"ade/marketplace@1","id":"notes","name":"Notes","version":"1.0.0","plugins":[{"id":"panel","name":"Panel","version":"1.0.0","author":"Me","summary":"Sum","license":"MIT","interface":"ade/panel@0.1","sections":[{"heading":"H","text":"T"}]}]}"#
        let market = try Marketplace.read(Data(catalog.utf8))
        #expect(market.plugins.first?.compatible == true)
        #expect(try Marketplace.read(market.encoded()) == market)
        #expect(throws: Marketplace.Issue.contract) {
            try Marketplace.read(Data(catalog.replacingOccurrences(of: "marketplace@1", with: "marketplace@2").utf8))
        }
        #expect(throws: Marketplace.Issue.contract) { try Marketplace.read(Data(#"{"contract":"other"}"#.utf8)) }
        #expect(throws: Marketplace.Issue.format) { try Marketplace.read(Data(#"{"contract":"ade/marketplace@1"}"#.utf8)) }
        #expect(throws: Marketplace.Issue.format) { try Marketplace.read(Data("[]".utf8)) }
        #expect(throws: Marketplace.Issue.format) {
            try Marketplace.read(Data(catalog.replacingOccurrences(of: #""name":"Notes","#, with: #""name":"Notes","run":"x","#).utf8))
        }
        #expect(throws: Marketplace.Issue.invalid) {
            try Marketplace.read(Data(catalog.replacingOccurrences(of: #""id":"notes""#, with: #""id":"helms-notes""#).utf8))
        }
        #expect(throws: Marketplace.Issue.size) { try Marketplace.read(Data(count: Marketplace.byteLimit + 1)) }
    }
}
