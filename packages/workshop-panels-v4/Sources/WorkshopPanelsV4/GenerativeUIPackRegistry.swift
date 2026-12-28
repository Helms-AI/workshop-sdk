import Foundation
import Observation
import SwiftUI
import UIBase
import WorkshopTheme
import WorkshopUI

// MARK: - Component Catalog Descriptors & Verified Pack Bundles

/// Strictly typed property descriptor projected into `GenerativeUIPromptCompiler` & `workshop_ui_catalog`.
public struct GenerativeUIPropDescriptor: Identifiable, Sendable, Equatable, Hashable, Codable {
    public var id: String { name }
    public let name: String
    public let type: OpenUIPropType
    public let required: Bool
    public let summary: String?
    public let maxLength: Int?
    public let maxItems: Int?

    public init(
        name: String,
        type: OpenUIPropType,
        required: Bool = false,
        summary: String? = nil,
        maxLength: Int? = nil,
        maxItems: Int? = nil
    ) {
        self.name = name
        self.type = type
        self.required = required
        self.summary = summary
        self.maxLength = maxLength
        self.maxItems = maxItems
    }
}

/// Strictly typed descriptor for a mounted Generative UI component (consumed by prompt compiler & catalog MCP).
public struct GenerativeUIComponentDescriptor: Identifiable, Sendable, Equatable, Hashable, Codable {
    public var id: String { kind }
    public let kind: String
    public let packID: String
    public let packVersion: String
    public let displayName: String
    public let category: String
    public let summary: String
    public let tier: GenerativeUIPackTier
    public let trustTier: GenerativeUIPackTrustTier
    public let propsSchema: [GenerativeUIPropDescriptor]
    public let slotNames: [String]
    public let syntaxExample: String
    public let templatePath: String?

    public init(
        kind: String,
        packID: String,
        packVersion: String,
        displayName: String,
        category: String,
        summary: String,
        tier: GenerativeUIPackTier,
        trustTier: GenerativeUIPackTrustTier,
        propsSchema: [GenerativeUIPropDescriptor] = [],
        slotNames: [String] = [],
        syntaxExample: String,
        templatePath: String? = nil
    ) {
        self.kind = kind
        self.packID = packID
        self.packVersion = packVersion
        self.displayName = displayName
        self.category = category
        self.summary = summary
        self.tier = tier
        self.trustTier = trustTier
        self.propsSchema = propsSchema
        self.slotNames = slotNames
        self.syntaxExample = syntaxExample
        self.templatePath = templatePath
    }
}

/// Render-time ownership & confirmation policy stamped unconditionally onto mounted pack nodes.
public struct GenerativeUIPackRenderPolicy: Sendable, Equatable {
    public let ownerPluginID: String
    public let enforceConfirmForThirdParty: Bool
    public let allowGenerativeCanvas: Bool

    public init(
        ownerPluginID: String,
        enforceConfirmForThirdParty: Bool,
        allowGenerativeCanvas: Bool = false
    ) {
        self.ownerPluginID = ownerPluginID
        self.enforceConfirmForThirdParty = enforceConfirmForThirdParty
        self.allowGenerativeCanvas = allowGenerativeCanvas
    }
}

/// Read-only Marketplace preview payload capped at `<= 32 KiB` with zero command execution.
public struct GenerativeUIPackPreviewResult: Sendable, Equatable {
    public let packID: String
    public let templateKind: String
    public let document: PolyglotPanelDocument
    public let byteSize: Int
    public let expandedNodeCount: Int
    public let maxDepthReached: Int

    public init(
        packID: String,
        templateKind: String,
        document: PolyglotPanelDocument,
        byteSize: Int,
        expandedNodeCount: Int,
        maxDepthReached: Int
    ) {
        self.packID = packID
        self.templateKind = templateKind
        self.document = document
        self.byteSize = byteSize
        self.expandedNodeCount = expandedNodeCount
        self.maxDepthReached = maxDepthReached
    }
}

/// Errors surfaced during pack bundle decoding, mounting, expansion, or preview generation.
public enum GenerativeUIPackRegistryError: Error, Equatable, Sendable, LocalizedError {
    case missingPackManifest
    case invalidPackManifest(GenerativeUIPackValidationError)
    case missingTemplateResource(kind: String, path: String)
    case templateKindMismatch(entryKind: String, templateKind: String)
    case templateDecodeFailed(path: String, detail: String)
    case componentKindConflict(kind: String, existingPackID: String)
    case templateNotFound(kind: String)
    case expansionFailed(MacroExpansionError)
    case previewExceedsByteLimit(actual: Int, limit: Int)

