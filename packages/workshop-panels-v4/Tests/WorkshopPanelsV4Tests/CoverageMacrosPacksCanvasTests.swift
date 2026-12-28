import AppKit
import Foundation
import SwiftUI
import Testing
import UIBase
import WebKit
import WorkshopContracts
import WorkshopTheme
import WorkshopUI
@testable import WorkshopPanelsV4

@Suite("Slice D Coverage — Declarative Macros, Generative UI Packs & Canvas Surface")
struct CoverageMacrosPacksCanvasTests {

    // MARK: - Helpers

    private static func makeSimpleTemplate(
        kind: String,
        schema: String = GenerativeUIPackContractID.templateSchema,
        limits: OpenUITemplateLimits? = nil,
        propsSchema: [String: OpenUIPropFieldSpec] = [
            "title": OpenUIPropFieldSpec(type: .string, required: true, maxLength: 120, summary: "Card title")
        ],
        slots: [String: OpenUISlotSpec]? = nil,
        root: OpenUITemplateElementNode? = nil
    ) -> OpenUITemplateDocument {
        OpenUITemplateDocument(
            schema: schema,
            kind: kind,
            limits: limits,
            propsSchema: propsSchema,
            slots: slots,
            root: root ?? OpenUITemplateElementNode(
                id: "root",
                kind: "callout",
                title: .ref(path: "props.title", fallback: .literal(.string("Fallback"))),
                text: .literal(.string("Body")),
                tone: .literal(.string("accent"))
            )
        )
    }

    @MainActor
    private static func pressAccessibilityButton(
        titled label: String,
        in view: some View,
        width: CGFloat = 520,
        height: CGFloat = 340
    ) -> Bool {
        _ = NSApplication.shared
        let host = NSHostingView(
            rootView: view
                .frame(width: width)
                .environment(\.workshopTheme, .helms)
                .environment(\.accessibilityEnabled, true)
        )
        host.frame = NSRect(x: 0, y: 0, width: width, height: max(height, host.fittingSize.height))
        let window = NSWindow(contentRect: host.frame, styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        defer { window.close() }
        host.layoutSubtreeIfNeeded()
        host.displayIfNeeded()

        func find(_ node: AnyObject) -> AnyObject? {
            if let title = node.accessibilityTitle?(), title == label { return node }
            if let accLabel = node.accessibilityLabel?(), accLabel == label { return node }
            for child in (node.accessibilityChildren?() ?? []) {
                if let match = find(child as AnyObject) {
                    return match
                }
            }
            return nil
        }

        guard let target = find(host) else { return false }
        return target.accessibilityPerformPress?() ?? false
    }

    // MARK: - 1. GenerativeUIPackManifest Comprehensive Coverage

    @Test("GenerativeUIPackManifest validates all fields, worker paths, limits, auto-projections, and error descriptions")
    func manifestValidationAndErrorDescriptions() throws {
        // Entry ID & AutoProjectionRule init + Codable default priority
        let entry = GenerativeUITemplateEntry(
            kind: "acme.pack.card",
            displayName: "Card",
            category: "Summary",
            summary: nil,
            templatePath: "Resources/templates/card.openui.json"
        )
        #expect(entry.id == "acme.pack.card")

        let ruleDirect = GenerativeUIAutoProjectionRule(
            id: "r1",
            matchSource: "ci.summary",
            templateKind: "acme.pack.card",
            priority: 42
        )
        #expect(ruleDirect.priority == 42)
        let ruleDecodedDefault = try JSONDecoder().decode(
            GenerativeUIAutoProjectionRule.self,
            from: Data(#"{"id":"r2","matchSource":"git.diff","templateKind":"acme.pack.card"}"#.utf8)
        )
        #expect(ruleDecodedDefault.priority == 100)

        // All 15 GenerativeUIPackValidationError errorDescription cases
        let allErrors: [GenerativeUIPackValidationError] = [
            .unsupportedSchema("bad@0"),
            .invalidPackID("bad id"),
            .invalidVersion("1 0"),
            .invalidComponentPrefix("BAD"),
            .reservedHelmsNamespace("helms.core"),
            .templateKindNamespaceMismatch(kind: "other.x", expectedPrefix: "acme.pack."),
            .collidesWithBuiltInComponentKind("chart"),
            .duplicateComponentKind("acme.pack.dup"),
            .unsafeTemplatePath(kind: "acme.pack.card", path: "../evil.json"),
            .dataOnlyPackDeclaresWorker,
            .invalidWorkerProtocol("bad-proto"),
            .unsafeWorkerExecutablePath("/bin/sh"),
            .invalidAutoProjectionTarget(ruleID: "r1", templateKind: "acme.pack.missing"),
            .emptyComponentCatalog,
            .limitExceeded(field: "templates", count: 65, limit: 64),
        ]
        for err in allErrors {
            let description = try #require(err.errorDescription)
            #expect(!description.isEmpty)
        }

        // isValidComponentPrefix edge cases
        #expect(GenerativeUIPackManifest.isValidComponentPrefix("acme.pack-1"))
        #expect(!GenerativeUIPackManifest.isValidComponentPrefix(String(repeating: "a", count: 50) + "." + String(repeating: "b", count: 50)))
        #expect(!GenerativeUIPackManifest.isValidComponentPrefix("no-dot"))
        #expect(!GenerativeUIPackManifest.isValidComponentPrefix(".empty"))
        #expect(!GenerativeUIPackManifest.isValidComponentPrefix("1num.pack"))
        #expect(!GenerativeUIPackManifest.isValidComponentPrefix("acme.Pack"))

        // isValidTemplatePath edge cases (every scalar branch + rejections)
        #expect(GenerativeUIPackManifest.isValidTemplatePath("Resources/templates/Card_v1-A.openui.json"))
        #expect(!GenerativeUIPackManifest.isValidTemplatePath(""))
        #expect(!GenerativeUIPackManifest.isValidTemplatePath("/Resources/templates/a.openui.json"))
        #expect(!GenerativeUIPackManifest.isValidTemplatePath("\\Resources/templates/a.openui.json"))
        #expect(!GenerativeUIPackManifest.isValidTemplatePath("Resources/templates/a\\b.openui.json"))
        #expect(!GenerativeUIPackManifest.isValidTemplatePath("Resources/templates/a\0b.openui.json"))
        #expect(!GenerativeUIPackManifest.isValidTemplatePath("Resources/templates/.openui.json"))
        #expect(!GenerativeUIPackManifest.isValidTemplatePath("Resources/templates/../a.openui.json"))
        #expect(!GenerativeUIPackManifest.isValidTemplatePath("Resources/templates/./a.openui.json"))
        #expect(!GenerativeUIPackManifest.isValidTemplatePath("Resources/templates//a.openui.json"))
        #expect(!GenerativeUIPackManifest.isValidTemplatePath("Resources/templates/bad$char.openui.json"))
        #expect(!GenerativeUIPackManifest.isValidTemplatePath("Resources/templates/" + String(repeating: "a", count: 240) + ".openui.json"))

        // Executable pack with valid + invalid worker paths, protocol, limits, built-in collision, namespace mismatch, duplicate
        let validWorkerPack = GenerativeUIPackManifest(
            packID: "acme.Exec_1+build-2",
            version: "1.0.0+rc1",
            componentPrefix: "acme.exec",
            tier: .executable,
            templates: [],
            worker: GenerativeUIWorkerDescriptor(
                protocolSchema: GenerativeUIPackContractID.workerProtocolSchema,
                executablePath: "bin/worker",
                componentKinds: ["acme.exec.live"],
                maxMemoryMiB: 128,
                maxCPUPercent: 50,
                idleTimeoutSeconds: 60
            ),
            autoProjections: [
                GenerativeUIAutoProjectionRule(id: "auto-1", matchSource: "s", templateKind: "acme.exec.live")
            ],
            skills: ["skill-a"]
        )
        #expect(validWorkerPack.validationErrors(trustTier: .externalPublic).isEmpty)

        // Exercise every invalid manifest branch at once
        let tooManyTemplates = (0...GenerativeUIPackManifest.maxTemplates).map { idx in
            GenerativeUITemplateEntry(
                kind: "acme.bad.t\(idx)",
                displayName: "T\(idx)",
                category: "Test",
                templatePath: "Resources/templates/t\(idx).openui.json"
            )
        }
        let tooManyRules = (0...GenerativeUIPackManifest.maxAutoProjections).map { idx in
            GenerativeUIAutoProjectionRule(id: "r\(idx)", matchSource: "m", templateKind: "acme.bad.t0")
        }
        let tooManySkills = (0...GenerativeUIPackManifest.maxSkills).map { "s\($0)" }
        let limitManifest = GenerativeUIPackManifest(
            schema: "wrong-schema",
            packID: "invalid pack!",
            version: " 1.0 ",
            componentPrefix: "acme.bad",
            tier: .dataOnly,
            templates: tooManyTemplates,
            worker: GenerativeUIWorkerDescriptor(executablePath: "bin/w", componentKinds: ["acme.bad.w"]),
            autoProjections: tooManyRules,
            skills: tooManySkills
        )
        let limitErrors = limitManifest.validationErrors(trustTier: .externalPublic)
        #expect(limitErrors.contains(.unsupportedSchema("wrong-schema")))
        #expect(limitErrors.contains(.invalidPackID("invalid pack!")))
        #expect(limitErrors.contains(.invalidVersion(" 1.0 ")))
        #expect(limitErrors.contains(.dataOnlyPackDeclaresWorker))
        #expect(limitErrors.contains(.limitExceeded(field: "templates", count: 65, limit: 64)))
        #expect(limitErrors.contains(.limitExceeded(field: "autoProjections", count: 33, limit: 32)))
        #expect(limitErrors.contains(.limitExceeded(field: "skills", count: 17, limit: 16)))

        // Executable worker bad paths, bad protocol, built-in collision, namespace mismatch, duplicate, limit exceeded
        for badWorkerPath in ["", "/abs/worker", "\\win", "a\\b", "a\0b", "bin/../w", "bin/./w", "bin//w", String(repeating: "w", count: 250)] {
            let m = GenerativeUIPackManifest(
                packID: "acme.worker",
                version: "1.0.0",
                componentPrefix: "acme.worker",
                tier: .executable,
                templates: [],
                worker: GenerativeUIWorkerDescriptor(
                    protocolSchema: "wrong@0",
                    executablePath: badWorkerPath,
                    componentKinds: ["chart", "other.bad", "acme.worker.ok", "acme.worker.ok"]
                ),
                autoProjections: [
                    GenerativeUIAutoProjectionRule(id: "bad-rule", matchSource: "x", templateKind: "acme.worker.missing")
                ]
            )
            let errs = m.validationErrors(trustTier: .externalPublic)
            #expect(errs.contains(.invalidWorkerProtocol("wrong@0")))
            #expect(errs.contains(.unsafeWorkerExecutablePath(badWorkerPath)))
            #expect(errs.contains(.collidesWithBuiltInComponentKind("chart")))
            #expect(errs.contains(.templateKindNamespaceMismatch(kind: "other.bad", expectedPrefix: "acme.worker.")))
            #expect(errs.contains(.duplicateComponentKind("acme.worker.ok")))
            #expect(errs.contains(.invalidAutoProjectionTarget(ruleID: "bad-rule", templateKind: "acme.worker.missing")))
        }

        // Worker componentKinds limit exceeded & empty catalog
        let tooManyWorkerKinds = (0...GenerativeUIPackManifest.maxWorkerComponentKinds).map { "acme.wk.k\($0)" }
        let workerLimitManifest = GenerativeUIPackManifest(
            packID: "acme.wk",
            version: "1.0.0",
            componentPrefix: "acme.wk",
            tier: .executable,
            templates: [],
            worker: GenerativeUIWorkerDescriptor(executablePath: "bin/w", componentKinds: tooManyWorkerKinds)
        )
        #expect(workerLimitManifest.validationErrors().contains(.limitExceeded(field: "worker.componentKinds", count: 65, limit: 64)))

        let emptyCatalog = GenerativeUIPackManifest(
            packID: "acme.empty",
            version: "1.0.0",
            componentPrefix: "acme.empty",
            tier: .dataOnly,
            templates: []
        )
        #expect(emptyCatalog.validationErrors().contains(.emptyComponentCatalog))
        #expect(throws: GenerativeUIPackValidationError.emptyComponentCatalog) {
            try emptyCatalog.validate()
        }

        // Duplicate template & identifier token with non-ASCII / special symbol
        let dupTemplate = GenerativeUIPackManifest(
            packID: "acme.dup",
            version: "1.0.0",
            componentPrefix: "acme.dup",
            templates: [
                GenerativeUITemplateEntry(kind: "acme.dup.a", displayName: "A", category: "C", templatePath: "Resources/templates/a.openui.json"),
                GenerativeUITemplateEntry(kind: "acme.dup.a", displayName: "A2", category: "C", templatePath: "Resources/templates/a.openui.json"),
                GenerativeUITemplateEntry(kind: "acme.dup.bad$", displayName: "Bad", category: "C", templatePath: "Resources/templates/b.openui.json"),
            ]
        )
        let dupErrors = dupTemplate.validationErrors()
        #expect(dupErrors.contains(.duplicateComponentKind("acme.dup.a")))
        #expect(dupErrors.contains(.templateKindNamespaceMismatch(kind: "acme.dup.bad$", expectedPrefix: "acme.dup.")))
    }

    // MARK: - 2. GenerativeUIPackRegistry Comprehensive Coverage

    @Test("GenerativeUIPackRegistry covers error descriptions, bundle decode errors, workers, remount, expandNode, renderPreview, and tier A rendering")
    @MainActor
    func packRegistryFullLifecycleAndErrorCoverage() throws {
        // Descriptor IDs
        let propDesc = GenerativeUIPropDescriptor(name: "title", type: .string, required: true, summary: "Title", maxLength: 80, maxItems: nil)
        #expect(propDesc.id == "title")
        let compDesc = GenerativeUIComponentDescriptor(
            kind: "acme.ui.card",
            packID: "acme.ui",
            packVersion: "1.0.0",
            displayName: "Card",
            category: "Summary",
            summary: "Summary card",
            tier: .dataOnly,
            trustTier: .externalPublic,
            propsSchema: [propDesc],
            slotNames: ["default"],
            syntaxExample: "acme.ui.card(title: \"...\")",
            templatePath: "Resources/templates/card.openui.json"
        )
        #expect(compDesc.id == "acme.ui.card")

        // All 9 GenerativeUIPackRegistryError errorDescription cases
        let allRegistryErrors: [GenerativeUIPackRegistryError] = [
            .missingPackManifest,
            .invalidPackManifest(.emptyComponentCatalog),
            .missingTemplateResource(kind: "acme.ui.card", path: "Resources/templates/card.openui.json"),
            .templateKindMismatch(entryKind: "acme.ui.a", templateKind: "acme.ui.b"),
            .templateDecodeFailed(path: "Resources/templates/a.openui.json", detail: "bad json"),
            .componentKindConflict(kind: "acme.ui.card", existingPackID: "acme.other"),
            .templateNotFound(kind: "acme.ui.unknown"),
            .expansionFailed(.missingRequiredProp("title")),
            .previewExceedsByteLimit(actual: 40_000, limit: 32_768),
        ]
        for err in allRegistryErrors {
            #expect(!(try #require(err.errorDescription)).isEmpty)
        }

        // Bundle decode error paths
        #expect(throws: GenerativeUIPackRegistryError.missingPackManifest) {
            _ = try GenerativeUIPackBundle.decode(verifiedJSONResources: [:])
        }
        do {
            _ = try GenerativeUIPackBundle.decode(verifiedJSONResources: [
                GenerativeUIPackContractID.packManifestResourcePath: Data("{not json".utf8)
            ])
            Issue.record("Expected templateDecodeFailed for malformed manifest")
        } catch let err as GenerativeUIPackRegistryError {
            if case .templateDecodeFailed = err {} else { Issue.record("Unexpected error: \(err)") }
        }

        let badManifestData = try JSONEncoder().encode(
            GenerativeUIPackManifest(packID: "acme.empty", version: "1.0.0", componentPrefix: "acme.empty", templates: [])
        )
        #expect(throws: GenerativeUIPackRegistryError.invalidPackManifest(.emptyComponentCatalog)) {
            _ = try GenerativeUIPackBundle.decode(verifiedJSONResources: [
                GenerativeUIPackContractID.packManifestResourcePath: badManifestData
            ])
        }

