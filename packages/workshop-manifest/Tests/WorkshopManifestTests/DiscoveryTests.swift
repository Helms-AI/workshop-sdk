import CryptoKit
import Foundation
import Testing
import WorkshopManifest

@Suite struct DiscoveryTests {
    @Test(arguments: [
        "latest", "main", "^", "1.01.0", "1.0.0-01", "1.0.0-.", "1.0.0+", "1.0.0+ab..cd",
        "1.0.0\n", "0.0.0 ||", ">=1.0.0 <latest", "", "*", "v1.0.0", "1.0.0-ø",
    ])
    func invalidVersion(_ value: String) {
        #expect(!ReleaseVersion.isExact(value))
        #expect(!ReleaseVersion.isRange(value))
    }

    @Test(arguments: ["0.0.0", "1.0.0-rc.1+os.07", "2.0.0+rev.3", "10000000000000000000000.1.0"])
    func preservesExactSemver(_ value: String) {
        #expect(ReleaseVersion.isExact(value))
        #expect(ReleaseVersion.isRange(value))
    }

    @Test func versionCompatibility() {
        #expect(ReleaseVersion.isRange(">=0.1.0"))
        #expect(!ReleaseVersion.isExact("^1.0.0"))
        #expect(ReleaseVersion.satisfies("1.4.0", range: ">=1.0.0 <2.0.0"))
        #expect(ReleaseVersion.satisfies("1.4.0", range: ">1.2.3 <=1.4.0"))
        #expect(!ReleaseVersion.satisfies("1.2.0", range: ">1.2.0"))
        #expect(ReleaseVersion.satisfies("1.4.0+original", range: "=1.4.0+build"))
        #expect(ReleaseVersion.satisfies("1.4.0", range: "^1.2.3 || ^2.0.0"))
        #expect(!ReleaseVersion.satisfies("2.0.0", range: "^1.2.3"))
        #expect(!ReleaseVersion.satisfies("1.5.0", range: "~1.4.0"))
        #expect(ReleaseVersion.satisfies("1.4.9", range: "~1.4.0"))
        #expect(!ReleaseVersion.satisfies("0.3.0", range: "^0.2.0"))
        #expect(ReleaseVersion.satisfies("0.2.10", range: "^0.2.1"))
        #expect(!ReleaseVersion.satisfies("0.0.4", range: "^0.0.3"))
        #expect(ReleaseVersion.satisfies("0.0.3", range: "^0.0.3"))
        #expect(ReleaseVersion.satisfies("1.1.1-rc.10", range: "^1.1.1-rc.2"))
        #expect(ReleaseVersion.satisfies("1.1.1-alpha.0", range: "^1.1.1-alpha"))
        #expect(ReleaseVersion.satisfies("1.1.1-rc", range: "^1.1.1-alpha"))
        #expect(ReleaseVersion.satisfies("1.1.1-rc", range: "^1.1.1-9"))
        #expect(!ReleaseVersion.satisfies("1.1.1-9", range: "^1.1.1-rc"))
        #expect(ReleaseVersion.satisfies("1.1.1", range: "^1.1.1-rc.2"))
        #expect(!ReleaseVersion.satisfies("1.1.2-rc.1", range: "^1.1.1-rc.2"))
        #expect(!ReleaseVersion.satisfies("1.1.1-rc.1", range: "^1.0.0"))
        #expect(!ReleaseVersion.satisfies("latest", range: "1.0.0"))
        #expect(!ReleaseVersion.satisfies("1.0.0", range: "unknown"))
    }
}

extension DiscoveryTests {
    private var digest: String { "2aa69324004b5a88b4253da41566824db7cf4f6e3cca04abe97488b1ee026042" }

    private func offer(
        contract: String = "example@0.2", version: String = "0.2.4", hash: String? = nil, id: String = "fixture",
        operations: [String] = ["list"], features: [String] = [], transport: Discovery.Transport = .exec,
        entrypoint: String? = nil
    ) -> Discovery.Offer {
        Discovery.Offer(
            contract: contract, contractVersion: version, schemaDigest: hash ?? digest, id: id,
            operations: operations, features: features, transport: transport, entrypoint: entrypoint)
    }

    private func consumer(
        contract: String = "example@0.2", range: String = "^0.2.0", operations: [String] = ["list"],
        features: [String] = [], cardinality: Discovery.Cardinality = .singleton, required: Bool = false,
        fallback: Discovery.Fallback = .disabled, failure: Discovery.Failure = .failClosed, hint: String? = nil
    ) -> Discovery.Consumer {
        Discovery.Consumer(
            contract: contract, contractRange: range, operations: operations, requiredFeatures: features,
            cardinality: cardinality, required: required, fallback: fallback, failure: failure, degradedHint: hint)
    }

