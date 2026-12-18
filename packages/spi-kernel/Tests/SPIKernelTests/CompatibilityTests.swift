import Foundation
import SPIKernel
import Testing

@Suite("Compatibility")
struct CompatibilityTests {
    @Test func settingsRoutesRemainMetadataOnly() throws {
        let defaults = ADESpiMode.defaultSettingsDescriptors
        #expect(defaults.count == 8)
        #expect(Set(defaults.map(\.contract)).count == defaults.count)
        for descriptor in defaults {
            #expect(ADESettingsDefaultDescriptors.descriptor(for: descriptor.contract) == descriptor)
            #expect(throws: SpiProviderError.self) {
                try SpiDefaultTransport().invoke(descriptor: descriptor, op: "example", params: [:])
            }
        }
        let base = StaticDemoSpiTransport(defaultHandlers: ["echo": { _, _ in .int(1) }])
        let replacement = StaticDemoSpiTransport(defaultHandlers: ["echo": { _, _ in .int(2) }])
        let composite = StaticDemoSpiTransport.combining([base, replacement])
        let descriptor = try #require(defaults.first)
        #expect(try composite.invoke(descriptor: descriptor, op: "echo", params: [:]).result == .int(2))
        #expect(try base.invoke(descriptor: descriptor, op: "echo", params: [:]).result == .int(1))
    }

    @Test func legacyLifecycleValues() throws {
        let origins: [HarnessInstallOrigin] = [
            .npmGlobal(package: "pkg"), .homebrewFormula(name: "pkg"), .homebrewCask(name: "pkg"),
            .nativeInstaller(command: "fixture"), .ghExtension(repo: "example/package"),
            .appBundle(path: "sample"), .downloadURL("https://example.invalid"), .manual, .absent
        ]
        #expect(try payload(origins).decode([HarnessInstallOrigin].self) == origins)
        let snapshot = try SpiJsonValue.object([
            "harnessId": .string("sample"), "displayName": .string("Example"), "mark": .string("M"), "installed": .bool(false)
        ]).decode(HarnessLifecycleSnapshot.self)
        #expect(snapshot.origin == .absent)
        #expect(snapshot.capabilities == .unsupported)
        #expect(!snapshot.updateAvailable)
        let minimal = try SpiJsonValue.object([
            "harnessId": .string("sample"), "state": .string(HarnessAuthState.signedOut.rawValue)
        ]).decode(HarnessAuthSnapshot.self)
        #expect(minimal.subAccounts.isEmpty)
        #expect(minimal.capabilities == .unsupported)
        #expect(minimal.tokenLifecycle == HarnessTokenLifecycle())
        let empty = SpiJsonValue.object([:])
        #expect(try empty.decode(HarnessTokenLifecycle.self).refreshable == false)
        let response = try SpiJsonValue.object(["outcome": .string("unsupported")]).decode(HarnessAuthRefreshOutcome.self)
        #expect(response == .unsupported(reason: "Refresh unsupported."))
    }

    @Test func legacyRepliesRemainScoped() throws {
        let empty = SpiJsonValue.object([:])
        let fixture = Scenario.supplied
        let rules = RulebookEnginePort(container: fixture.catalog(RulebookEnginePort.contract, replies: [
            "status": empty, "explain": empty, "sync": .object(["ok": .bool(false)])
        ]))
        #expect(try rules.status().initialized == false)
        #expect(try rules.status().harnesses.isEmpty)
        #expect(try rules.explain(ruleId: "sample")?.ruleId == "sample")
        #expect(try rules.explain(ruleId: "sample")?.summary == "")
        #expect(try rules.sync(checkOnly: true)?.checkOnly == true)
        #expect(try rules.sync()?.synced == false)
        let secrets = SecretProviderPort(container: fixture.catalog(SecretProviderPort.contract, replies: [
            "provision": empty, "resolve-env": empty, "health": .object(["status": .string("ok")])
        ]))
        let response = try secrets.resolveEnv(names: ["sample"])
        #expect(response.values.isEmpty)
        #expect(response.missing == ["sample"])
        #expect(try secrets.health().detail == "ok")
        let result = try secrets.provision(names: [], target: "sample", dryRun: true)
        #expect(result.provisioned.isEmpty)
        #expect(result.skipped.isEmpty)
        #expect(result.dryRun)
        let hook = InviteHookPort(container: fixture.catalog(InviteHookPort.contract, replies: [
            "publish": .object(["delivered": .bool(true)])
        ]))
        let summary = try hook.publish(envelope: Wire.signedInviteEnvelope)
        #expect(summary.deliveredAny)
        #expect(summary.receipts.first?.inviteId == Wire.signedInviteEnvelope.inviteId)
        #expect(summary.receipts.first?.channel == "example")
        #expect(summary.receipts.first?.queuedOffline == false)
    }

    @Test func identifiersRemainStable() {
        #expect(Wire.accountPoolEntry.id == Wire.accountPoolEntry.accountID)
        #expect(Wire.projectAccountPool.id == "projectID:target")
        #expect(Wire.hotReloadUpdateSignal.id == Wire.hotReloadUpdateSignal.buildID)
        #expect(Wire.detachedTurnDescriptor.id == Wire.detachedTurnDescriptor.turnID)
        #expect(Wire.detachedTurnEvent.id == "turnID#3")
        #expect(Wire.discoveredLocalRepo.id == Wire.discoveredLocalRepo.path)
        #expect(Wire.settingsScopeDescriptor.id == "personal:target")
        #expect(Wire.wikiPageSpec.id == Wire.wikiPageSpec.slug)
        #expect(Wire.notificationRequest.scope.sourceLabel == "sample")
        #expect(Wire.notificationRequest.sanitizedForSeam().sanitized.dedupeKey == "ext:sample:dedupeKey")
        #expect(Set(CompanionModelCostTier.allCases.map(\.label)).count == 5)
        #expect(Set(CompanionMemoryKind.allCases.map(\.label)).count == 4)
        #expect(Set(AssistantMemoryKind.allCases.map(\.label)).count == 4)
    }

    @Test func exactVersionIsNotAChannel() {
        for suffix in ["0.2.0", "1.2", "1.0.0", "1.2.0-beta", "1.2.3+build"] {
            #expect(SpiSemver.contractChannelEpoch("example/reviews@" + suffix) == nil)
        }
    }

    @Test func matchingPrereleaseIdentifiersIgnoreBuildMetadata() {
        for version in ["1.0.0-beta", "1.0.0-beta.1", "0.3.2-rc.1.test"] {
            #expect(SpiSemver.compare(version, version) == 0)
            #expect(SpiSemver.compare(version + "+one", version + "+two") == 0)
        }
    }

    @Test func semverPrecedenceAndRangeBoundaries() {
        let ordered = ["alpha", "alpha.1", "alpha.beta", "beta", "beta.2", "beta.11", "rc.1"]
        for (earlier, later) in zip(ordered, ordered.dropFirst()) {
            #expect(SpiSemver.compare("1.0.0-\(earlier)", "1.0.0-\(later)") == -1)
            #expect(SpiSemver.compare("1.0.0-\(later)", "1.0.0-\(earlier)") == 1)
        }
        for range in ["1.x", "1.2", "~1", ">1.1.0 <=1.2.4", "=1.2.3", ">=1.2.3"] {
            #expect(SpiSemver.satisfies("1.2.3", range: range))
        }
        #expect(SpiSemver.satisfies("0.0.3", range: "^0.0.3"))
        #expect(!SpiSemver.satisfies("0.0.4", range: "^0.0.3"))
        #expect(SpiSemver.satisfies("0.0.1", range: "^0.0"))
        #expect(SpiSemver.satisfies("0.9.0", range: "^0"))
        #expect(SpiSemver.satisfies("0.1.2-beta.2", range: ">=0.1.2-beta.1"))
        #expect(!SpiSemver.satisfies("1.0.0", range: "^\(Int.max)"))
        #expect(!SpiSemver.satisfies("1.0.0", range: "~1.\(Int.max)"))
        #expect(SpiSemver.contractChannelEpoch("sample@0.01") == nil)
        #expect(SpiStateConfig().effectivePath == nil)
        #expect(SpiStateConfig(registryFile: "entry").effectivePath == "entry")
        #expect(Wire.spiStateConfig.effectivePath == "path")
    }

    @Test func legacyProviderSilenceDoesNotImplySuccess() throws {
        let port = RulebookEnginePort(container: Scenario.supplied.catalog(RulebookEnginePort.contract, replies: [
            "sync": .object([:])
        ]))
        #expect(try port.sync()?.synced != true)
    }
}

