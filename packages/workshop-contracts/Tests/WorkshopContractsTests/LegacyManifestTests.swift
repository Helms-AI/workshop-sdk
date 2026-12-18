import Foundation
import Testing
import WorkshopContracts

struct LegacyManifestTests {
    typealias Package = WorkshopPluginPackageManifest
    typealias Offer = ProvidedSpiContractSpec
    typealias Requirement = WorkshopPluginCapabilityRequirement

    private func package(_ id: String = "example", schema: String = Package.schemaID, version: String = "1.1.1",
                         offers: [Offer] = [], needs: [Requirement] = [], stamp: WorkshopPluginBuildStamp = .init()) -> Package {
        .init(schema: schema, id: id, name: "Example", version: version, summary: "Sample",
              repositoryURL: "https://example.org/notes", buildStamp: stamp, providedContracts: offers, consumedContracts: needs)
    }

    private func check(_ candidate: Package, host: HostContractCatalog = .init(), siblings: [Package] = []) -> PluginUpgradeResolution {
        WorkshopCompatibilitySolver.evaluate(candidate: candidate, host: host, activeSiblingManifests: siblings)
    }

    private func blocked(_ result: PluginUpgradeResolution) -> Bool {
        if case .blocked(let reasons) = result { return !reasons.isEmpty }
        return false
    }

    @Test func versionSyntaxRejectsAmbiguousOrUnsafeInputs() {
        for value in ["", "1", "1..2.3", "1.2.3 ", "01.0.0", "1.0.0+", "1.0.0+build..1", "1.0.0+bad!",
                      "1.0.0-", "1.0.0-01", "1.0.0-beta..2", "1.0.0-?", "1.0.0+extra+metadata"] {
            #expect(blocked(check(package(version: value))), "Accepted invalid version [\(value)]")
        }
        for value in ["1.2.3", "0.1.0-alpha.1", "1.0.0-alpha+0001", "0.1.0+a-b.c"] {
            #expect(check(package(version: value)) == .readyToHotMount)
        }
    }

    @Test func requiresAnExactInterfaceIdentity() {
        #expect(blocked(check(package(schema: "other"))))
        #expect(blocked(check(package(stamp: .init(minWorkshopVersion: "1.0.0")))))
        #expect(blocked(check(package(stamp: .init(minWorkshopVersion: "bad")))))
        #expect(blocked(check(package(), host: .init(workshopVersion: "bad"))))
        #expect(blocked(check(package(stamp: .init(sdkInterfaceSHA256: WorkshopSDKRelease.interfaceDigest + " ")))))
        #expect(blocked(check(package(stamp: .init(sdkInterfaceSHA256: "different")))))
        #expect(check(package(stamp: .init(sdkAbiEpoch: 0))) == .requiresTransparentSdkRebuild(fromEpoch: 0, toEpoch: WorkshopSDKRelease.abiEpoch))
    }

    @Test func hostMinimumIgnoresBuildMetadataOnMatchingPrereleases() {
        let minimum = WorkshopPluginBuildStamp(minWorkshopVersion: "1.0.0-rc.2+minimum")
        let candidate = package(stamp: minimum)
        for host in ["1.0.0-rc.2", "1.0.0-rc.2+local", "1.0.0-rc.10", "1.0.0-rc.alpha"] {
            #expect(check(candidate, host: .init(workshopVersion: host)) == .readyToHotMount)
        }
        #expect(blocked(check(candidate, host: .init(workshopVersion: "1.0.0-rc.1"))))
    }

    @Test func channelsAndPrereleases() {
        func ready(_ contract: String, _ version: String, _ range: String) -> Bool {
            check(package(offers: [.init(contract: contract, version: version)],
                          needs: [.init(contract: contract, versionRange: range, isRequired: true)])) == .readyToHotMount
        }
        #expect(ready("example/notes@0.1", "0.1.2", "^0.1.0"))
        #expect(ready("legacy/notes@1.0", "1.0.2", "~1.0.0"))
        #expect(ready("legacy/notes@1.0", "1.0.2", ">=1.0.0 <1.0.3"))
        #expect(ready("example@2", "2.0.0", ">1.0.0 <=2.0.0"))
        #expect(ready("example@2", "2.0.0", "=1.2.3 || 2.0.0"))
        #expect(ready("example@0.0", "0.0.2", "^0.0.2"))
        #expect(ready("@demo/echo@1", "1.2.0-alpha.10", ">=1.2.0-alpha.2"))
        #expect(ready("example@1", "1.0.0-abc", ">1.0.0-12"))
        #expect(ready("example@1", "1.0.0-1", "<1.0.0-a"))
        #expect(ready("example@1", "1.0.0-abc", "<1.0.0-def"))
        #expect(ready("example@1", "1.0.0-a", "<1.0.0-a.1"))
        #expect(ready("example@1", "1.0.0-a.1", ">1.0.0-a"))
        #expect(ready("example@1", "1.0.0", ">1.0.0-beta"))
        #expect(!ready("example@1", "1.0.0-beta", "<1.0.0"))
        #expect(!ready("example@1", "1.0.0-beta", "*"))
        #expect(!ready("example@1", "1.0.0", ""))
        #expect(!ready("example@1", "1.0.0", "invalid"))
        #expect(!ready("example@1", "1.0.0", "^2.0.0"))
        #expect(!ready("example@1", "bad", "*"))
        for key in ["example@", "example@0", "example@x", "example@0.01", "example@.1", "example@1.1", "example@3.0.0", "example@2"] {
            #expect(!ready(key, "1.2.3", "*"))
        }
    }

    @Test func hostMustInjectItsOffersAndUpgradesRespectConsumers() throws {
        let offer = Offer(contract: "@sample/format@1", version: "1.2.0", entrypoint: "format")
        let demand = Requirement(contract: offer.contract, versionRange: "^1.0.0", isRequired: true)
        let consumer = package("client", needs: [demand])
        let provider = package("service", offers: [offer])
        #expect(blocked(check(consumer)))
        #expect(check(package(needs: [.init(contract: "optional@1")])) == .readyToHotMount)
        #expect(check(consumer, host: .init(supportedContracts: [offer.contract: offer.version])) == .readyToHotMount)
        #expect(check(consumer, siblings: [provider]) == .readyToHotMount)
        #expect(check(provider, siblings: [consumer]) == .readyToHotMount)
        #expect(blocked(check(package("service"), siblings: [provider, consumer])))
        #expect(check(package("other"), siblings: [consumer]) == .readyToHotMount)
        let roundTrip = try JSONDecoder().decode(Package.self, from: JSONEncoder().encode(provider))
        #expect(roundTrip == provider)
        #expect(roundTrip.providedContracts[0].version == offer.version)
        #expect(roundTrip.toRuntimeManifest(effectiveTier: .externalPublic).providedContracts == [offer.contract])
    }

    @Test func localProjectChoicesAndFootprints() {
        var choices = ProjectPluginPoolState(globalEnabledByDefault: ["service": true])
        #expect(choices.isEnabled(pluginID: "service", in: "notes"))
        choices.setEnabled(false, pluginID: "service", in: "notes")
        #expect(!choices.isEnabled(pluginID: "service", in: "notes"))
        choices.removePlugin("service")
        #expect(choices == ProjectPluginPoolState())
        #expect(OrphanPluginFootprintReport().isEmpty)
        let report = OrphanPluginFootprintReport(orphanedConfigPluginIDs: ["notes"], orphanedCachePluginIDs: ["example"])
        #expect(!report.isEmpty)
        #expect(report.totalCount == 2)
    }
}