    @Test func independentDependencies() throws {
        let tool = Discovery.Tool(id: "formatter", version: "3.1.2")
        let item = Discovery(
            consumers: [consumer(hint: "Listing unavailable")], tools: [tool], legacyHostIDs: ["ade/harness@1.0"])
        try item.validate()
        #expect(item.offers.isEmpty)
        #expect(item.tools == [tool])
        #expect(try ManifestJSON.decode(Discovery.self, from: ManifestJSON.encode(item)) == item)
        let scoped = [
            offer(contract: "@helms-ai/ade-harness@1", version: "1.3.0", id: "helms.v1"),
            offer(contract: "@helms-ai/ade-harness@2", version: "2.0.0", id: "helms.v2"),
            offer(contract: "local/notes@0.2", version: "0.2.0-rc.1", id: "local"),
            offer(contract: "example.com/cache@0.2", id: "remote", entrypoint: "bin/service"),
        ]
        for entry in scoped {
            #expect(ReleaseVersion.matches(contract: entry.contract, version: entry.contractVersion))
        }
        try Discovery(offers: scoped).validate()
        for invalid in [
            Discovery(offers: [offer(), offer()]), Discovery(consumers: [consumer(), consumer()]),
            Discovery(tools: [tool, tool]), Discovery(tools: [.init(id: "bad", version: "latest")]),
            Discovery(tools: [.init(id: "tool@1", version: "1.0.0")]),
            Discovery(legacyHostIDs: ["example@0.2"]), Discovery(legacyHostIDs: ["ade/a@1", "ade/a@1"]),
        ] {
            #expect(throws: Discovery.Issue.self) { try invalid.validate() }
        }
    }

    @Test func invalidOffersAndRequirements() {
        for item in [
            offer(contract: "ade/harness@1.0"), offer(contract: "example@0"), offer(contract: "example@0.3"),
            offer(version: "latest"), offer(version: "0.2"), offer(version: "0.2.04"), offer(id: "test..case"),
            offer(id: "@team"), offer(hash: "abc"), offer(hash: digest.uppercased()), offer(operations: []),
            offer(operations: ["list", "list"]), offer(features: ["a", "a"]), offer(features: ["bad value"]),
            offer(entrypoint: "../code"),
        ] {
            #expect(throws: Discovery.Issue.invalidOffer) { try Discovery(offers: [item]).validate() }
        }
        for item in [
            consumer(contract: "ade/harness@1.0"), consumer(range: "stable"), consumer(range: "^0.3.0"),
            consumer(operations: []), consumer(features: ["a", "a"]), consumer(required: true),
            consumer(required: true, fallback: .none, failure: .failOpen),
            consumer(hint: ""), consumer(hint: "retry\nnow"),
        ] {
            #expect(throws: Discovery.Issue.invalidConsumer) { try Discovery(consumers: [item]).validate() }
        }
    }
}

extension DiscoveryTests {
    private var definition: Data {
        get throws {
            let url = try #require(Bundle.module.url(forResource: "definition", withExtension: "json", subdirectory: "Fixtures"))
            return try Data(contentsOf: url)
        }
    }

    private func pin(
        _ visibility: Discovery.Visibility = .public, version: String = "0.2.4", hash: String? = nil
    ) -> Discovery.Pin {
        Discovery.Pin(
            catalogID: "approved", visibility: visibility, contract: "example@0.2",
            contractVersion: version, schemaDigest: hash ?? digest)
    }

    private func catalog(_ visibility: Discovery.Visibility = .public, data: Data) -> Discovery.Catalog {
        Discovery.Catalog(id: "approved", visibility: visibility, definitions: [data])
    }

    private func hash(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    @Test(arguments: Discovery.Visibility.allCases)
    func authorizedCatalog(visibility: Discovery.Visibility) throws {
        let data = try definition
        #expect(hash(data) == digest)
        let snapshot = catalog(visibility, data: data)
        let access = pin(visibility)
        let subject = Discovery(offers: [offer()], consumers: [consumer()])
        let expected = Discovery.Binding(
            contract: "example@0.2", providers: [offer()], fallback: .none, failure: .failClosed)
        let bindings = try subject.resolve(providers: [offer()], catalogs: [snapshot], authorized: [access])
        #expect(bindings == [expected])
        #expect(try ManifestJSON.decode([Discovery.Binding].self, from: ManifestJSON.encode(bindings)) == bindings)
        #expect(throws: Discovery.Issue.unauthorized) {
            try subject.resolve(providers: [], catalogs: [snapshot], authorized: [])
        }
        let other = pin(visibility == .private ? .public : .private)
        #expect(throws: Discovery.Issue.unauthorized) {
            try subject.resolve(providers: [], catalogs: [snapshot], authorized: [other])
        }
    }

    @Test func missingAndAmbiguousProviders() throws {
        let catalogs = [catalog(data: try definition)]
        let optional = Discovery(consumers: [consumer(fallback: .readOnly)])
        let required = Discovery(consumers: [consumer(required: true, fallback: .none)])
        let fallback = try optional.resolve(providers: [], catalogs: [], authorized: [])
        #expect(fallback == [.init(contract: "example@0.2", providers: [], fallback: .readOnly, failure: .failClosed)])
        #expect(throws: Discovery.Issue.unavailable) {
            try required.resolve(providers: [], catalogs: catalogs, authorized: [pin()])
        }
        #expect(throws: Discovery.Issue.ambiguous) {
            try optional.resolve(providers: [offer(), offer(id: "second")], catalogs: catalogs, authorized: [pin()])
        }
        #expect(throws: Discovery.Issue.duplicate) {
            try optional.resolve(providers: [offer(), offer()], catalogs: catalogs, authorized: [pin()])
        }
    }
}