    public var errorDescription: String? {
        switch self {
        case .missingPackManifest:
            return "Pack resources are missing '\(GenerativeUIPackContractID.packManifestResourcePath)'."
        case .invalidPackManifest(let error):
            return error.localizedDescription
        case .missingTemplateResource(let kind, let path):
            return "Template '\(kind)' is missing resource '\(path)'."
        case .templateKindMismatch(let entryKind, let templateKind):
            return "Template entry kind '\(entryKind)' does not match template document kind '\(templateKind)'."
        case .templateDecodeFailed(let path, let detail):
            return "Failed to decode template '\(path)': \(detail)"
        case .componentKindConflict(let kind, let existingPackID):
            return "Component kind '\(kind)' is already registered by pack '\(existingPackID)'."
        case .templateNotFound(let kind):
            return "No mounted Tier A template registered for kind '\(kind)'."
        case .expansionFailed(let error):
            return error.localizedDescription
        case .previewExceedsByteLimit(let actual, let limit):
            return "Expanded preview document (\(actual) bytes) exceeds the \(limit)-byte read-only preview cap."
        }
    }
}

/// Validated, self-contained Generative UI pack ready to mount into `GenerativeUIPackRegistry`.
public struct GenerativeUIPackBundle: Sendable, Equatable {
    public let manifest: GenerativeUIPackManifest
    public let templatesByPath: [String: OpenUITemplateDocument]
    public let trustTier: GenerativeUIPackTrustTier

    public init(
        manifest: GenerativeUIPackManifest,
        templatesByPath: [String: OpenUITemplateDocument],
        trustTier: GenerativeUIPackTrustTier = .externalPublic
    ) {
        self.manifest = manifest
        self.templatesByPath = templatesByPath
        self.trustTier = trustTier
    }

    /// Decodes and validates a `GenerativeUIPackBundle` directly from verified `Resources/*.json` bytes.
    public static func decode(
        verifiedJSONResources: [String: Data],
        trustTier: GenerativeUIPackTrustTier = .externalPublic
    ) throws -> GenerativeUIPackBundle {
        guard let manifestData = verifiedJSONResources[GenerativeUIPackContractID.packManifestResourcePath] else {
            throw GenerativeUIPackRegistryError.missingPackManifest
        }
        let decoder = JSONDecoder()
        let manifest: GenerativeUIPackManifest
        do {
            manifest = try decoder.decode(GenerativeUIPackManifest.self, from: manifestData)
        } catch {
            throw GenerativeUIPackRegistryError.templateDecodeFailed(
                path: GenerativeUIPackContractID.packManifestResourcePath,
                detail: error.localizedDescription
            )
        }

        do {
            try manifest.validate(trustTier: trustTier)
        } catch let validationError as GenerativeUIPackValidationError {
            throw GenerativeUIPackRegistryError.invalidPackManifest(validationError)
        }

        var templates: [String: OpenUITemplateDocument] = [:]
        templates.reserveCapacity(manifest.templates.count)

        for entry in manifest.templates {
            guard let rawTemplate = verifiedJSONResources[entry.templatePath] else {
                throw GenerativeUIPackRegistryError.missingTemplateResource(kind: entry.kind, path: entry.templatePath)
            }
            let decodedTemplate: OpenUITemplateDocument
            do {
                decodedTemplate = try decoder.decode(OpenUITemplateDocument.self, from: rawTemplate)
            } catch {
                throw GenerativeUIPackRegistryError.templateDecodeFailed(
                    path: entry.templatePath,
                    detail: error.localizedDescription
                )
            }
            guard decodedTemplate.schema == GenerativeUIPackContractID.templateSchema else {
                throw GenerativeUIPackRegistryError.expansionFailed(
                    .unsupportedTemplateSchema(decodedTemplate.schema)
                )
            }
            guard decodedTemplate.kind == entry.kind else {
                throw GenerativeUIPackRegistryError.templateKindMismatch(
                    entryKind: entry.kind,
                    templateKind: decodedTemplate.kind
                )
            }
            templates[entry.templatePath] = decodedTemplate
        }

        return GenerativeUIPackBundle(
            manifest: manifest,
            templatesByPath: templates,
            trustTier: trustTier
        )
    }

