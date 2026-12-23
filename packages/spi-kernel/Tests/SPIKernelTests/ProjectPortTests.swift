import Foundation
import SPIKernel
import Testing

private typealias Handler = @Sendable (SpiProviderDescriptor, [String: SpiJsonValue]) throws -> SpiJsonValue

private struct BrokenTransport: SpiTransport {
    func invoke(descriptor: SpiProviderDescriptor, op: String, params: [String: SpiJsonValue]) throws -> SpiWireResponse {
        throw CocoaError(.fileNoSuchFile)
    }
}

private func descriptor(_ contract: String, _ id: String, _ features: [String], version: String = "1.1.0") -> SpiProviderDescriptor {
    SpiProviderDescriptor(
        contract: contract, contractVersion: version, id: id, priority: id == "first" ? 200 : 100, features: features,
        transport: "static"
    )
}

private func catalog(_ handlers: [String: [String: Handler]]) -> SpiContainer {
    SpiContainer(transport: StaticDemoSpiTransport(handlers: handlers))
}

private func json(_ text: String) throws -> SpiJsonValue {
    try JSONDecoder().decode(SpiJsonValue.self, from: Data(text.utf8))
}

private func code(_ body: () throws -> Void) -> String? {
    do { try body(); return nil } catch let error as SpiProviderError { return error.code } catch { return "\(error)" }
}

private let untouched: Handler = { _, _ in
    Issue.record("The provider was called")
    return .null
}

@Suite("Project sources (@helms-ai/project-source@1)")
struct ProjectSourcePortTests {
    private static let features = ["capabilities", "wizardSteps", "create", "adopt"]
    private let request = ProjectSourceRequest(requestID: "request-1", answers: [
        ProjectWizardAnswer(fieldID: "name", value: .text("App")), ProjectWizardAnswer(fieldID: "remote", value: .toggle(true)),
    ])

    private func port(_ handlers: [String: [String: Handler]]) -> ProjectSourcePort {
        ProjectSourcePort(container: catalog(handlers), injectedProviders: handlers.keys.map {
            descriptor(ProjectSourcePort.contract, $0, Self.features, version: "1.0.0")
        })
    }

    private func steps(_ text: String) throws -> [ProjectWizardStep] {
        let reply = try json("{\"steps\":\(text)}")
        return try port(["first": ["wizardSteps": { _, _ in reply }]]).wizardSteps(.new, providerID: "first")
    }