extension CompatibilityTests {
    @Test func invalidChannelsAndOversizedVersionsDoNotMatch() {
        #expect(!SpiSemver.contractVersionMatchesChannel(contractId: "reviews@1.0.0", version: "1.0.0"))
        #expect(!SpiSemver.contractVersionMatchesChannel(contractId: "reviews@1", version: "1.0.18446744073709551616"))
        #expect(SpiSemver.compare("bad", "broken") == -1)
        #expect(SpiSemver.compare("broken", "bad") == 1)
        #expect(SpiSemver.compare("broken", "broken") == 0)
    }

    @Test func nullIsNotAnEmptyObject() throws {
        let null = try JSONDecoder().decode(SpiJsonValue.self, from: Data("null".utf8))
        #expect(null == .null)
        #expect(null.objectValue == nil)
        #expect(SpiJsonValue.object([:]).objectValue == [:])
    }

    @Test func wireNumbersMustBeFiniteAndIntegersMustBeWhole() {
        for value in [SpiJsonValue.double(.infinity), .double(.nan), .string("42"), .bool(true), .null] {
            #expect(!value.isNumber)
            #expect(!value.isInteger)
        }
        #expect(SpiJsonValue.double(-3.25).isNumber)
        #expect(!SpiJsonValue.double(-3.25).isInteger)
        #expect(SpiJsonValue.double(-3).isInteger)
        #expect(throws: DecodingError.self) {
            try JSONDecoder().decode(SpiJsonValue.self, from: Data("1e999".utf8))
        }
    }

    @Test func zeroMajorCaretRangesRespectMissingComponents() {
        for range in ["^0", "^0.x", "^0.X.X"] {
            #expect(SpiSemver.satisfies("0.0.0", range: range))
            #expect(SpiSemver.satisfies("0.99.99", range: range))
            #expect(!SpiSemver.satisfies("1.0.0", range: range))
        }
        #expect(!SpiSemver.satisfies("0.1.0", range: "^0.0"))
    }

    @Test func scopedHandlerFailureNeverFallsThroughToDefault() throws {
        enum Offline: Error { case disconnected }
        let descriptor = try #require(ADESpiMode.defaultSettingsDescriptors.first)
        let scoped = StaticDemoSpiTransport(handlers: [descriptor.id: ["read": { _, _ in throw Offline.disconnected }]])
        let fallback = StaticDemoSpiTransport(defaultHandlers: ["read": { _, _ in .bool(true) }])
        let result = try StaticDemoSpiTransport.combining([scoped, fallback]).invoke(
            descriptor: descriptor, op: "read", params: [:])
        #expect(!result.ok)
        #expect(result.provider == descriptor.id)
        #expect(result.contractVersion == descriptor.contractVersion)
        #expect(result.error?.code == "INTERNAL")
        #expect(result.result == nil)
    }
}