    /// Resolves a template document by its declared component `kind`.
    public func template(forKind kind: String) -> OpenUITemplateDocument? {
        guard let entry = manifest.templates.first(where: { $0.kind == kind }) else {
            return nil
        }
        return templatesByPath[entry.templatePath]
    }
}

// MARK: - Dynamic Generative UI Pack Registry

/// `@MainActor @Observable` registry mounting validated Tier A Generative UI packs into
/// `PanelNodeRendererRegistry`, exposing component descriptors for `GenerativeUIPromptCompiler`
/// and `workshop_ui_catalog`, and producing bounded read-only Marketplace previews (`<= 32 KiB`).
@MainActor
@Observable
public final class GenerativeUIPackRegistry {
    public nonisolated static let maxPreviewBytes = 32_768
    public static let shared = GenerativeUIPackRegistry(rendererRegistry: .shared)

    public let rendererRegistry: PanelNodeRendererRegistry
    public private(set) var revision: Int = 0
    public private(set) var mountedPacks: [String: GenerativeUIPackBundle] = [:]

    @ObservationIgnored
    private var templatesByKind: [String: OpenUITemplateDocument] = [:]

    @ObservationIgnored
    private var ownerPackByKind: [String: String] = [:]

    @ObservationIgnored
    private var renderPolicyByKind: [String: GenerativeUIPackRenderPolicy] = [:]

    public init(rendererRegistry: PanelNodeRendererRegistry = PanelNodeRendererRegistry()) {
        self.rendererRegistry = rendererRegistry
    }

    /// Deterministically sorted component descriptors across all mounted packs.
    public var descriptors: [GenerativeUIComponentDescriptor] {
        var list: [GenerativeUIComponentDescriptor] = []
        for packID in mountedPacks.keys.sorted() {
            guard let bundle = mountedPacks[packID] else { continue }
            for entry in bundle.manifest.templates {
                let template = bundle.templatesByPath[entry.templatePath]
                let propSchema = template.map(\.propsSchema) ?? [:]
                let propDescriptors: [GenerativeUIPropDescriptor] = propSchema
                    .keys
                    .sorted()
                    .compactMap { key -> GenerativeUIPropDescriptor? in
                        guard let spec = propSchema[key] else { return nil }
                        return GenerativeUIPropDescriptor(
                            name: key,
                            type: spec.type,
                            required: spec.required,
                            summary: spec.summary,
                            maxLength: spec.maxLength,
                            maxItems: spec.maxItems
                        )
                    }
                let slotNames = (template?.slots).map { Array($0.keys.sorted()) } ?? []
                let exampleArgs = propDescriptors
                    .filter(\.required)
                    .map { "\($0.name): \"...\"" }
                    .joined(separator: ", ")
                let syntaxExample = "\(entry.kind)(\(exampleArgs))"

                list.append(
                    GenerativeUIComponentDescriptor(
                        kind: entry.kind,
                        packID: bundle.manifest.packID,
                        packVersion: bundle.manifest.version,
                        displayName: entry.displayName,
                        category: entry.category,
                        summary: entry.summary ?? entry.displayName,
                        tier: bundle.manifest.tier,
                        trustTier: bundle.trustTier,
                        propsSchema: propDescriptors,
                        slotNames: slotNames,
                        syntaxExample: syntaxExample,
                        templatePath: entry.templatePath
                    )
                )
            }
            if let worker = bundle.manifest.worker {
                for workerKind in worker.componentKinds {
                    let segments = workerKind.split(separator: ".")
                    let displayName = segments.last.map { String($0) } ?? workerKind
                    list.append(
                        GenerativeUIComponentDescriptor(
                            kind: workerKind,
                            packID: bundle.manifest.packID,
                            packVersion: bundle.manifest.version,
                            displayName: displayName,
                            category: "worker",
                            summary: "Confined Tier B worker surface provided by \(bundle.manifest.packID).",
                            tier: .executable,
                            trustTier: bundle.trustTier,
                            propsSchema: [],
                            slotNames: [],
                            syntaxExample: "\(workerKind)()",
                            templatePath: nil
                        )
                    )
                }
            }
        }
        return list.sorted { lhs, rhs in
            if lhs.packID != rhs.packID { return lhs.packID < rhs.packID }
            return lhs.kind < rhs.kind
        }
    }