extension DiscoveryTests {
    private func replacing(_ before: String, with after: String) throws -> Data {
        let text = String(decoding: try definition, as: UTF8.self)
        return Data(text.replacingOccurrences(of: before, with: after).utf8)
    }

    @Test func pinIntegrityAndDefinitionIdentity() throws {
        let data = try definition
        let good = catalog(data: data)
        let subject = Discovery(offers: [offer()])
        let other = Discovery.Catalog(id: "untrusted", visibility: .public, definitions: [data])
        #expect(throws: Discovery.Issue.unauthorized) {
            try subject.resolve(providers: [], catalogs: [other], authorized: [pin()])
        }
        #expect(throws: Discovery.Issue.unauthorized) {
            try subject.resolve(providers: [], catalogs: [good], authorized: [pin(version: "latest")])
        }
        #expect(throws: Discovery.Issue.ambiguous) {
            try subject.resolve(providers: [], catalogs: [good, good], authorized: [pin()])
        }
        #expect(throws: Discovery.Issue.ambiguous) {
            try subject.resolve(providers: [], catalogs: [good], authorized: [pin(), pin()])
        }
        #expect(throws: Discovery.Issue.digestMismatch) {
            try subject.resolve(providers: [], catalogs: [catalog(data: data + [32])], authorized: [pin()])
        }
        let otherDigest = String(repeating: "a", count: 64)
        #expect(throws: Discovery.Issue.digestMismatch) {
            try Discovery(offers: [offer(hash: otherDigest)]).resolve(
                providers: [], catalogs: [good], authorized: [pin()])
        }
        for malformed in [
            Data("{}".utf8), try replacing("0.2.4", with: "0.2.5"), try replacing("example@0.2", with: "other@0.2"),
            try replacing(#""id":"#, with: #""id":"example@0.2","id":"#),
            try replacing(#""feature": "details""#, with: #""feature": "unknown""#),
        ] {
            let fingerprint = hash(malformed)
            #expect(throws: Discovery.Issue.invalidDefinition) {
                try Discovery(offers: [offer(hash: fingerprint)]).resolve(
                    providers: [], catalogs: [catalog(data: malformed)], authorized: [pin(hash: fingerprint)])
            }
        }
    }

    @Test func enforcesConsumerAndOfferCompatibilityIndependently() throws {
        let catalogs = [catalog(data: try definition)]
        for value in [
            offer(operations: ["write"]), offer(operations: ["inspect"], features: ["details"]),
            offer(operations: ["list", "inspect"]), offer(features: ["details"]), offer(features: ["unknown"]),
            offer(transport: .state),
        ] {
            #expect(throws: Discovery.Issue.incompatible) {
                try Discovery(offers: [value]).resolve(providers: [], catalogs: catalogs, authorized: [pin()])
            }
        }
        for item in [
            consumer(operations: ["unknown"]), consumer(features: ["unknown"]),
            consumer(cardinality: .pipeline), consumer(failure: .failOpen),
        ] {
            #expect(throws: Discovery.Issue.incompatible) {
                try Discovery(consumers: [item]).resolve(providers: [], catalogs: catalogs, authorized: [pin()])
            }
        }
        let detail = offer(id: "detail", operations: ["inspect", "list"], features: ["details"], transport: .ipc)
        let subject = Discovery(consumers: [consumer(operations: ["inspect"], features: ["details"])])
        let missing = try subject.resolve(providers: [offer()], catalogs: catalogs, authorized: [pin()])
        #expect(missing.first?.fallback == .disabled)
        let found = try subject.resolve(providers: [offer(), detail], catalogs: catalogs, authorized: [pin()])
        #expect(found.first?.providers == [detail])
    }

    @Test(arguments: [Discovery.Cardinality.collection, .pipeline])
    func preservesHostOrdering(cardinality: Discovery.Cardinality) throws {
        let data = try replacing("singleton", with: cardinality.rawValue)
        let fingerprint = hash(data)
        let providers = [offer(hash: fingerprint, id: "z"), offer(hash: fingerprint, id: "a")]
        let query = Discovery(consumers: [consumer(cardinality: cardinality)])
        let result = try query.resolve(
            providers: providers, catalogs: [catalog(data: data)], authorized: [pin(hash: fingerprint)])
        #expect(result.first?.providers == providers)
    }

    @Test func noCrossChannelOrImplicitPrereleaseBindings() throws {
        let data = try replacing("0.2.4", with: "0.2.4-rc.1")
        let fingerprint = hash(data)
        let providers = [
            offer(version: "0.2.4-rc.1", hash: fingerprint), offer(contract: "example@0.3", version: "0.3.0", id: "next"),
        ]
        let catalogs = [catalog(data: data)]
        let access = [pin(version: "0.2.4-rc.1", hash: fingerprint)]
        let stable = Discovery(consumers: [consumer()])
        let preview = Discovery(consumers: [consumer(range: "^0.2.4-rc.1")])
        let absent = try stable.resolve(providers: providers, catalogs: catalogs, authorized: access)
        #expect(absent.first?.providers == [])
        let present = try preview.resolve(providers: providers, catalogs: catalogs, authorized: access)
        #expect(present.first?.providers.map(\.contractVersion) == ["0.2.4-rc.1"])
    }
}