    @Test func aBrokenSourceDoesNotHideTheOthers() {
        let port = port([
            "first": ["capabilities": { _, _ in throw SpiProviderError(code: "DENIED", message: "No") }],
            "second": ["capabilities": { _, _ in
                try json(#"{"sourceID":"github","displayName":"GitHub","kinds":["new","existing"],"requiresAccount":true,"later":1}"#)
            }],
        ])
        #expect(port.sources() == [ProjectSourceListing(providerID: "second", source: ProjectSourceDescription(
            sourceID: "github", displayName: "GitHub", kinds: [.new, .existing], requiresAccount: true
        ))])
        #expect(port.sources().map(\.id) == ["second"])
    }

    @Test func aChoiceNeedsNoDefault() throws {
        let choice = #"{"id":"x","control":"choice","label":"X","required":true,"options":[{"value":"a","label":"A"}]}"#
        #expect(try steps(#"[{"id":"a","title":"A","fields":[\#(choice)]}]"#)[0].fields[0].control
            == .choice(options: [.init(value: "a", label: "A")]))
    }

    @Test func withNoSourceAFolderCanStillBeAdopted() throws {
        let port = ProjectSourcePort(container: SpiContainer(), injectedProviders: [])
        #expect(port.sources() == [ProjectSourcePort.builtIn])
        #expect(try port.wizardSteps(.existing, providerID: "builtin") == ProjectSourcePort.builtInSteps)
        #expect(try port.wizardSteps(.new, providerID: "builtin").isEmpty)
        #expect(code { _ = try port.adopt(request, providerID: "builtin") } == "UNBOUND")
    }

    @Test func everyControlSurvivesTheWire() throws {
        let fields: [ProjectWizardField] = [
            .init(id: "name", label: "Name", isRequired: true, control: .text(placeholder: "my-app", defaultValue: "app", maxLength: 100)),
            .init(id: "folder", label: "Folder", isRequired: true, control: .folder(mustExist: false, defaultValue: "/tmp")),
            .init(id: "visibility", label: "Visibility", isRequired: true, control: .choice(options: [
                .init(value: "private", label: "Private"),
                .init(value: "public", label: "Public", detail: "Anyone", disabledReason: "Not allowed"),
            ], defaultValue: "private")),
            .init(id: "remote", label: "GitHub", isRequired: false, help: "Optional", control: .toggle(defaultValue: false)),
            .init(id: "account", label: "Account", isRequired: true,
                  visibleWhen: .init(fieldID: "remote", equals: .toggle(true)), control: .scmAccount),
            .init(id: "owner", label: "Owner", isRequired: true, control: .scmOrganization(accountField: "account")),
            .init(id: "repository", label: "Repository", isRequired: true, control: .scmRepository(accountField: "account")),
            .init(id: "template", label: "Template", isRequired: true, control: .projectTemplate),
        ]
        let sent = [ProjectWizardStep(id: "details", title: "Details", summary: "About it", fields: fields)]
        let port = port(["first": ["wizardSteps": { _, params in
            #expect(params["kind"] == .string("new"))
            return .object(["steps": try .fromEncodable(sent)])
        }]])
        #expect(try port.wizardSteps(.new, providerID: "first") == sent)
        #expect(sent[0].fields[2].control == .choice(options: [
            .init(value: "private", label: "Private"),
            .init(value: "public", label: "Public", detail: "Anyone", disabledReason: "Not allowed"),
        ], defaultValue: "private"))
        #expect(ProjectWizardOption(value: "private", label: "Private").id == "private")
    }

    @Test(arguments: [
        // An unknown control
        #"[{"id":"a","title":"A","fields":[{"id":"x","control":"slider","label":"X","required":true}]}]"#,
        // Two steps with one ID
        #"[{"id":"a","title":"A","fields":[]},{"id":"a","title":"B","fields":[]}]"#,
        // Two fields with one ID, in different steps
        #"[{"id":"a","title":"A","fields":[{"id":"x","control":"scm-account","label":"X","required":true}]},{"id":"b","title":"B","fields":[{"id":"x","control":"scm-account","label":"X","required":true}]}]"#,
        // A condition on a field in a later step
        #"[{"id":"a","title":"A","fields":[{"id":"x","control":"scm-account","label":"X","required":true,"visibleWhen":{"fieldID":"y","equals":true}}]},{"id":"b","title":"B","fields":[{"id":"y","control":"toggle","label":"Y","required":true,"defaultValue":true}]}]"#,
        // An account field that is not an account
        #"[{"id":"a","title":"A","fields":[{"id":"x","control":"project-template","label":"X","required":true},{"id":"y","control":"scm-organization","label":"Y","required":true,"accountField":"x"}]}]"#,
        // A default that is not an option
        #"[{"id":"a","title":"A","fields":[{"id":"x","control":"choice","label":"X","required":true,"options":[],"defaultValue":"z"}]}]"#,
        // A blank label
        #"[{"id":"a","title":"A","fields":[{"id":"x","control":"scm-account","label":" ","required":true}]}]"#,
    ])
    func stepsThatCannotWorkAreRefused(text: String) {
        #expect(code { _ = try steps(text) } == "INVALID_RESPONSE")
    }

    @Test func tooManyStepsOrFieldsAreRefused() {
        let step = { (id: Int, fields: String) in #"{"id":"s\#(id)","title":"S","fields":[\#(fields)]}"# }
        let seven = "[" + (0..<7).map { step($0, "") }.joined(separator: ",") + "]"
        #expect(code { _ = try steps(seven) } == "INVALID_RESPONSE")
        let fields = (0..<9).map { #"{"id":"f\#($0)","control":"scm-account","label":"F","required":true}"# }.joined(separator: ",")
        #expect(code { _ = try steps("[\(step(0, fields))]") } == "INVALID_RESPONSE")
    }

    @Test func requestsGoOnlyToThePickedSource() throws {
        let draft = ProjectDraft(name: "App", localPath: "/tmp/app", defaultBranch: "main", remoteURL: "https://h/o/app", owner: "o")
        let port = port([
            "first": ["create": untouched, "adopt": untouched],
            "second": ["create": { [request] _, params in
                #expect(try SpiJsonValue.object(params).decode(ProjectSourceRequest.self) == request)
                return try .fromEncodable(ProjectSourceResult(project: draft, warnings: ["Slow"]))
            }, "adopt": { _, _ in try .fromEncodable(ProjectSourceResult(project: draft)) }],
        ])
        #expect(try port.create(request, providerID: "second") == ProjectSourceResult(project: draft, warnings: ["Slow"]))
        #expect(try port.adopt(request, providerID: "second").project == draft)
        #expect(code { _ = try port.create(request, providerID: "gone") } == "UNBOUND")
    }

    @Test func aRequestThatBreaksTheContractIsNeverSent() {
        let port = port(["first": ["create": untouched]])
        let answer = ProjectWizardAnswer(fieldID: "name", value: .text("App"))
        for bad in [
            ProjectSourceRequest(requestID: "short", answers: []),
            ProjectSourceRequest(requestID: "request-1", answers: [answer, answer]),
            ProjectSourceRequest(requestID: "request-1", answers: (0..<65).map { .init(fieldID: "f\($0)", value: .toggle(true)) }),
        ] {
            #expect(code { _ = try port.create(bad, providerID: "first") } == "INVALID_PARAMS")
        }
    }

    @Test(arguments: [("", "/tmp/app", "main"), ("App", "tmp/app", "main"), ("App", "/tmp/../app", "main"), ("App", "/tmp/app", " ")])
    func aDraftTheHostCouldNotRegisterIsRefused(name: String, path: String, branch: String) {
        let port = port(["first": ["create": { _, _ in
            try .fromEncodable(ProjectSourceResult(project: ProjectDraft(name: name, localPath: path, defaultBranch: branch)))
        }]])
        #expect(code { _ = try port.create(request, providerID: "first") } == "INVALID_RESPONSE")
    }

    @Test func failuresKeepTheirMeaning() {
        let refused = port(["first": ["create": { _, _ in throw SpiProviderError(code: "CONFLICT", message: "The folder has files.") }]])
        #expect(code { _ = try refused.create(request, providerID: "first") } == "CONFLICT")
        let source = descriptor(ProjectSourcePort.contract, "first", ["capabilities", "wizardSteps"], version: "1.0.0")
        let limited = ProjectSourcePort(container: catalog(["first": ["create": untouched]]), injectedProviders: [source])
        #expect(code { _ = try limited.create(request, providerID: "first") } == "UNSUPPORTED_OP")
        let broken = ProjectSourcePort(container: SpiContainer(transport: BrokenTransport()), injectedProviders: [source])
        #expect(code { _ = try broken.wizardSteps(.new, providerID: "first") } == "UNAVAILABLE")
    }
}

@Suite("Project templates (@helms-ai/project-template@1)")
struct ProjectTemplatePortTests {
    private let listing = ProjectTemplateListing(
        providerID: "first", template: ProjectTemplate(id: "plugin", name: "Plugin", summary: "A plugin", iconSystemName: "shippingbox")
    )

    private func port(_ handlers: [String: [String: Handler]]) -> ProjectTemplatePort {
        ProjectTemplatePort(container: catalog(handlers), injectedProviders: handlers.keys.map {
            descriptor(ProjectTemplatePort.contract, $0, ["list", "render"], version: "1.0.0")
        })
    }

    private func render(_ files: [ProjectTemplateFile], templateID: String = "plugin") throws -> [ProjectTemplateFile] {
        try port(["first": ["render": { _, params in
            #expect(params == ["templateID": .string("plugin"), "projectName": .string("App")])
            return .object(["templateID": .string(templateID), "files": try .fromEncodable(files)])
        }]]).render(listing, projectName: "App")
    }

    @Test func templatesKeepTheProviderThatListedThem() {
        let port = port([
            "first": ["list": { [listing] _, _ in .object(["templates": try .fromEncodable([listing.template])]) }],
            "second": ["list": { _, _ in throw SpiProviderError(code: "UNAVAILABLE", message: "Offline") }],
        ])
        #expect(port.templates() == [listing])
    }

    @Test func emptyIsThereWhenNothingElseIs() throws {
        let port = ProjectTemplatePort(container: SpiContainer(), injectedProviders: [])
        #expect(port.templates() == [ProjectTemplatePort.empty])
        #expect(try port.render(ProjectTemplatePort.empty, projectName: "App").isEmpty)
    }

    @Test func filesArriveAsBytesWithTheirPermissions() throws {
        let files = [
            ProjectTemplateFile(path: "Sources/App/main.swift", content: "é"),
            ProjectTemplateFile(path: ".gitignore", content: "LmJ1aWxk", encoding: .base64),
            ProjectTemplateFile(path: "scripts/run.sh", content: "#!/bin/sh\n", executable: true),
        ]
        #expect(try render(files) == files)
        #expect(files.map(\.data) == [Data("é".utf8), Data(".build".utf8), Data("#!/bin/sh\n".utf8)])
        #expect(files.map(\.isExecutable) == [false, false, true])
    }

    @Test(arguments: [
        "", "/etc/passwd", "~/x", "../x", "a/../../x", "a/./b", "a//b", "a/", ".git/config", "a/.GIT/hooks/run", "a\\b", "a\nb",
        String(repeating: "a", count: 1025),
    ])
    func pathsThatLeaveTheProjectOrTouchGitAreRefused(path: String) {
        #expect(code { _ = try render([ProjectTemplateFile(path: path, content: "")]) } == "INVALID_RESPONSE")
    }

    @Test(arguments: [["README.md", "readme.md"], ["caf\u{e9}", "cafe\u{301}"], ["a", "A/b"], ["a/b/c", "a/b"]])
    func pathsThatCollideOnThisMacAreRefused(paths: [String]) {
        #expect(code { _ = try render(paths.map { ProjectTemplateFile(path: $0, content: "") }) } == "INVALID_RESPONSE")
    }

    @Test func otherRepliesThatBreakTheContractAreRefused() {
        #expect(code { _ = try render([], templateID: "other") } == "INVALID_RESPONSE")
        #expect(code { _ = try render([.init(path: "a", content: "%", encoding: .base64)]) } == "INVALID_RESPONSE")
        #expect(code { _ = try render((0...500).map { .init(path: "f\($0)", content: "") }) } == "INVALID_RESPONSE")
        let large = String(repeating: "a", count: ProjectTemplatePort.maximumContentLength + 1)
        #expect(code { _ = try render([.init(path: "a", content: large)]) } == "INVALID_RESPONSE")
    }

    @Test(arguments: ["", "  ", String(repeating: "a", count: 121)])
    func aTemplateNeedsAProjectName(name: String) {
        let port = port(["first": ["render": untouched]])
        #expect(code { _ = try port.render(listing, projectName: name) } == "INVALID_PARAMS")
    }
}

@Suite("Repository management (@helms-ai/scm-provider@1.1)")
struct SCMRepositoryManagementTests {
    private static let features = ["accounts", "organizations", "createRepository", "linkRemote"]
    private let request = SCMRepositoryCreateRequest(
        requestID: "request-1", accountID: "gh:github.com:me", owner: "Helms-AI", name: "app", description: "An app"
    )

    private func port(_ handlers: [String: [String: Handler]]) -> SCMProviderPort {
        SCMProviderPort(container: catalog(handlers), injectedProviders: handlers.keys.map {
            descriptor(SCMProviderPort.contract, $0, Self.features)
        })
    }

    private func repository(owner: String = "Helms-AI", name: String = "app", isPrivate: Bool = true) -> SCMRepositoryDescriptor {
        SCMRepositoryDescriptor(
            id: "\(owner)/\(name)", provider: .github, owner: owner, name: name, fullName: "\(owner)/\(name)",
            cloneURL: "https://github.com/\(owner)/\(name).git", isPrivate: isPrivate
        )
    }

    @Test func accountsKeepTheProviderThatOwnsThem() {
        let account = SCMAccountSummary(id: "gh:github.com:me", provider: .github, handle: "me")
        let port = port([
            "first": ["accounts": { _, _ in throw SpiProviderError(code: "DENIED", message: "No") }],
            "second": ["accounts": { _, _ in .object(["accounts": try .fromEncodable([account])]) }],
        ])
        #expect(port.accountListings() == [SCMAccountListing(providerID: "second", account: account)])
    }

    @Test func organizationsSayWhyTheyRefuse() throws {
        let port = port(["first": ["organizations": { _, params in
            #expect(params == ["accountID": .string("me")])
            return try json("""
            {"organizations":[
              {"id":"1","login":"me","kind":"user","canCreateRepository":true,"allowedVisibilities":["private","public"]},
              {"id":"2","login":"org","kind":"organization","canCreateRepository":false,"createRestriction":"sso-required"},
              {"id":"3","login":"new","kind":"enterprise","canCreateRepository":false,"createRestriction":"quota"}
            ]}
            """)
        }]])
        #expect(try port.organizations(accountID: "me", providerID: "first") == [
            SCMOrganization(id: "1", login: "me", kind: .user, canCreateRepository: true, allowedVisibilities: [.private, .public]),
            SCMOrganization(id: "2", login: "org", kind: .organization, canCreateRepository: false, createRestriction: .ssoRequired),
            SCMOrganization(id: "3", login: "new", kind: .unknown, canCreateRepository: false, createRestriction: .unknown),
        ])
    }

    @Test func aRepositoryIsPrivateUnlessSomeoneSaysOtherwise() throws {
        let port = port(["first": ["createRepository": untouched], "second": ["createRepository": { [request] _, params in
            #expect(params["visibility"] == .string("private"))
            #expect(try SpiJsonValue.object(params).decode(SCMRepositoryCreateRequest.self) == request)
            return .object(["repository": try .fromEncodable(repository())])
        }]])
        #expect(try port.createRepository(request, providerID: "second") == repository())
    }

    /// The repository exists by then, so the error has to name it.
    @Test func aRepositoryThatIsNotTheOneAskedForIsReportedByName() {
        for wrong in [repository(isPrivate: false), repository(name: "other"), repository(owner: "else")] {
            let port = port(["first": ["createRepository": { _, _ in .object(["repository": try .fromEncodable(wrong)]) }]])
            #expect {
                try port.createRepository(request, providerID: "first")
            } throws: { error in
                guard let error = error as? SpiProviderError else { return false }
                return error.code == "INVALID_RESPONSE" && error.message.contains(wrong.fullName)
            }
        }
    }

    @Test func gitHubMayReturnTheOwnerInAnotherCase() throws {
        let port = port(["first": ["createRepository": { _, _ in
            .object(["repository": try .fromEncodable(repository(owner: "helms-ai"))])
        }]])
        #expect(try port.createRepository(request, providerID: "first").owner == "helms-ai")
    }

    @Test(arguments: ["", ".", "..", "a b", "a/b", "é", String(repeating: "a", count: 101)])
    func aBadRepositoryNameIsNeverSent(name: String) {
        #expect(!SCMRepositoryCreateRequest.isValidName(name))
        let port = port(["first": ["createRepository": untouched]])
        let bad = SCMRepositoryCreateRequest(requestID: "request-1", accountID: "me", owner: "o", name: name)
        #expect(code { _ = try port.createRepository(bad, providerID: "first") } == "INVALID_PARAMS")
    }

    @Test func otherBadCreateRequestsAreNeverSent() {
        let port = port(["first": ["createRepository": untouched]])
        for bad in [
            SCMRepositoryCreateRequest(requestID: "short", accountID: "me", owner: "o", name: "app"),
            SCMRepositoryCreateRequest(requestID: "request-1", accountID: "", owner: "o", name: "app"),
            SCMRepositoryCreateRequest(requestID: "request-1", accountID: "me", owner: "", name: "app"),
            SCMRepositoryCreateRequest(
                requestID: "request-1", accountID: "me", owner: "o", name: "app", description: String(repeating: "a", count: 351)
            ),
        ] {
            #expect(code { _ = try port.createRepository(bad, providerID: "first") } == "INVALID_PARAMS")
        }
        #expect(SCMRepositoryCreateRequest.isValidName("My.app_2-x"))
    }

    @Test(arguments: ["https://github.com/o/r.git", "ssh://git@github.com/o/r", "git@github.com:o/r.git"])
    func aRemoteIsLinked(url: String) throws {
        let link = SCMRemoteLinkRequest(path: "/tmp/app", remoteURL: url, remoteName: "origin", replaceExisting: true)
        let result = SCMRemoteLinkResult(path: "/tmp/app", remoteName: "origin", remoteURL: url, previousRemoteURL: "https://h/o/old")
        let port = port(["first": ["linkRemote": { _, params in
            #expect(try SpiJsonValue.object(params).decode(SCMRemoteLinkRequest.self) == link)
            return try .fromEncodable(result)
        }]])
        #expect(try port.linkRemote(link, providerID: "first") == result)
    }

    @Test func whatIsLeftOutIsNotSent() throws {
        let port = port(["first": [
            "createRepository": { _, params in
                #expect(params["description"] == nil)
                return .object(["repository": try .fromEncodable(repository())])
            },
            "linkRemote": { _, params in
                #expect(Set(params.keys) == ["path", "remoteURL"])
                return try .fromEncodable(SCMRemoteLinkResult(path: "/tmp/app", remoteName: "origin", remoteURL: "https://h/o/r"))
            },
        ]])
        let create = SCMRepositoryCreateRequest(requestID: "request-1", accountID: "me", owner: "Helms-AI", name: "app")
        #expect(try port.createRepository(create, providerID: "first").name == "app")
        let link = SCMRemoteLinkRequest(path: "/tmp/app", remoteURL: "https://h/o/r")
        #expect(try port.linkRemote(link, providerID: "first").previousRemoteURL == nil)
    }

    @Test(arguments: [
        ("/tmp/app", "https://me:key@github.com/o/r", "origin"), ("/tmp/app", "ssh://git:key@github.com/o/r", "origin"),
        ("/tmp/app", "ext::sh -c id", "origin"), ("/tmp/app", "--upload-pack=x", "origin"), ("/tmp/app", "/tmp/other", "origin"),
        ("tmp/app", "https://github.com/o/r", "origin"), ("/tmp/app", "https://github.com/o/r", "--all"),
    ])
    func aBadLinkIsNeverSent(path: String, url: String, name: String) {
        let port = port(["first": ["linkRemote": untouched]])
        let bad = SCMRemoteLinkRequest(path: path, remoteURL: url, remoteName: name)
        #expect(code { _ = try port.linkRemote(bad, providerID: "first") } == "INVALID_PARAMS")
    }

    @Test func anOlderProviderIsNotAskedToCreate() {
        let old = descriptor(SCMProviderPort.contract, "first", ["accounts", "listRepositories"], version: "1.0.0")
        let port = SCMProviderPort(container: catalog(["first": ["createRepository": untouched]]), injectedProviders: [old])
        #expect(code { _ = try port.createRepository(request, providerID: "first") } == "UNSUPPORTED_OP")
    }
}