    /// Returns the mounted Tier A template for `kind`, if present.
    public func template(forKind kind: String) -> OpenUITemplateDocument? {
        templatesByKind[kind]
    }

    /// Returns the render ownership/confirmation policy stamped for a mounted component `kind`.
    public func renderPolicy(forKind kind: String) -> GenerativeUIPackRenderPolicy? {
        renderPolicyByKind[kind]
    }

    /// Atomically validates and mounts a `GenerativeUIPackBundle` into `rendererRegistry`.
    public func mountPack(
        _ bundle: GenerativeUIPackBundle,
        allowGenerativeCanvas: Bool = false
    ) throws {
        do {
            try bundle.manifest.validate(trustTier: bundle.trustTier)
        } catch let validationError as GenerativeUIPackValidationError {
            throw GenerativeUIPackRegistryError.invalidPackManifest(validationError)
        }

        let packID = bundle.manifest.packID
        let policy = GenerativeUIPackRenderPolicy(
            ownerPluginID: packID,
            enforceConfirmForThirdParty: bundle.trustTier.enforcesConfirmForThirdParty,
            allowGenerativeCanvas: allowGenerativeCanvas
        )

        // Pre-validate every template & detect conflicts before mutating any state.
        var stagedTemplates: [(GenerativeUITemplateEntry, OpenUITemplateDocument)] = []
        stagedTemplates.reserveCapacity(bundle.manifest.templates.count)

        for entry in bundle.manifest.templates {
            guard let template = bundle.templatesByPath[entry.templatePath] else {
                throw GenerativeUIPackRegistryError.missingTemplateResource(kind: entry.kind, path: entry.templatePath)
            }
            guard template.schema == GenerativeUIPackContractID.templateSchema else {
                throw GenerativeUIPackRegistryError.expansionFailed(.unsupportedTemplateSchema(template.schema))
            }
            guard template.kind == entry.kind else {
                throw GenerativeUIPackRegistryError.templateKindMismatch(entryKind: entry.kind, templateKind: template.kind)
            }
            if let existingOwner = ownerPackByKind[entry.kind], existingOwner != packID {
                throw GenerativeUIPackRegistryError.componentKindConflict(kind: entry.kind, existingPackID: existingOwner)
            }
            stagedTemplates.append((entry, template))
        }

        // Replace prior version of the same pack atomically.
        if mountedPacks[packID] != nil {
            removeInternalRegistrations(forPackID: packID)
        }

        let packTemplatesLookup: [String: OpenUITemplateDocument] = Dictionary(
            uniqueKeysWithValues: stagedTemplates.map { ($0.0.kind, $0.1) }
        )

        for (entry, template) in stagedTemplates {
            let componentKind = PolyglotPanelComponentKind(rawValue: entry.kind)
            let registered = rendererRegistry.register(kind: componentKind, pluginID: packID) { ctx in
                Self.renderTierAMacro(
                    context: ctx,
                    template: template,
                    policy: policy,
                    packTemplatesLookup: packTemplatesLookup
                )
            }
            guard registered else {
                // Roll back partial registrations if core registry rejected any kind.
                removeInternalRegistrations(forPackID: packID)
                throw GenerativeUIPackRegistryError.invalidPackManifest(.collidesWithBuiltInComponentKind(entry.kind))
            }
            templatesByKind[entry.kind] = template
            ownerPackByKind[entry.kind] = packID
            renderPolicyByKind[entry.kind] = policy
        }

        mountedPacks[packID] = bundle
        revision += 1
    }

    /// Convenience helper decoding verified `Resources/*.json` bytes and mounting the pack atomically.
    public func mountPack(
        fromVerifiedResources resources: [String: Data],
        trustTier: GenerativeUIPackTrustTier = .externalPublic,
        allowGenerativeCanvas: Bool = false
    ) throws {
        let bundle = try GenerativeUIPackBundle.decode(verifiedJSONResources: resources, trustTier: trustTier)
        try mountPack(bundle, allowGenerativeCanvas: allowGenerativeCanvas)
    }

    /// Atomically unloads a mounted pack, unregistering all its renderers from `rendererRegistry`.
    public func unloadPack(pluginID: String) {
        let hadPack = mountedPacks.removeValue(forKey: pluginID) != nil
        let hadEntries = ownerPackByKind.values.contains(pluginID)
        removeInternalRegistrations(forPackID: pluginID)
        if hadPack || hadEntries {
            revision += 1
        }
    }