        let cardPath = "Resources/templates/card.openui.json"
        let validManifest = GenerativeUIPackManifest(
            packID: "acme.alpha",
            version: "1.0.0",
            componentPrefix: "acme.alpha",
            tier: .executable,
            templates: [
                GenerativeUITemplateEntry(
                    kind: "acme.alpha.card",
                    displayName: "Alpha Card",
                    category: "Cards",
                    summary: nil,
                    templatePath: cardPath,
                    previewProps: nil
                )
            ],
            worker: GenerativeUIWorkerDescriptor(
                executablePath: "bin/alpha-worker",
                componentKinds: ["acme.alpha.live"]
            )
        )
        let validManifestData = try JSONEncoder().encode(validManifest)

        // Missing template resource
        #expect(throws: GenerativeUIPackRegistryError.missingTemplateResource(kind: "acme.alpha.card", path: cardPath)) {
            _ = try GenerativeUIPackBundle.decode(verifiedJSONResources: [
                GenerativeUIPackContractID.packManifestResourcePath: validManifestData
            ])
        }
        // Malformed template JSON
        do {
            _ = try GenerativeUIPackBundle.decode(verifiedJSONResources: [
                GenerativeUIPackContractID.packManifestResourcePath: validManifestData,
                cardPath: Data("{bad".utf8),
            ])
            Issue.record("Expected templateDecodeFailed")
        } catch let err as GenerativeUIPackRegistryError {
            if case .templateDecodeFailed = err {} else { Issue.record("Unexpected error: \(err)") }
        }
        // Wrong template schema
        let wrongSchemaData = try JSONEncoder().encode(
            Self.makeSimpleTemplate(kind: "acme.alpha.card", schema: "wrong@0")
        )
        #expect(throws: GenerativeUIPackRegistryError.expansionFailed(.unsupportedTemplateSchema("wrong@0"))) {
            _ = try GenerativeUIPackBundle.decode(verifiedJSONResources: [
                GenerativeUIPackContractID.packManifestResourcePath: validManifestData,
                cardPath: wrongSchemaData,
            ])
        }
        // Template kind mismatch
        let wrongKindData = try JSONEncoder().encode(
            Self.makeSimpleTemplate(kind: "acme.alpha.other")
        )
        #expect(throws: GenerativeUIPackRegistryError.templateKindMismatch(entryKind: "acme.alpha.card", templateKind: "acme.alpha.other")) {
            _ = try GenerativeUIPackBundle.decode(verifiedJSONResources: [
                GenerativeUIPackContractID.packManifestResourcePath: validManifestData,
                cardPath: wrongKindData,
            ])
        }

        // Valid bundle decode + template(forKind:) hit & miss
        let validTemplate = Self.makeSimpleTemplate(
            kind: "acme.alpha.card",
            propsSchema: [
                "title": OpenUIPropFieldSpec(type: .string, required: false, defaultValue: .string("Default Title")),
                "text": OpenUIPropFieldSpec(type: .string, required: false, defaultValue: .string("Default Body")),
                "tone": OpenUIPropFieldSpec(type: .tone, required: false, defaultValue: .string("success")),
            ]
        )
        let validTemplateData = try JSONEncoder().encode(validTemplate)
        let bundle = try GenerativeUIPackBundle.decode(
            verifiedJSONResources: [
                GenerativeUIPackContractID.packManifestResourcePath: validManifestData,
                cardPath: validTemplateData,
            ],
            trustTier: .internalPlugin
        )
        #expect(bundle.template(forKind: "acme.alpha.card") == validTemplate)
        #expect(bundle.template(forKind: "acme.alpha.missing") == nil)

        // Mount into isolated registry, test mountPack errors, remount, descriptors (with worker + multi-pack sort), template(forKind:), expandNode, unloadPack
        let rendererReg = PanelNodeRendererRegistry()
        let registry = GenerativeUIPackRegistry(rendererRegistry: rendererReg)

        // Unload non-existent pack leaves revision unchanged
        registry.unloadPack(pluginID: "does.not.exist")
        #expect(registry.revision == 0)

        // mountPack error guards on manually constructed invalid bundles
        let invalidBundle = GenerativeUIPackBundle(
            manifest: GenerativeUIPackManifest(packID: "bad", version: "1", componentPrefix: "acme.b", templates: []),
            templatesByPath: [:]
        )
        #expect(throws: GenerativeUIPackRegistryError.invalidPackManifest(.emptyComponentCatalog)) {
            try registry.mountPack(invalidBundle)
        }
        let missingTemplateBundle = GenerativeUIPackBundle(manifest: validManifest, templatesByPath: [:])
        #expect(throws: GenerativeUIPackRegistryError.missingTemplateResource(kind: "acme.alpha.card", path: cardPath)) {
            try registry.mountPack(missingTemplateBundle)
        }
        let wrongSchemaBundle = GenerativeUIPackBundle(
            manifest: validManifest,
            templatesByPath: [cardPath: Self.makeSimpleTemplate(kind: "acme.alpha.card", schema: "bad@0")]
        )
        #expect(throws: GenerativeUIPackRegistryError.expansionFailed(.unsupportedTemplateSchema("bad@0"))) {
            try registry.mountPack(wrongSchemaBundle)
        }
        let mismatchKindBundle = GenerativeUIPackBundle(
            manifest: validManifest,
            templatesByPath: [cardPath: Self.makeSimpleTemplate(kind: "acme.alpha.wrong")]
        )
        #expect(throws: GenerativeUIPackRegistryError.templateKindMismatch(entryKind: "acme.alpha.card", templateKind: "acme.alpha.wrong")) {
            try registry.mountPack(mismatchKindBundle)
        }

        // Mount valid bundle + second pack (sorted descriptors across packs & worker kinds)
        try registry.mountPack(bundle, allowGenerativeCanvas: false)
        #expect(registry.revision == 1)
        #expect(registry.template(forKind: "acme.alpha.card") == validTemplate)
        #expect(registry.template(forKind: "acme.alpha.none") == nil)
        #expect(registry.renderPolicy(forKind: "acme.alpha.card")?.enforceConfirmForThirdParty == false)

        // Atomic re-mount of same pack increments revision cleanly
        try registry.mountPack(bundle)
        #expect(registry.revision == 2)

        // Mount a second pack to exercise multi-pack descriptor sorting & nested template expansion
        let betaManifest = GenerativeUIPackManifest(
            packID: "acme.beta",
            version: "1.0.0",
            componentPrefix: "acme.beta",
            templates: [
                GenerativeUITemplateEntry(
                    kind: "acme.beta.b",
                    displayName: "Beta B",
                    category: "Beta",
                    summary: "B summary",
                    templatePath: "Resources/templates/b.openui.json",
                    previewProps: ["title": .string("B Preview")]
                ),
                GenerativeUITemplateEntry(
                    kind: "acme.beta.a",
                    displayName: "Beta A",
                    category: "Beta",
                    summary: nil,
                    templatePath: "Resources/templates/a.openui.json",
                    previewProps: nil
                ),
            ]
        )
        let betaBundle = GenerativeUIPackBundle(
            manifest: betaManifest,
            templatesByPath: [
                "Resources/templates/b.openui.json": Self.makeSimpleTemplate(kind: "acme.beta.b"),
                "Resources/templates/a.openui.json": Self.makeSimpleTemplate(
                    kind: "acme.beta.a",
                    propsSchema: ["title": OpenUIPropFieldSpec(type: .string, required: false, defaultValue: .string("A"))],
                    root: OpenUITemplateElementNode(
                        id: "wrap",
                        kind: "acme.beta.b",
                        props: ["title": .ref(path: "props.title", fallback: .literal(.string("A")))]
                    )
                ),
            ],
            trustTier: .externalPublic
        )
        try registry.mountPack(betaBundle)
        let descs = registry.descriptors
        #expect(descs.map(\.kind) == ["acme.alpha.card", "acme.alpha.live", "acme.beta.a", "acme.beta.b"])

        // expandNode: success (including nested macro resolver!), templateNotFound, expansionFailed
        let expandedNested = try registry.expandNode(kind: "acme.beta.a", nodeID: "n1", props: ["title": .string("Nested")])
        #expect(expandedNested.document.isValid)
        #expect(throws: GenerativeUIPackRegistryError.templateNotFound(kind: "acme.missing.x")) {
            _ = try registry.expandNode(kind: "acme.missing.x", nodeID: "n2", props: [:])
        }
        #expect(throws: GenerativeUIPackRegistryError.expansionFailed(.missingRequiredProp("title"))) {
            _ = try registry.expandNode(kind: "acme.beta.b", nodeID: "n3", props: [:])
        }

        // renderPreview: explicit kind, auto-select previewProps != nil, auto-select first template when previewProps == nil, empty catalog error
        let explicitPreview = try GenerativeUIPackRegistry.renderPreview(pack: betaBundle, templateKind: "acme.beta.a")
        #expect(explicitPreview.templateKind == "acme.beta.a")
        let preferredPreview = try GenerativeUIPackRegistry.renderPreview(pack: betaBundle, templateKind: nil)
        #expect(preferredPreview.templateKind == "acme.beta.b")
        let fallbackFirstPreview = try GenerativeUIPackRegistry.renderPreview(pack: bundle, templateKind: nil)
        #expect(fallbackFirstPreview.templateKind == "acme.alpha.card")

        let workerOnlyManifest = GenerativeUIPackManifest(
            packID: "acme.workeronly",
            version: "1.0.0",
            componentPrefix: "acme.workeronly",
            tier: .executable,
            templates: [],
            worker: GenerativeUIWorkerDescriptor(
                executablePath: "bin/worker",
                componentKinds: ["acme.workeronly.live"]
            )
        )
        let emptyWorkerOnlyBundle = GenerativeUIPackBundle(
            manifest: workerOnlyManifest,
            templatesByPath: [:]
        )
        #expect(throws: GenerativeUIPackRegistryError.invalidPackManifest(.emptyComponentCatalog)) {
            _ = try GenerativeUIPackRegistry.renderPreview(pack: emptyWorkerOnlyBundle, templateKind: nil)
        }

        // expandPreviewDocument error branches: invalid manifest, templateNotFound, expansionFailed, previewExceedsByteLimit
        #expect(throws: GenerativeUIPackRegistryError.invalidPackManifest(.emptyComponentCatalog)) {
            _ = try GenerativeUIPackRegistry.expandPreviewDocument(pack: invalidBundle, templateKind: "x")
        }
        #expect(throws: GenerativeUIPackRegistryError.templateNotFound(kind: "acme.beta.nope")) {
            _ = try GenerativeUIPackRegistry.expandPreviewDocument(pack: betaBundle, templateKind: "acme.beta.nope")
        }
        let failingPreviewBundle = GenerativeUIPackBundle(
            manifest: GenerativeUIPackManifest(
                packID: "acme.fail",
                version: "1.0.0",
                componentPrefix: "acme.fail",
                templates: [
                    GenerativeUITemplateEntry(kind: "acme.fail.req", displayName: "Req", category: "C", templatePath: "Resources/templates/r.openui.json")
                ]
            ),
            templatesByPath: ["Resources/templates/r.openui.json": Self.makeSimpleTemplate(kind: "acme.fail.req")]
        )
        #expect(throws: GenerativeUIPackRegistryError.expansionFailed(.missingRequiredProp("title"))) {
            _ = try GenerativeUIPackRegistry.expandPreviewDocument(pack: failingPreviewBundle, templateKind: "acme.fail.req")
        }

        // Exceed 32 KiB preview cap with a 50-item repeat of 800-byte strings
        let hugeItems: [PolyglotJSONValue] = (0..<50).map { idx in
            .string("item-\(idx)-" + String(repeating: "x", count: 800))
        }
        let hugeTemplate = OpenUITemplateDocument(
            kind: "acme.huge.list",
            propsSchema: ["items": OpenUIPropFieldSpec(type: .array, required: true, maxItems: 64)],
            root: OpenUITemplateElementNode(
                id: "col",
                kind: "column",
                children: [
                    .each(
                        sourcePath: "props.items",
                        alias: "row",
                        maxItems: 64,
                        template: [
                            .node(OpenUITemplateElementNode(id: "lbl", kind: "label", text: .ref(path: "row", fallback: nil)))
                        ],
                        empty: []
                    )
                ]
            )
        )
        let hugeBundle = GenerativeUIPackBundle(
            manifest: GenerativeUIPackManifest(
                packID: "acme.huge",
                version: "1.0.0",
                componentPrefix: "acme.huge",
                templates: [
                    GenerativeUITemplateEntry(
                        kind: "acme.huge.list",
                        displayName: "Huge",
                        category: "C",
                        templatePath: "Resources/templates/h.openui.json",
                        previewProps: ["items": .array(hugeItems)]
                    )
                ]
            ),
            templatesByPath: ["Resources/templates/h.openui.json": hugeTemplate]
        )
        do {
            _ = try GenerativeUIPackRegistry.expandPreviewDocument(pack: hugeBundle, templateKind: "acme.huge.list")
            Issue.record("Expected previewExceedsByteLimit")
        } catch let err as GenerativeUIPackRegistryError {
            if case .previewExceedsByteLimit = err {} else { Issue.record("Unexpected error: \(err)") }
        }

        // Render mounted node with nil props + title/text/tone forwarding (covers renderTierAMacro nil props & title/text/tone branches)
        let store = PanelProjectionStore()
        let nodeWithNilProps = PolyglotPanelNode(
            id: "alpha-1",
            kind: PolyglotPanelComponentKind(rawValue: "acme.alpha.card"),
            title: "Forwarded Title",
            text: "Forwarded Text",
            tone: .warning,
            props: nil,
            children: nil
        )
        let rendered = ImageRenderer(
            content: PolyglotPanelNodeView(
                node: nodeWithNilProps,
                store: store,
                registry: rendererReg,
                enforceConfirmForThirdParty: false
            )
            .frame(width: 420)
            .environment(\.workshopTheme, .helms)
        )
        #expect(rendered.cgImage != nil)

        // Render failing Tier A node (missing required prop on acme.beta.b) -> PanelUnsupportedNodeFallbackView
        let failingNode = PolyglotPanelNode(
            id: "beta-fail",
            kind: PolyglotPanelComponentKind(rawValue: "acme.beta.b"),
            props: nil
        )
        let renderedFail = ImageRenderer(
            content: PolyglotPanelNodeView(
                node: failingNode,
                store: store,
                registry: rendererReg,
                enforceConfirmForThirdParty: true
            )
            .frame(width: 420)
            .environment(\.workshopTheme, .helms)
        )
        #expect(renderedFail.cgImage != nil)

        // Unload mounted packs cleanly
        registry.unloadPack(pluginID: "acme.alpha")
        registry.unloadPack(pluginID: "acme.beta")
        #expect(registry.mountedPacks.isEmpty)
    }

    // MARK: - 3. DeclarativeMacroExpander AST, Codable, Errors & Engine Coverage

    @Test("DeclarativeMacroExpander covers all Codable AST encode/decode round-trips, decoding errors, and all 19 MacroExpansionError descriptions")
    func macroExpanderASTCodableAndErrorDescriptions() throws {
        // DynamicASTKey intValue coverage
        #expect(DynamicASTKey(intValue: 42) == nil)
        #expect(DynamicASTKey(stringValue: "hello")?.intValue == nil)

        // Default Codable init(from:) paths
        let defaultLimits = try JSONDecoder().decode(OpenUITemplateLimits.self, from: Data("{}".utf8))
        #expect(defaultLimits.maxDepth == OpenUITemplateLimits.hardMaxDepth)
        let defaultPropSpec = try JSONDecoder().decode(OpenUIPropFieldSpec.self, from: Data(#"{"type":"string"}"#.utf8))
        #expect(defaultPropSpec.required == false)
        let directSlotSpec = OpenUISlotSpec(maxChildren: 4, allowedKinds: ["badge"])
        #expect(directSlotSpec.maxChildren == 4)
        let defaultSlotSpec = try JSONDecoder().decode(OpenUISlotSpec.self, from: Data("{}".utf8))
        #expect(defaultSlotSpec.maxChildren == 8)

        // OpenUIPredicate encode & decode round-trip for ALL 11 cases + object-form decode
        let allPredicates: [OpenUIPredicate] = [
            .exists("props.a"),
            .nonEmpty("props.b"),
            .equals(ref: "props.c", value: .int(7)),
            .inSet(ref: "props.d", values: [.string("x"), .string("y")]),
            .gt(ref: "props.n", number: 1.5),
            .gte(ref: "props.n", number: 2.0),
            .lt(ref: "props.n", number: 9.0),
            .lte(ref: "props.n", number: 10.0),
            .not(.exists("props.z")),
            .all([.exists("props.a"), .nonEmpty("props.b")]),
            .any([.gt(ref: "props.n", number: 0), .lt(ref: "props.n", number: 0)]),
        ]
        for pred in allPredicates {
            let encoded = try JSONEncoder().encode(pred)
            let decoded = try JSONDecoder().decode(OpenUIPredicate.self, from: encoded)
            #expect(decoded == pred)
        }
        // Object forms of equals & in
        let eqObj = try JSONDecoder().decode(OpenUIPredicate.self, from: Data(#"{"equals":{"ref":"props.a","value":true}}"#.utf8))
        #expect(eqObj == .equals(ref: "props.a", value: .bool(true)))
        let inObj = try JSONDecoder().decode(OpenUIPredicate.self, from: Data(#"{"in":{"ref":"props.a","values":["x","y"]}}"#.utf8))
        #expect(inObj == .inSet(ref: "props.a", values: [.string("x"), .string("y")]))

        // OpenUIPredicate decoding error paths
        let manyClauses = Array(repeating: #"{"exists":"props.a"}"#, count: 33).joined(separator: ",")
        let badPredicates = [
            "{}",
            #"{"exists":"a","nonEmpty":"b"}"#,
            #"{"unknownOp":"a"}"#,
            #"{"equals":["onlyOne"]}"#,
            #"{"in":{"ref":"a","wrong":[]}}"#,
            #"{"gt":["props.n","not-a-number"]}"#,
            "{\"all\":[\(manyClauses)]}",
            "{\"any\":[\(manyClauses)]}",
        ]
        for raw in badPredicates {
            #expect(throws: DecodingError.self) {
                _ = try JSONDecoder().decode(OpenUIPredicate.self, from: Data(raw.utf8))
            }
        }

        // OpenUIValueExpr encode & decode round-trip for ALL 8 cases
        let allExprs: [OpenUIValueExpr] = [
            .literal(.string("hi")),
            .array([.literal(.int(1)), .literal(.bool(true))]),
            .object(["k": .literal(.double(2.5))]),
            .ref(path: "props.title", fallback: .literal(.string("fb"))),
            .template("Hello {{props.title}}"),
            .mapTone(ref: "props.status", cases: ["ok": "success"], defaultTone: "neutral"),
            .cond(predicate: .exists("props.title"), thenExpr: .literal(.string("yes")), elseExpr: .literal(.string("no"))),
            .mapArray(sourcePath: "props.items", alias: "row", maxItems: 10, itemExpr: .ref(path: "row", fallback: nil)),
        ]
        for expr in allExprs {
            let encoded = try JSONEncoder().encode(expr)
            let decoded = try JSONDecoder().decode(OpenUIValueExpr.self, from: encoded)
            #expect(decoded == expr)
        }
        // $mapArray default alias ("item")
        let defaultMapArray = try JSONDecoder().decode(
            OpenUIValueExpr.self,
            from: Data(#"{"$mapArray":"props.items","item":{"$ref":"item"}}"#.utf8)
        )
        #expect(defaultMapArray == .mapArray(sourcePath: "props.items", alias: "item", maxItems: nil, itemExpr: .ref(path: "item", fallback: nil)))

        // OpenUIValueExpr decoding error paths
        let badExprs = [
            #"{"$ref":"props.a","extra":1}"#,
            #"{"$template":"hi","extra":1}"#,
            #"{"$mapTone":{"ref":"a","cases":{}},"extra":1}"#,
            #"{"$mapTone":{"ref":"a","cases":{},"badKey":1}}"#,
            #"{"$cond":{"exists":"a"}}"#,
            #"{"$mapArray":"props.items"}"#,
            #"{"$evil":true}"#,
        ]
        for raw in badExprs {
            #expect(throws: DecodingError.self) {
                _ = try JSONDecoder().decode(OpenUIValueExpr.self, from: Data(raw.utf8))
            }
        }

        // OpenUITemplateElementNode & OpenUITemplateDocument unexpected key errors + default propsSchema
        #expect(throws: DecodingError.self) {
            _ = try JSONDecoder().decode(OpenUITemplateElementNode.self, from: Data(#"{"id":"a","kind":"label","bogus":1}"#.utf8))
        }
        #expect(throws: DecodingError.self) {
            _ = try JSONDecoder().decode(OpenUITemplateDocument.self, from: Data(#"{"schema":"workshop-openui-template@1","kind":"a.b.c","root":{"id":"r","kind":"label"},"bogus":1}"#.utf8))
        }
        let minimalDoc = try JSONDecoder().decode(
            OpenUITemplateDocument.self,
            from: Data(#"{"schema":"workshop-openui-template@1","kind":"a.b.c","root":{"id":"r","kind":"label"}}"#.utf8)
        )
        #expect(minimalDoc.propsSchema.isEmpty)

        // OpenUITemplateChild encode & decode round-trip for ALL 4 cases (with & without optional else/empty/fallback + single-child form)
        let leaf = OpenUITemplateElementNode(id: "l", kind: "label", text: .literal(.string("x")))
        let allChildren: [OpenUITemplateChild] = [
            .node(leaf),
            .when(predicate: .exists("props.a"), thenChildren: [.node(leaf)], elseChildren: [.node(leaf)]),
            .when(predicate: .exists("props.a"), thenChildren: [.node(leaf)], elseChildren: []),
            .each(sourcePath: "props.items", alias: "it", maxItems: 5, template: [.node(leaf)], empty: [.node(leaf)]),
            .each(sourcePath: "props.items", alias: "it", maxItems: nil, template: [.node(leaf)], empty: []),
            .slot(name: "body", fallback: [.node(leaf)]),
            .slot(name: "body", fallback: []),
        ]
        for child in allChildren {
            let encoded = try JSONEncoder().encode(child)
            let decoded = try JSONDecoder().decode(OpenUITemplateChild.self, from: encoded)
            #expect(decoded == child)
        }
        // $each default alias ("item") & single-child decode
        let eachSingle = try JSONDecoder().decode(
            OpenUITemplateChild.self,
            from: Data(#"{"$each":"props.list","template":{"id":"x","kind":"label"}}"#.utf8)
        )
        if case .each(_, let alias, _, let tpl, _) = eachSingle {
            #expect(alias == "item" && tpl.count == 1)
        } else {
            Issue.record("Expected .each")
        }
        // Bad OpenUITemplateChild combinators
        let badChildren = [
            #"{"$when":{"exists":"a"}}"#,
            #"{"$each":"props.a"}"#,
            #"{"$slot":"body","extra":1}"#,
            #"{"$unknown":"x"}"#,
        ]
        for raw in badChildren {
            #expect(throws: DecodingError.self) {
                _ = try JSONDecoder().decode(OpenUITemplateChild.self, from: Data(raw.utf8))
            }
        }

        // MacroExpansionBudget.effectiveRepeatLimit(localMax: nil) & non-nil
        let budget = MacroExpansionBudget(limits: OpenUITemplateLimits(maxRepeatItems: 20))
        #expect(budget.effectiveRepeatLimit(localMax: nil) == 20)
        #expect(budget.effectiveRepeatLimit(localMax: 5) == 5)

        // All 19 MacroExpansionError errorDescription cases
        let allMacroErrors: [MacroExpansionError] = [
            .unsupportedTemplateSchema("bad@0"),
            .invalidTemplateDefinition("bad"),
            .missingRequiredProp("title"),
            .propTypeMismatch(field: "count", expected: .int),
            .propEnumViolation(field: "env"),
            .propMaxLengthExceeded(field: "title", actual: 100, limit: 10),
            .propMaxItemsExceeded(field: "items", actual: 10, limit: 5),
            .invalidToneValue("neon"),
            .invalidPathExpression("$bad"),
            .invalidLoopAlias("props"),
            .typeMismatch(context: "title", expected: "string"),
            .budgetExceeded(kind: .maxDepth, limit: 16),
            .macroCycleDetected(kind: "acme.a.loop"),
            .undeclaredSlot("missing"),
            .slotChildLimitExceeded(slot: "body", actual: 3, limit: 1),
            .slotDisallowedKind(slot: "body", kind: "chart"),
            .generativeCanvasNotPermitted(nodeID: "c1"),
            .generativeCanvasPolicyDenied(nodeID: "c1", reason: "empty"),
            .invalidOutputDocument(["err1", "err2"]),
        ]
        for err in allMacroErrors {
            #expect(!(try #require(err.errorDescription)).isEmpty)
        }
    }

    @Test("DeclarativeMacroExpander covers every predicate, value expression, prop type, slot ingestion, path validation, and output trust branch")
    func macroExpanderEngineExhaustiveBranches() throws {
        // Basic validation errors
        let validTpl = Self.makeSimpleTemplate(kind: "acme.t.ok")
        #expect(throws: MacroExpansionError.invalidTemplateDefinition("invocationNodeID must not be empty.")) {
            _ = try DeclarativeMacroExpander.expand(template: validTpl, invocationNodeID: "  ")
        }
        #expect(throws: MacroExpansionError.unsupportedTemplateSchema("bad")) {
            _ = try DeclarativeMacroExpander.expand(template: Self.makeSimpleTemplate(kind: "acme.t.ok", schema: "bad"), invocationNodeID: "n1")
        }
        #expect(throws: MacroExpansionError.invalidTemplateDefinition("template.kind must not be empty.")) {
            _ = try DeclarativeMacroExpander.expand(template: Self.makeSimpleTemplate(kind: "  "), invocationNodeID: "n1")
        }
        #expect(throws: MacroExpansionError.invalidTemplateDefinition("Element node id must not be empty.")) {
            let t = Self.makeSimpleTemplate(kind: "acme.t.badid", propsSchema: [:], root: OpenUITemplateElementNode(id: " ", kind: "label"))
            _ = try DeclarativeMacroExpander.expand(template: t, invocationNodeID: "n1")
        }
        #expect(throws: MacroExpansionError.invalidTemplateDefinition("Element node 'r' kind must not be empty.")) {
            let t = Self.makeSimpleTemplate(kind: "acme.t.badkind", propsSchema: [:], root: OpenUITemplateElementNode(id: "r", kind: " "))
            _ = try DeclarativeMacroExpander.expand(template: t, invocationNodeID: "n1")
        }

        // validateProps across all 7 OpenUIPropType cases + enum matching + errors
        let schema: [String: OpenUIPropFieldSpec] = [
            "str": OpenUIPropFieldSpec(type: .string, required: false, maxLength: 5),
            "num": OpenUIPropFieldSpec(type: .int, required: false),
            "flt": OpenUIPropFieldSpec(type: .double, required: false),
            "flag": OpenUIPropFieldSpec(type: .bool, required: false),
            "tone": OpenUIPropFieldSpec(type: .tone, required: false, enumValues: [.string("ok"), .string("warn")]),
            "arr": OpenUIPropFieldSpec(type: .array, required: false, maxItems: 2),
            "obj": OpenUIPropFieldSpec(type: .object, required: false),
        ]
        let okProps = try DeclarativeMacroExpander.validateProps([
            "str": .string("hi"),
            "num": .int(3),
            "flt": .int(4), // int accepted as double
            "flag": .bool(true),
            "tone": .string("success"), // tone enum alias matches "ok"
            "arr": .array([.int(1)]),
            "obj": .object(["a": .bool(false)]),
        ], against: schema)
        #expect(okProps["flt"] == .double(4))
        #expect(okProps["tone"] == .string("success"))
        let okDouble = try DeclarativeMacroExpander.validateProps(["flt": .double(3.5)], against: schema)
        #expect(okDouble["flt"] == .double(3.5))

        // Type mismatches & limit errors for every OpenUIPropType
        #expect(throws: MacroExpansionError.propTypeMismatch(field: "str", expected: .string)) {
            _ = try DeclarativeMacroExpander.validateProps(["str": .int(1)], against: schema)
        }
        #expect(throws: MacroExpansionError.propMaxLengthExceeded(field: "str", actual: 6, limit: 5)) {
            _ = try DeclarativeMacroExpander.validateProps(["str": .string("123456")], against: schema)
        }
        #expect(throws: MacroExpansionError.propTypeMismatch(field: "num", expected: .int)) {
            _ = try DeclarativeMacroExpander.validateProps(["num": .string("1")], against: schema)
        }
        #expect(throws: MacroExpansionError.propTypeMismatch(field: "flt", expected: .double)) {
            _ = try DeclarativeMacroExpander.validateProps(["flt": .string("x")], against: schema)
        }
        #expect(throws: MacroExpansionError.propTypeMismatch(field: "flag", expected: .bool)) {
            _ = try DeclarativeMacroExpander.validateProps(["flag": .int(1)], against: schema)
        }
        #expect(throws: MacroExpansionError.propTypeMismatch(field: "tone", expected: .tone)) {
            _ = try DeclarativeMacroExpander.validateProps(["tone": .int(1)], against: schema)
        }
        #expect(throws: MacroExpansionError.invalidToneValue("magenta")) {
            _ = try DeclarativeMacroExpander.validateProps(["tone": .string("magenta")], against: schema)
        }
        #expect(throws: MacroExpansionError.propEnumViolation(field: "tone")) {
            _ = try DeclarativeMacroExpander.validateProps(["tone": .string("danger")], against: schema)
        }
        #expect(throws: MacroExpansionError.propTypeMismatch(field: "arr", expected: .array)) {
            _ = try DeclarativeMacroExpander.validateProps(["arr": .string("nope")], against: schema)
        }
        #expect(throws: MacroExpansionError.propMaxItemsExceeded(field: "arr", actual: 3, limit: 2)) {
            _ = try DeclarativeMacroExpander.validateProps(["arr": .array([.int(1), .int(2), .int(3)])], against: schema)
        }
        #expect(throws: MacroExpansionError.propTypeMismatch(field: "obj", expected: .object)) {
            _ = try DeclarativeMacroExpander.validateProps(["obj": .array([])], against: schema)
        }

        // Exercise ALL predicates, evaluateOptionalString (null/int/double/bool), evaluateOptionalTone (null),
        // $template unclosed "{{", $ref null without fallback, $cond false without else, $mapTone without defaultTone, $mapArray on null
        let kitchenSink = OpenUITemplateDocument(
            kind: "acme.t.sink",
            propsSchema: [
                "intVal": OpenUIPropFieldSpec(type: .int),
                "dblVal": OpenUIPropFieldSpec(type: .double),
                "boolVal": OpenUIPropFieldSpec(type: .bool),
                "strVal": OpenUIPropFieldSpec(type: .string),
                "arrVal": OpenUIPropFieldSpec(type: .array),
                "objVal": OpenUIPropFieldSpec(type: .object),
                "nullArr": OpenUIPropFieldSpec(type: .array),
            ],
            slots: ["body": OpenUISlotSpec(maxChildren: 4)],
            root: OpenUITemplateElementNode(
                id: "col",
                kind: "column",
                title: .ref(path: "props.missing", fallback: nil), // null optional string
                text: .template("Int={{props.intVal}} Missing={{props.missing}} Unclosed={{oops"),
                tone: .ref(path: "props.missing", fallback: nil), // null optional tone
                props: [
                    "fromInt": .ref(path: "props.intVal", fallback: nil),
                    "fromCondNil": .cond(predicate: .exists("props.missing"), thenExpr: .literal(.string("y")), elseExpr: nil),
                    "fromMapToneDefault": .mapTone(ref: "props.missing", cases: ["a": "accent"], defaultTone: nil),
                    "fromMapArrayNil": .mapArray(sourcePath: "props.nullArr", alias: "x_A1", maxItems: nil, itemExpr: .ref(path: "x_A1", fallback: nil)),
                    "fromLiteralNested": .literal(.object(["a": .array([.string("ok"), .int(1), .double(2.0), .bool(true), .null])])),
                    "eqMissingNull": .cond(predicate: .equals(ref: "props.missing", value: .null), thenExpr: .literal(.bool(true)), elseExpr: .literal(.bool(false))),
                    "eqIntDouble": .cond(predicate: .equals(ref: "props.intVal", value: .double(5.0)), thenExpr: .literal(.bool(true)), elseExpr: .literal(.bool(false))),
                    "eqBoolInt": .cond(predicate: .equals(ref: "props.boolVal", value: .int(1)), thenExpr: .literal(.bool(true)), elseExpr: .literal(.bool(false))),
                    "inMissing": .cond(predicate: .inSet(ref: "props.missing", values: [.int(1)]), thenExpr: .literal(.bool(true)), elseExpr: .literal(.bool(false))),
                    "gtNonNum": .cond(predicate: .gt(ref: "props.strVal", number: 1), thenExpr: .literal(.bool(true)), elseExpr: .literal(.bool(false))),
                    "gteTrue": .cond(predicate: .gte(ref: "props.intVal", number: 5), thenExpr: .literal(.bool(true)), elseExpr: .literal(.bool(false))),
                    "ltTrue": .cond(predicate: .lt(ref: "props.dblVal", number: 9.5), thenExpr: .literal(.bool(true)), elseExpr: .literal(.bool(false))),
                    "lteTrue": .cond(predicate: .lte(ref: "props.dblVal", number: 2.5), thenExpr: .literal(.bool(true)), elseExpr: .literal(.bool(false))),
                    "nonEmptyObj": .cond(predicate: .nonEmpty("props.objVal"), thenExpr: .literal(.bool(true)), elseExpr: .literal(.bool(false))),
                    "nonEmptyInt": .cond(predicate: .nonEmpty("props.intVal"), thenExpr: .literal(.bool(true)), elseExpr: .literal(.bool(false))),
                    "nonEmptyArr": .cond(predicate: .nonEmpty("props.arrVal"), thenExpr: .literal(.bool(true)), elseExpr: .literal(.bool(false))),
                    "nonEmptyMissing": .cond(predicate: .nonEmpty("props.missing"), thenExpr: .literal(.bool(true)), elseExpr: .literal(.bool(false))),
                    "allFalse": .cond(predicate: .all([.exists("props.intVal"), .exists("props.missing")]), thenExpr: .literal(.bool(true)), elseExpr: .literal(.bool(false))),
                    "anyFalse": .cond(predicate: .any([.exists("props.missing")]), thenExpr: .literal(.bool(true)), elseExpr: .literal(.bool(false))),
                    "rootPath": .ref(path: "$", fallback: nil),
                ],
                children: [
                    .node(OpenUITemplateElementNode(id: "s-int", kind: "label", title: .ref(path: "props.intVal", fallback: nil))),
                    .node(OpenUITemplateElementNode(id: "s-dbl", kind: "label", title: .ref(path: "props.dblVal", fallback: nil))),
                    .node(OpenUITemplateElementNode(id: "s-bool", kind: "label", title: .ref(path: "props.boolVal", fallback: nil))),
                    .when(predicate: .exists("props.missing"), thenChildren: [], elseChildren: []),
                    .each(sourcePath: "props.nullArr", alias: "e", maxItems: nil, template: [], empty: [.node(OpenUITemplateElementNode(id: "empty-lbl", kind: "label", text: .literal(.string("none"))))]),
                    .slot(name: "body", fallback: []),
                ]
            )
        )

        // Nested macro inside slot + multi-level child subtree in slot
        let innerSlotMacro = OpenUITemplateDocument(
            kind: "acme.t.inner",
            propsSchema: [
                "title": OpenUIPropFieldSpec(type: .string),
                "text": OpenUIPropFieldSpec(type: .string),
                "tone": OpenUIPropFieldSpec(type: .tone),
            ],
            root: OpenUITemplateElementNode(id: "in", kind: "badge", title: .ref(path: "props.title", fallback: nil))
        )
        let nestedSlotNode = PolyglotPanelNode(
            id: "slot-macro",
            kind: PolyglotPanelComponentKind(rawValue: "acme.t.inner"),
            title: "Slot Title",
            text: "Slot Text",
            tone: .success,
            props: nil,
            children: nil
        )
        let multiLevelSlotNode = PolyglotPanelNode(
            id: "slot-wrap",
            kind: .column,
            title: "Wrap",
            text: "Wrap text",
            children: [PolyglotPanelNode(id: "leaf", kind: .label, text: "Nested leaf")]
        )

        let sinkRes = try DeclarativeMacroExpander.expand(
            template: kitchenSink,
            invocationNodeID: "sink-1",
            props: [
                "intVal": .int(5),
                "dblVal": .double(2.5),
                "boolVal": .bool(true),
                "strVal": .string("abc"),
                "arrVal": .array([.string("one")]),
                "objVal": .object(["k": .int(1)]),
            ],
            slotChildren: ["body": [nestedSlotNode, multiLevelSlotNode]],
            templateResolver: { $0 == "acme.t.inner" ? innerSlotMacro : nil }
        )
        #expect(sinkRes.document.isValid)
        #expect(sinkRes.document.root.props?["eqMissingNull"] == .bool(true))
        #expect(sinkRes.document.root.props?["eqIntDouble"] == .bool(true))
        #expect(sinkRes.document.root.props?["eqBoolInt"] == .bool(false))
        #expect(sinkRes.document.root.props?["gteTrue"] == .bool(true))
        #expect(sinkRes.document.root.props?["ltTrue"] == .bool(true))
        #expect(sinkRes.document.root.props?["lteTrue"] == .bool(true))
        #expect(sinkRes.document.root.props?["allFalse"] == .bool(false))
        #expect(sinkRes.document.root.props?["anyFalse"] == .bool(false))

        // Slot cycle detection inside ingestSlotSubtree
        let selfRefSlot = PolyglotPanelNode(id: "cyc", kind: PolyglotPanelComponentKind(rawValue: "acme.t.sink"))
        #expect(throws: MacroExpansionError.macroCycleDetected(kind: "acme.t.sink")) {
            _ = try DeclarativeMacroExpander.expand(
                template: kitchenSink,
                invocationNodeID: "cyc-1",
                slotChildren: ["body": [selfRefSlot]],
                templateResolver: { $0 == "acme.t.sink" ? kitchenSink : nil }
            )
        }

        // Nested macro directly in element tree with title/text/tone forwarding + children
        let outerCallsInner = OpenUITemplateDocument(
            kind: "acme.t.outer",
            root: OpenUITemplateElementNode(
                id: "call",
                kind: "acme.t.inner",
                title: .literal(.string("OuterT")),
                text: .literal(.string("OuterBody")),
                tone: .literal(.string("accent")),
                children: [.node(OpenUITemplateElementNode(id: "c", kind: "label", text: .literal(.string("child"))))]
            )
        )
        let outerRes = try DeclarativeMacroExpander.expand(
            template: outerCallsInner,
            invocationNodeID: "o1",
            templateResolver: { $0 == "acme.t.inner" ? innerSlotMacro : nil }
        )
        #expect(outerRes.document.isValid)

        // Error branches: evaluateOptionalString array mismatch, evaluateOptionalTone invalid/non-string, $mapTone invalid case/default,
        // $each non-array, $mapArray non-array, invalid loop aliases, invalid scope paths, generativeCanvas policy denied, invalidOutputDocument
        let errStringTpl = OpenUITemplateDocument(
            kind: "acme.e.str",
            root: OpenUITemplateElementNode(id: "r", kind: "label", title: .literal(.array([.int(1)])))
        )
        #expect(throws: MacroExpansionError.typeMismatch(context: "title", expected: "string")) {
            _ = try DeclarativeMacroExpander.expand(template: errStringTpl, invocationNodeID: "e1")
        }

        let errToneStr = OpenUITemplateDocument(
            kind: "acme.e.tone1",
            root: OpenUITemplateElementNode(id: "r", kind: "label", tone: .literal(.string("nope")))
        )
        #expect(throws: MacroExpansionError.invalidToneValue("nope")) {
            _ = try DeclarativeMacroExpander.expand(template: errToneStr, invocationNodeID: "e2")
        }
        let errToneType = OpenUITemplateDocument(
            kind: "acme.e.tone2",
            root: OpenUITemplateElementNode(id: "r", kind: "label", tone: .literal(.int(1)))
        )
        #expect(throws: MacroExpansionError.typeMismatch(context: "tone", expected: "string")) {
            _ = try DeclarativeMacroExpander.expand(template: errToneType, invocationNodeID: "e3")
        }

        let errMapToneCase = OpenUITemplateDocument(
            kind: "acme.e.mt1",
            root: OpenUITemplateElementNode(id: "r", kind: "label", props: ["t": .mapTone(ref: "props.x", cases: ["a": "bogus"], defaultTone: nil)])
        )
        #expect(throws: MacroExpansionError.invalidToneValue("bogus")) {
            _ = try DeclarativeMacroExpander.expand(template: errMapToneCase, invocationNodeID: "e4")
        }
        let errMapToneDefault = OpenUITemplateDocument(
            kind: "acme.e.mt2",
            root: OpenUITemplateElementNode(id: "r", kind: "label", props: ["t": .mapTone(ref: "props.x", cases: [:], defaultTone: "bogus")])
        )
        #expect(throws: MacroExpansionError.invalidToneValue("bogus")) {
            _ = try DeclarativeMacroExpander.expand(template: errMapToneDefault, invocationNodeID: "e5")
        }

        let errEachNonArray = OpenUITemplateDocument(
            kind: "acme.e.each",
            propsSchema: ["x": OpenUIPropFieldSpec(type: .string)],
            root: OpenUITemplateElementNode(id: "r", kind: "column", children: [.each(sourcePath: "props.x", alias: "item", maxItems: nil, template: [], empty: [])])
        )
        #expect(throws: MacroExpansionError.typeMismatch(context: "$each(props.x)", expected: "array")) {
            _ = try DeclarativeMacroExpander.expand(template: errEachNonArray, invocationNodeID: "e6", props: ["x": .string("notArr")])
        }

        let errMapArrayNonArray = OpenUITemplateDocument(
            kind: "acme.e.ma",
            propsSchema: ["x": OpenUIPropFieldSpec(type: .string)],
            root: OpenUITemplateElementNode(id: "r", kind: "label", props: ["m": .mapArray(sourcePath: "props.x", alias: "row", maxItems: nil, itemExpr: .ref(path: "row", fallback: nil))])
        )
        #expect(throws: MacroExpansionError.typeMismatch(context: "$mapArray(props.x)", expected: "array")) {
            _ = try DeclarativeMacroExpander.expand(template: errMapArrayNonArray, invocationNodeID: "e7", props: ["x": .string("notArr")])
        }

        // Loop alias validation edge cases (including uppercase, underscore, digit, hyphen rejection, reserved words)
        for badAlias in ["", "props", "loop", "1digit", "bad-alias", "_bad!"] {
            let tpl = OpenUITemplateDocument(
                kind: "acme.e.alias",
                root: OpenUITemplateElementNode(id: "r", kind: "column", children: [.each(sourcePath: "props.missing", alias: badAlias, maxItems: nil, template: [], empty: [])])
            )
            #expect(throws: MacroExpansionError.invalidLoopAlias(badAlias)) {
                _ = try DeclarativeMacroExpander.expand(template: tpl, invocationNodeID: "ea")
            }
        }
        // Valid alias starting with uppercase and underscore + digit
        for goodAlias in ["_Row_1", "Row_A9"] {
            let tpl = OpenUITemplateDocument(
                kind: "acme.ok.alias",
                root: OpenUITemplateElementNode(id: "r", kind: "column", children: [.each(sourcePath: "props.missing", alias: goodAlias, maxItems: nil, template: [], empty: [])])
            )
            _ = try DeclarativeMacroExpander.expand(template: tpl, invocationNodeID: "ga")
        }

        // Path normalization edge cases (empty, >200 bytes, "$foo", "$.", "$.a..b", "$.a!b", valid with uppercase & hyphen & underscore)
        for badPath in ["", String(repeating: "a", count: 205), "$foo", "$.", "$.a..b", "$.a!b"] {
            let tpl = OpenUITemplateDocument(
                kind: "acme.e.path",
                root: OpenUITemplateElementNode(id: "r", kind: "label", title: .ref(path: badPath, fallback: nil))
            )
            #expect(throws: MacroExpansionError.invalidPathExpression(badPath)) {
                _ = try DeclarativeMacroExpander.expand(template: tpl, invocationNodeID: "ep")
            }
        }
        let validPathTpl = OpenUITemplateDocument(
            kind: "acme.ok.path",
            root: OpenUITemplateElementNode(id: "r", kind: "label", title: .ref(path: "$.props.Key_1-A", fallback: .literal(.string("ok"))))
        )
        _ = try DeclarativeMacroExpander.expand(template: validPathTpl, invocationNodeID: "gp")

        // GenerativeCanvas trust invariant: permitted with valid HTML, denied on unsafe HTML (via text & empty fallback)
        let allowedCanvasTpl = OpenUITemplateDocument(
            kind: "acme.ok.canvas",
            root: OpenUITemplateElementNode(id: "c", kind: "generativeCanvas", props: ["html": .literal(.string("<svg></svg>"))])
        )
        let canvasExpanded = try DeclarativeMacroExpander.expand(
            template: allowedCanvasTpl,
            invocationNodeID: "cv1",
            options: MacroExpansionOptions(allowGenerativeCanvas: true)
        )
        #expect(canvasExpanded.document.isValid)

        let deniedCanvasEmptyTpl = OpenUITemplateDocument(
            kind: "acme.bad.canvas",
            root: OpenUITemplateElementNode(id: "c", kind: "generativeCanvas")
        )
        do {
            _ = try DeclarativeMacroExpander.expand(
                template: deniedCanvasEmptyTpl,
                invocationNodeID: "cv2",
                options: MacroExpansionOptions(allowGenerativeCanvas: true)
            )
            Issue.record("Expected generativeCanvasPolicyDenied")
        } catch let err as MacroExpansionError {
            if case .generativeCanvasPolicyDenied = err {} else { Issue.record("Unexpected: \(err)") }
        }

        let deniedCanvasTextTpl = OpenUITemplateDocument(
            kind: "acme.bad.canvas2",
            root: OpenUITemplateElementNode(id: "c", kind: "generativeCanvas", text: .literal(.string("<script>fetch('/x')</script>")))
        )
        do {
            _ = try DeclarativeMacroExpander.expand(
                template: deniedCanvasTextTpl,
                invocationNodeID: "cv3",
                options: MacroExpansionOptions(allowGenerativeCanvas: true)
            )
            Issue.record("Expected generativeCanvasPolicyDenied")
        } catch let err as MacroExpansionError {
            if case .generativeCanvasPolicyDenied = err {} else { Issue.record("Unexpected: \(err)") }
        }

        // invalidOutputDocument (duplicate node IDs inside expanded tree)
        let dupIDTpl = OpenUITemplateDocument(
            kind: "acme.bad.dupid",
            root: OpenUITemplateElementNode(
                id: "col",
                kind: "column",
                children: [
                    .node(OpenUITemplateElementNode(id: "same", kind: "label")),
                    .node(OpenUITemplateElementNode(id: "same", kind: "label")),
                ]
            )
        )
        do {
            _ = try DeclarativeMacroExpander.expand(template: dupIDTpl, invocationNodeID: "dup")
            Issue.record("Expected invalidOutputDocument")
        } catch let err as MacroExpansionError {
            if case .invalidOutputDocument = err {} else { Issue.record("Unexpected: \(err)") }
        }

        // extractSlotChildren all branches (.slot with title, .slot with props["name"], .slot with neither & nil children, props["slot"], default)
        let buckets = DeclarativeMacroExpander.extractSlotChildren(from: [
            PolyglotPanelNode(id: "s1", kind: .slot, title: "header", children: [PolyglotPanelNode(id: "h1", kind: .label)]),
            PolyglotPanelNode(id: "s2", kind: .slot, props: ["name": .string("footer")], children: [PolyglotPanelNode(id: "f1", kind: .label)]),
            PolyglotPanelNode(id: "s3", kind: .slot, children: nil),
            PolyglotPanelNode(id: "c1", kind: .badge, props: ["slot": .string("header")]),
            PolyglotPanelNode(id: "c2", kind: .label),
        ])
        #expect(buckets["header"]?.count == 2)
        #expect(buckets["footer"]?.count == 1)
        #expect(buckets["default"]?.count == 1)
    }

    // MARK: - 4. GenerativeCanvasSurface Policy, View & Live WKWebView Coordinator Coverage

    @Test("GenerativeCanvasPolicy covers resize, command, reply, state patch, bridge value conversion, and async handlers")
    @MainActor
    func canvasPolicyAndBridgeHandlers() async {
        // parseResizeHeight all numeric branches + rejections
        #expect(GenerativeCanvasPolicy.parseResizeHeight(["kind": "resize", "height": Int(300)]) == 300)
        #expect(GenerativeCanvasPolicy.parseResizeHeight(["kind": "resize", "height": NSNumber(value: 450.5)]) == 450.5)
        #expect(GenerativeCanvasPolicy.parseResizeHeight(["kind": "resize", "height": "bad"]) == nil)
        #expect(GenerativeCanvasPolicy.parseResizeHeight(["kind": "resize", "height": Double.nan]) == nil)
        #expect(GenerativeCanvasPolicy.parseResizeHeight(["kind": "resize", "height": -10.0]) == nil)
        #expect(GenerativeCanvasPolicy.parseResizeHeight(["kind": "other", "height": 200]) == nil)

        // parseCommandPayload edge cases & convertBridgeValue all types (String, Bool, Int, Double, Array, Dict, NSNull, unsupported Date)
        #expect(GenerativeCanvasPolicy.parseCommandPayload("not-dict", pluginID: "p", surfaceID: "s") == nil)
        #expect(GenerativeCanvasPolicy.parseCommandPayload(["kind": "reply", "commandID": "x"], pluginID: "p", surfaceID: "s") == nil)
        #expect(GenerativeCanvasPolicy.parseCommandPayload(["kind": "command", "commandID": "   "], pluginID: "p", surfaceID: "s") == nil)
        let parsedCmd = GenerativeCanvasPolicy.parseCommandPayload(
            [
                "kind": "command",
                "commandID": "deploy.run",
                "arguments": [
                    "str": "hello",
                    "bool": NSNumber(value: true),
                    "int": NSNumber(value: 7),
                    "dbl": NSNumber(value: 3.14),
                    "arr": ["a", NSNumber(value: 2), NSNull()],
                    "obj": ["nested": NSNumber(value: false)],
                    "nilVal": NSNull(),
                    "skip": Date(),
                ] as [String: Any],
            ] as [String: Any],
            pluginID: "fallback.plugin",
            surfaceID: "surf-1",
            ownerPluginID: "owned.plugin",
            enforceConfirmForThirdParty: false
        )
        #expect(parsedCmd?.trigger.pluginID == "owned.plugin")
        #expect(parsedCmd?.arguments["bool"] == .bool(true))
        #expect(parsedCmd?.arguments["int"] == .int(7))
        #expect(parsedCmd?.arguments["dbl"] == .double(3.14))
        #expect(parsedCmd?.arguments["nilVal"] == .null)
        #expect(parsedCmd?.arguments["skip"] == nil)

        // parseReplyPayload edge cases
        #expect(GenerativeCanvasPolicy.parseReplyPayload(["kind": "other"], surfaceID: "s") == nil)
        #expect(GenerativeCanvasPolicy.parseReplyPayload(["kind": "reply", "actionID": "  "], surfaceID: "s") == nil)
        let replyWithEmptyLabelAndSummary = GenerativeCanvasPolicy.parseReplyPayload(
            [
                "kind": "reply",
                "actionID": "approve",
                "label": "",
                "summaryMarkdown": "   ",
                "payload": ["ok": NSNumber(value: true), "list": [NSNumber(value: 1)]],
            ] as [String: Any],
            surfaceID: "surf-1",
            blockID: nil,
            sourceThreadID: "t-1"
        )
        #expect(replyWithEmptyLabelAndSummary?.label == "approve")
        #expect(replyWithEmptyLabelAndSummary?.summaryMarkdown == "approve")
        #expect(replyWithEmptyLabelAndSummary?.blockID == "surf-1")

        // parseStatePatchPayload edge cases
        #expect(GenerativeCanvasPolicy.parseStatePatchPayload(["kind": "other"]) == nil)
        #expect(GenerativeCanvasPolicy.parseStatePatchPayload(["kind": "state", "patch": ["": "x", "$workshop.secret": "no"]]) == nil)
        let statePatch = GenerativeCanvasPolicy.parseStatePatchPayload(["kind": "state", "patch": ["count": NSNumber(value: 4)]])
        #expect(statePatch?["count"] == .int(4))

        // handleReplyPayloadAsync, handleStatePatchPayload, handleBridgePayload, handleBridgePayloadAsync (nil & valid)
        let replyDisp = HostPanelReplyDispatcher()
        replyDisp.setHandler { reply in
            PanelReplyDeliveryResult(correlationID: "corr-\(reply.actionID)", status: .sent, message: "Delivered")
        }
        #expect(await GenerativeCanvasPolicy.handleReplyPayloadAsync(["kind": "reply", "actionID": "a"], surfaceID: "s", replyDispatcher: nil) == nil)
        let delivered = await GenerativeCanvasPolicy.handleReplyPayloadAsync(
            ["kind": "reply", "actionID": "a", "label": "Go"],
            surfaceID: "s",
            replyDispatcher: replyDisp
        )
        #expect(delivered?.status == .sent)

        let store = PanelProjectionStore()
        #expect(GenerativeCanvasPolicy.handleStatePatchPayload(["kind": "state", "patch": ["x": 1]], store: nil) == false)
        #expect(GenerativeCanvasPolicy.handleStatePatchPayload(["kind": "state", "patch": ["x": 1]], store: store) == true)

        let cmdDisp = HostAuthorizedPanelCommandDispatcher()
        #expect(GenerativeCanvasPolicy.handleBridgePayload(["commandID": "x"], pluginID: "p", surfaceID: "s", dispatcher: nil) == nil)
        #expect(await GenerativeCanvasPolicy.handleBridgePayloadAsync(["commandID": "x"], pluginID: "p", surfaceID: "s", dispatcher: nil) == nil)
        let asyncRes = await GenerativeCanvasPolicy.handleBridgePayloadAsync(
            ["commandID": "x"],
            pluginID: "p",
            surfaceID: "s",
            dispatcher: cmdDisp
        )
        #expect(asyncRes?.status == .executed)

        // GenerativeCanvasHeightState with explicit non-nil measuredHeight
        let hState = GenerativeCanvasHeightState(preferredHeight: 200, measuredHeight: 420)
        #expect(hState.activeHeight == 420)
    }

    @Test("GenerativeCanvasSurfaceView covers streaming KB/empty placeholder, frozen snapshot fallback, feedback bar confirm/cancel, and live WKWebView Coordinator")
    @MainActor
    func canvasSurfaceViewAndCoordinatorFullCoverage() async throws {
        _ = NSApplication.shared

        // 1. Streaming placeholder with >= 1024 bytes and 0 bytes
        let largeStream = GenerativeCanvasSurfaceView(
            surfaceID: "stream-kb",
            title: nil,
            html: String(repeating: "a", count: 1400),
            isStreaming: true
        )
        let largeImg = ImageRenderer(content: largeStream.frame(width: 480).environment(\.workshopTheme, .helms))
        #expect(largeImg.cgImage != nil)

        let emptyStream = GenerativeCanvasSurfaceView(
            surfaceID: "stream-empty",
            title: "Empty Stream",
            html: "",
            isStreaming: true
        )
        let emptyImg = ImageRenderer(content: emptyStream.frame(width: 480).environment(\.workshopTheme, .helms))
        #expect(emptyImg.cgImage != nil)

        // 2. Frozen snapshot poster fallback when offscreen
        let snapshotImage = NSImage(size: NSSize(width: 120, height: 80))
        let frozenView = GenerativeCanvasSurfaceView(
            surfaceID: "frozen-1",
            title: "Frozen Poster",
            html: "<svg></svg>",
            initialMountedInViewport: false,
            initialFrozenSnapshot: snapshotImage
        )
        let frozenRendered = ImageRenderer(content: frozenView.frame(width: 480).environment(\.workshopTheme, .helms))
        #expect(frozenRendered.cgImage != nil)

        // 3. Feedback bar confirm & cancel button presses
        @MainActor final class CancelTracker {
            var cancelledTokens: [String] = []
        }
        let tracker = CancelTracker()
        let confirmDispatcher = HostAuthorizedPanelCommandDispatcher()
        confirmDispatcher.setCancelConfirmationHandler { token in
            tracker.cancelledTokens.append(token)
        }
        let trigger = PanelCommandTrigger(commandID: "deploy.now", pluginID: "acme.p", surfaceID: "fb-1", safety: .confirmRequired)
        let pending = PanelPendingConfirmationState(trigger: trigger, arguments: [:], token: "tok-1", prompt: "Confirm deploy?")
        let pendingResult = PanelCommandExecutionResult(
            correlationID: "corr-1",
            commandID: "deploy.now",
            status: .confirmationRequired,
            message: "Confirm deploy?",
            confirmationToken: "tok-1"
        )

        let confirmView = GenerativeCanvasSurfaceView(
            surfaceID: "fb-confirm",
            html: "<svg></svg>",
            dispatcher: confirmDispatcher,
            initialMountedInViewport: false,
            initialCommandResult: pendingResult,
            initialPendingConfirmation: pending
        )
        let pressedConfirm = Self.pressAccessibilityButton(titled: "Confirm", in: confirmView)
        #expect(pressedConfirm)
        try await Task.sleep(for: .milliseconds(40))

        let cancelView = GenerativeCanvasSurfaceView(
            surfaceID: "fb-cancel",
            html: "<svg></svg>",
            dispatcher: confirmDispatcher,
            initialMountedInViewport: false,
            initialCommandResult: pendingResult,
            initialPendingConfirmation: pending
        )
        let pressedCancel = Self.pressAccessibilityButton(titled: "Cancel", in: cancelView)
        #expect(pressedCancel)
        #expect(tracker.cancelledTokens == ["tok-1"])

        // 4. Live WKWebView mounted inside NSWindow driving Coordinator:
        //    - decidePolicyFor (allow about:blank + cancel external link)
        //    - createWebViewWith (window.open popup denied -> nil)
        //    - didFinish -> captureSnapshot + applyThemeLive on theme switch
        //    - userContentController: resize, state, reply (all 4 statuses), command (confirmationRequired & executed), unknown message
        final class LiveRecorder {
            var snapshots = 0
            var resizes: [CGFloat] = []
            var commands: [PanelCommandExecutionStatus] = []
            var replies: [PanelReplyDeliveryStatus] = []
            var nextReplyStatus: PanelReplyDeliveryStatus = .sent
        }
        let recorder = LiveRecorder()
        let liveStore = PanelProjectionStore()
        let liveCmdDisp = HostAuthorizedPanelCommandDispatcher()
        let liveReplyDisp = HostPanelReplyDispatcher()
        liveReplyDisp.setHandler { reply in
            PanelReplyDeliveryResult(correlationID: "corr-\(reply.actionID)", status: recorder.nextReplyStatus, message: "ok")
        }

        let liveHTML = """
        <div id="box" style="height:220px;">Live Canvas</div>
        <script>
          window.workshopState({ liveKey: "updated" });
          window.workshopDispatch("live.cmd", { step: 1 });
          window.workshopReply("reply.sent", { ok: true }, "Sent");
          window.open("about:blank");
        </script>
        """

        // Mount full GenerativeCanvasSurfaceView in a live NSWindow with initialMountedInViewport: true
        // so SandboxedCanvasWebViewRepresentable mounts immediately and exercises every Coordinator callback!
        let host = NSHostingView(
            rootView: GenerativeCanvasSurfaceView(
                surfaceID: "live-surface",
                title: "Live Surface",
                html: liveHTML,
                preferredHeight: 180,
                enforceConfirmForThirdParty: true,
                dispatcher: liveCmdDisp,
                replyDispatcher: liveReplyDisp,
                projectionStore: liveStore,
                blockID: "blk-live",
                sourceThreadID: "thr-live",
                initialMountedInViewport: true
            )
            .frame(width: 520, height: 320)
            .environment(\.workshopTheme, .helms)
        )
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 520, height: 320), styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        defer { window.close() }
        host.layoutSubtreeIfNeeded()
        host.displayIfNeeded()

        // Wait briefly on MainActor so WKWebView finishes loading and posts JS bridge messages deterministically.
        for _ in 0..<25 {
            try await Task.sleep(for: .milliseconds(30))
            if liveStore.resolveText(PanelProjectionBinding(projectionKey: "$state", jsonPath: "$.liveKey"), default: "") == "updated" {
                break
            }
        }
        #expect(liveStore.resolveText(PanelProjectionBinding(projectionKey: "$state", jsonPath: "$.liveKey"), default: "") == "updated")

        // Switch theme WITHOUT changing HTML -> exercises updateNSView applyThemeLive()!
        host.rootView = GenerativeCanvasSurfaceView(
            surfaceID: "live-surface",
            title: "Live Surface",
            html: liveHTML,
            preferredHeight: 180,
            enforceConfirmForThirdParty: true,
            dispatcher: liveCmdDisp,
            replyDispatcher: liveReplyDisp,
            projectionStore: liveStore,
            blockID: "blk-live",
            sourceThreadID: "thr-live",
            initialMountedInViewport: true
        )
        .frame(width: 520, height: 320)
        .environment(\.workshopTheme, .helmsLight)
        host.layoutSubtreeIfNeeded()
        try await Task.sleep(for: .milliseconds(150))

        // Trigger reply statuses (.queued, .refused, .unavailable) + HTML update (onChange(of: html) & reload)
        for status in [PanelReplyDeliveryStatus.queued, .refused, .unavailable] {
            recorder.nextReplyStatus = status
            let replyHTML = """
            <div style="height:260px;">Status \(status.rawValue)</div>
            <script>
              window.workshopReply("reply.\(status.rawValue)", {}, "\(status.rawValue)");
            </script>
            """
            host.rootView = GenerativeCanvasSurfaceView(
                surfaceID: "live-surface",
                title: "Live Surface",
                html: replyHTML,
                preferredHeight: 180,
                enforceConfirmForThirdParty: false,
                dispatcher: liveCmdDisp,
                replyDispatcher: liveReplyDisp,
                projectionStore: liveStore,
                blockID: "blk-live",
                sourceThreadID: "thr-live",
                initialMountedInViewport: true
            )
            .frame(width: 520, height: 320)
            .environment(\.workshopTheme, .helmsDark)
            host.layoutSubtreeIfNeeded()
            try await Task.sleep(for: .milliseconds(180))
        }

        // Direct Coordinator checks for remaining branches:
        // - captureSnapshot on zero-bounds webView
        // - decidePolicyFor with external URL -> .cancel
        // - createWebViewWith -> nil
        // - didFinish when theme changed prior to finish -> applyThemeLive
        // - userContentController with unknown message name, invalid payload, and nil replyDispatcher
        let representable = SandboxedCanvasWebViewRepresentable(
            rawHTML: "<svg></svg>",
            theme: .helms,
            surfaceID: "coord-direct",
            blockID: "blk",
            sourceThreadID: nil,
            pluginID: "p",
            ownerPluginID: nil,
            enforceConfirmForThirdParty: false,
            dispatcher: nil,
            replyDispatcher: nil,
            projectionStore: liveStore,
            onSnapshotCaptured: { _ in recorder.snapshots += 1 },
            onResize: { recorder.resizes.append($0) },
            onCommandResult: { res, _, _ in recorder.commands.append(res.status) },
            onReplyResult: { res, _ in recorder.replies.append(res.status) }
        )
        let coord = representable.makeCoordinator()
        let zeroWebView = WKWebView(frame: .zero)
        coord.captureSnapshot(from: zeroWebView) // guard bounds > 0 false branch

        // Trigger external navigation cancellation & didFinish theme-mismatch & non-matching script message via live WKWebView
        let extraController = WKUserContentController()
        extraController.add(coord, name: GenerativeCanvasPolicy.messageHandlerName)
        extraController.add(coord, name: "otherHandler")
        let extraConfig = WKWebViewConfiguration()
        extraConfig.websiteDataStore = .nonPersistent()
        extraConfig.userContentController = extraController
        let testWebView = WKWebView(frame: NSRect(x: 0, y: 0, width: 200, height: 150), configuration: extraConfig)
        testWebView.navigationDelegate = coord
        testWebView.uiDelegate = coord
        coord.lastAppliedThemeID = "helms"
        coord.latestTheme = .ink
        testWebView.loadHTMLString("""
        <!DOCTYPE html><html><body><script>
          window.webkit.messageHandlers.otherHandler.postMessage({});
          window.webkit.messageHandlers.\(GenerativeCanvasPolicy.messageHandlerName).postMessage({kind:"reply",actionID:"nilDisp"});
          window.webkit.messageHandlers.\(GenerativeCanvasPolicy.messageHandlerName).postMessage({kind:"unknown"});
        </script></body></html>
        """, baseURL: nil)
        try await Task.sleep(for: .milliseconds(150))
        testWebView.load(URLRequest(url: URL(string: "https://example.com/blocked")!))
        try await Task.sleep(for: .milliseconds(100))

        // Cleanup via dismantleNSView
        extraController.removeScriptMessageHandler(forName: "otherHandler")
        SandboxedCanvasWebViewRepresentable.dismantleNSView(testWebView, coordinator: coord)

        // Ensure view disappears cleanly (onDisappear)
        window.contentView = NSView()
    }
}