extension DiscoveryTests {
    @Test func aMutablePinCannotSilentlyBecomeOptional() throws {
        let source = catalog(data: try definition)
        for version in ["latest", "0.3.0", "0.2.x"] {
            #expect(throws: Discovery.Issue.unauthorized) {
                try Discovery(consumers: [consumer()]).resolve(
                    providers: [], catalogs: [source], authorized: [pin(version: version)])
            }
        }
    }

    @Test func requiredAndAbsentFeatureMetadata() throws {
        let required = try replacing(
            #""required": [], "optional": ["details"]"#, with: #""required": ["details"], "optional": []"#)
        let fingerprint = hash(required)
        let offerMissingFeature = Discovery(offers: [offer(hash: fingerprint)])
        #expect(throws: Discovery.Issue.incompatible) {
            try offerMissingFeature.resolve(
                providers: [], catalogs: [catalog(data: required)], authorized: [pin(hash: fingerprint)])
        }
        let plain = try replacing(
            #""features": { "required": [], "optional": ["details"] },"#, with: "")
        let simple = Data(
            String(decoding: plain, as: UTF8.self).replacingOccurrences(of: #""feature": "details", "#, with: "").utf8)
        let minimal = hash(simple)
        let matched = try Discovery(consumers: [consumer()]).resolve(
            providers: [offer(hash: minimal)], catalogs: [catalog(data: simple)], authorized: [pin(hash: minimal)])
        #expect(matched.first?.providers.map(\.schemaDigest) == [minimal])
    }
}

extension DiscoveryTests {
    private func resolved(_ operations: String, offering: [String] = ["list"]) throws -> [Discovery.Binding] {
        let bytes = Data("""
            {"id":"example@0.2","version":"0.2.4","cardinality":"singleton","failMode":"fail-closed",
             "supportedTransports":["exec"],"operations":\(operations)}
            """.utf8)
        let hash = ReleaseBundle.digest(bytes)
        let catalog = Discovery.Catalog(id: "fixture", visibility: .public, definitions: [bytes])
        let pin = Discovery.Pin(
            catalogID: "fixture", visibility: .public, contract: "example@0.2", contractVersion: "0.2.4", schemaDigest: hash)
        return try Discovery(offers: [offer(hash: hash, operations: offering)])
            .resolve(providers: [], catalogs: [catalog], authorized: [pin])
    }

    @Test(arguments: [
        #"{"list":{"required":true},"inspect":{}}"#,
        #"[{"name":"list","required":true,"input":{"type":"object"}},{"name":"inspect","output":{}}]"#,
    ])
    func acceptsOperationsAsAnObjectOrAList(_ operations: String) throws {
        #expect(try resolved(operations).isEmpty)
        #expect(throws: Discovery.Issue.incompatible) { try resolved(operations, offering: ["list", "missing"]) }
        #expect(throws: Discovery.Issue.incompatible) { try resolved(operations, offering: ["inspect"]) }
    }

    @Test(arguments: [
        "[]", #"[{"required":true}]"#, #"[{"name":"list"},{"name":"list"}]"#, #"[{"name":"bad name"}]"#, #"["list"]"#, "null",
    ])
    func rejectsAnInvalidOperationList(_ operations: String) {
        #expect(throws: Discovery.Issue.invalidDefinition) { try resolved(operations) }
    }
}