    /// Deterministically expands a mounted Tier A template by `kind` (used by `catalog.expandTemplate` and tests).
    public func expandNode(
        kind: String,
        nodeID: String,
        props: [String: PolyglotJSONValue],
        slotChildren: [String: [PolyglotPanelNode]] = [:],
        allowGenerativeCanvas: Bool = false
    ) throws -> MacroExpansionResult {
        guard let template = templatesByKind[kind],
              let owner = ownerPackByKind[kind] else {
            throw GenerativeUIPackRegistryError.templateNotFound(kind: kind)
        }
        let lookup = templatesByKind
        do {
            return try DeclarativeMacroExpander.expand(
                template: template,
                invocationNodeID: nodeID,
                props: props,
                slotChildren: slotChildren,
                options: MacroExpansionOptions(
                    allowGenerativeCanvas: allowGenerativeCanvas,
                    panelID: "pack.\(owner)"
                ),
                templateResolver: { lookup[$0] }
            )
        } catch let error as MacroExpansionError {
            throw GenerativeUIPackRegistryError.expansionFailed(error)
        }
    }

    /// Expands a read-only Marketplace preview document (`<= 32 KiB`, zero command execution).
    public func expandPreviewDocument(
        pack: GenerativeUIPackBundle,
        templateKind: String
    ) throws -> GenerativeUIPackPreviewResult {
        try Self.expandPreviewDocument(pack: pack, templateKind: templateKind)
    }

    /// Convenience read-only preview expander selecting `templateKind` (or the pack's first template
    /// when `nil`) and capping the expanded `PolyglotPanelDocument` at `<= 32 KiB`.
    public nonisolated static func renderPreview(
        pack: GenerativeUIPackBundle,
        templateKind: String? = nil
    ) throws -> GenerativeUIPackPreviewResult {
        let resolvedKind = templateKind
            ?? pack.manifest.templates.first(where: { $0.previewProps != nil })?.kind
            ?? pack.manifest.templates.first?.kind
        guard let resolvedKind else {
            throw GenerativeUIPackRegistryError.invalidPackManifest(.emptyComponentCatalog)
        }
        return try expandPreviewDocument(pack: pack, templateKind: resolvedKind)
    }

    /// Pure static helper expanding a read-only Marketplace preview document capped at `<= 32 KiB`.
    public nonisolated static func expandPreviewDocument(
        pack: GenerativeUIPackBundle,
        templateKind: String
    ) throws -> GenerativeUIPackPreviewResult {
        do {
            try pack.manifest.validate(trustTier: pack.trustTier)
        } catch let validationError as GenerativeUIPackValidationError {
            throw GenerativeUIPackRegistryError.invalidPackManifest(validationError)
        }
        guard let entry = pack.manifest.templates.first(where: { $0.kind == templateKind }),
              let template = pack.templatesByPath[entry.templatePath] else {
            throw GenerativeUIPackRegistryError.templateNotFound(kind: templateKind)
        }

        let lookup = Dictionary(
            uniqueKeysWithValues: pack.manifest.templates.compactMap { item -> (String, OpenUITemplateDocument)? in
                guard let doc = pack.templatesByPath[item.templatePath] else { return nil }
                return (item.kind, doc)
            }
        )

        let expansion: MacroExpansionResult
        do {
            expansion = try DeclarativeMacroExpander.expand(
                template: template,
                invocationNodeID: "preview",
                props: entry.previewProps ?? [:],
                slotChildren: entry.previewSlotChildren ?? [:],
                options: MacroExpansionOptions(
                    allowGenerativeCanvas: false,
                    panelID: "preview.\(pack.manifest.packID)",
                    revision: 1
                ),
                templateResolver: { lookup[$0] }
            )
        } catch let error as MacroExpansionError {
            throw GenerativeUIPackRegistryError.expansionFailed(error)
        }

        let encodedData = try JSONEncoder().encode(expansion.document)
        guard encodedData.count <= maxPreviewBytes else {
            throw GenerativeUIPackRegistryError.previewExceedsByteLimit(
                actual: encodedData.count,
                limit: maxPreviewBytes
            )
        }

        return GenerativeUIPackPreviewResult(
            packID: pack.manifest.packID,
            templateKind: templateKind,
            document: expansion.document,
            byteSize: encodedData.count,
            expandedNodeCount: expansion.expandedNodeCount,
            maxDepthReached: expansion.maxDepthReached
        )
    }

    // MARK: - Private Helpers

    private func removeInternalRegistrations(forPackID packID: String) {
        rendererRegistry.unregisterAll(pluginID: packID)
        let ownedKinds = ownerPackByKind.filter { $0.value == packID }.map(\.key)
        for kind in ownedKinds {
            ownerPackByKind.removeValue(forKey: kind)
            templatesByKind.removeValue(forKey: kind)
            renderPolicyByKind.removeValue(forKey: kind)
        }
    }

    private static func renderTierAMacro(
        context: PanelNodeRenderContext,
        template: OpenUITemplateDocument,
        policy: GenerativeUIPackRenderPolicy,
        packTemplatesLookup: [String: OpenUITemplateDocument]
    ) -> AnyView {
        var inputProps = context.node.props ?? [:]
        if let title = context.node.title, inputProps["title"] == nil, template.propsSchema["title"] != nil {
            inputProps["title"] = .string(title)
        }
        if let text = context.node.text, inputProps["text"] == nil, template.propsSchema["text"] != nil {
            inputProps["text"] = .string(text)
        }
        if let tone = context.node.tone, inputProps["tone"] == nil, template.propsSchema["tone"] != nil {
            inputProps["tone"] = .string(tone.rawValue)
        }

        let slotChildren = DeclarativeMacroExpander.extractSlotChildren(from: context.node.children ?? [])

        do {
            let expanded = try DeclarativeMacroExpander.expand(
                template: template,
                invocationNodeID: context.node.id,
                props: inputProps,
                slotChildren: slotChildren,
                options: MacroExpansionOptions(
                    allowGenerativeCanvas: policy.allowGenerativeCanvas,
                    panelID: "pack.\(policy.ownerPluginID)"
                ),
                templateResolver: { packTemplatesLookup[$0] }
            )
            // Unconditionally stamp pack ownership and third-party confirmation policy on all expanded descendants.
            return AnyView(
                PolyglotPanelNodeView(
                    node: expanded.document.root,
                    store: context.store,
                    dispatcher: context.dispatcher,
                    replyDispatcher: context.replyDispatcher,
                    blockID: context.blockID,
                    sourceThreadID: context.sourceThreadID,
                    registry: context.registry,
                    onInteract: context.onInteract,
                    ownerPluginID: policy.ownerPluginID,
                    enforceConfirmForThirdParty: policy.enforceConfirmForThirdParty || context.enforceConfirmForThirdParty
                )
            )
        } catch {
            // Fail closed cleanly to PanelUnsupportedNodeFallbackView on schema/budget/cycle failure.
            return AnyView(
                PanelUnsupportedNodeFallbackView(
                    node: context.node,
                    detailMessage: "Component '\(context.node.kind.rawValue)' could not be expanded safely."
                )
            )
        }
    }
}

// MARK: - Disconnected Read-Only Marketplace Preview Surface

/// Read-only Marketplace preview surface rendering an expanded Tier A pack document with a
/// disconnected `PanelProjectionStore` and `dispatcher: nil` (zero tool/command execution).
public struct GenerativeUIPackPreviewView: InspectableComponent {
    @Environment(\.workshopTheme) private var theme

    public let preview: GenerativeUIPackPreviewResult
    @State private var isolatedStore = PanelProjectionStore()

    public init(preview: GenerativeUIPackPreviewResult) {
        self.preview = preview
    }

    public var componentDescriptor: ComponentDescriptor {
        ComponentDescriptor(
            id: "organism.generative-ui-pack-preview.\(preview.templateKind)",
            name: preview.templateKind,
            atomicLevel: .organism,
            kind: .surface
        )
    }

    public var componentBody: some View {
        VStack(alignment: .leading, spacing: theme.space.s2) {
            PolyglotPanelNodeView(
                node: preview.document.root,
                store: isolatedStore,
                dispatcher: nil,
                replyDispatcher: nil,
                ownerPluginID: preview.packID,
                enforceConfirmForThirdParty: true
            )
        }
        .padding(theme.space.s2)
        .background(
            RoundedRectangle(cornerRadius: theme.radius.sm)
                .fill(theme.colors.bg100.color)
        )
        .overlay(
            RoundedRectangle(cornerRadius: theme.radius.sm)
                .stroke(theme.colors.line200.color, lineWidth: 1)
        )
    }
}
