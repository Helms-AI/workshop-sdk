import Foundation

/// Output channel for `voice-profile@0.1::render-directives`.
public enum VoiceChannel: String, Codable, Equatable, Sendable, CaseIterable {
    case chat
    case cli
    case docs
    case speech
    case email
}

/// Content classification for `voice-profile@0.1::transform-text` and `audit-text`.
public enum VoiceContentType: String, Codable, Equatable, Sendable, CaseIterable {
    case procedural
    case descriptive
    case summary
    case general
}

/// Severity level for `voice-profile@0.1::audit-text` violations.
public enum VoiceAuditSeverity: String, Codable, Equatable, Sendable {
    case info
    case warn
    case error
}

/// Structured specification returned by `voice-profile@0.1::get-profile`.
public struct VoiceProfileSpec: Codable, Equatable, Sendable, Identifiable {
    public var id: String { profileId }

    public let profileId: String
    public let name: String
    public let standard: String
    public let version: String?
    public let tone: String
    public let pace: String
    public let readingGradeTarget: Double
    public let maxSentenceWords: Int
    public let activeVoiceRequired: Bool
    public let jargonPolicy: String
    public let formattingRules: [String]
    public let principles: [String]

    public init(
        profileId: String,
        name: String,
        standard: String,
        version: String? = nil,
        tone: String,
        pace: String,
        readingGradeTarget: Double,
        maxSentenceWords: Int,
        activeVoiceRequired: Bool,
        jargonPolicy: String,
        formattingRules: [String],
        principles: [String]
    ) {
        self.profileId = profileId
        self.name = name
        self.standard = standard
        self.version = version
        self.tone = tone
        self.pace = pace
        self.readingGradeTarget = readingGradeTarget
        self.maxSentenceWords = maxSentenceWords
        self.activeVoiceRequired = activeVoiceRequired
        self.jargonPolicy = jargonPolicy
        self.formattingRules = formattingRules
        self.principles = principles
    }
}

/// Registered voice profile entry from the shared `voice-profile@0.1` catalog.
public struct VoiceProfileEntry: Codable, Equatable, Sendable, Identifiable {
    public var id: String { providerId }

    public let providerId: String
    public let name: String
    public let priority: Int
    public let features: [String]
    public let spec: VoiceProfileSpec
    public let isActive: Bool
    public let usedFallback: Bool

    public init(
        providerId: String,
        name: String,
        priority: Int,
        features: [String],
        spec: VoiceProfileSpec,
        isActive: Bool,
        usedFallback: Bool = false
    ) {
        self.providerId = providerId
        self.name = name
        self.priority = priority
        self.features = features
        self.spec = spec
        self.isActive = isActive
        self.usedFallback = usedFallback
    }
}

/// Ready-to-inject AI prompt directives returned by `voice-profile@0.1::render-directives`.
public struct VoiceDirectivesResult: Codable, Equatable, Sendable {
    public let profileId: String
    public let standard: String
    public let systemPrompt: String
    public let doRules: [String]
    public let dontRules: [String]
    public let checklist: [String]
    public let providerId: String?
    public let usedFallback: Bool

    public init(
        profileId: String,
        standard: String,
        systemPrompt: String,
        doRules: [String],
        dontRules: [String],
        checklist: [String],
        providerId: String? = nil,
        usedFallback: Bool = false
    ) {
        self.profileId = profileId
        self.standard = standard
        self.systemPrompt = systemPrompt
        self.doRules = doRules
        self.dontRules = dontRules
        self.checklist = checklist
        self.providerId = providerId
        self.usedFallback = usedFallback
    }
}

/// Readability metrics returned by `voice-profile@0.1::transform-text`.
public struct VoiceTextMetrics: Codable, Equatable, Sendable {
    public let wordCountBefore: Int
    public let wordCountAfter: Int
    public let sentenceCountBefore: Int
    public let sentenceCountAfter: Int
    public let avgSentenceWordsBefore: Double
    public let avgSentenceWordsAfter: Double
    public let estimatedGradeBefore: Double
    public let estimatedGradeAfter: Double
    public let readingTimeSecAfter: Double

    public init(
        wordCountBefore: Int,
        wordCountAfter: Int,
        sentenceCountBefore: Int,
        sentenceCountAfter: Int,
        avgSentenceWordsBefore: Double,
        avgSentenceWordsAfter: Double,
        estimatedGradeBefore: Double,
        estimatedGradeAfter: Double,
        readingTimeSecAfter: Double
    ) {
        self.wordCountBefore = wordCountBefore
        self.wordCountAfter = wordCountAfter
        self.sentenceCountBefore = sentenceCountBefore
        self.sentenceCountAfter = sentenceCountAfter
        self.avgSentenceWordsBefore = avgSentenceWordsBefore
        self.avgSentenceWordsAfter = avgSentenceWordsAfter
        self.estimatedGradeBefore = estimatedGradeBefore
        self.estimatedGradeAfter = estimatedGradeAfter
        self.readingTimeSecAfter = readingTimeSecAfter
    }
}

/// Deterministic rewrite result returned by `voice-profile@0.1::transform-text`.
public struct VoiceTransformResult: Codable, Equatable, Sendable {
    public let profileId: String
    public let standard: String
    public let originalText: String
    public let transformedText: String
    public let appliedRules: [String]
    public let metrics: VoiceTextMetrics
    public let providerId: String?
    public let usedFallback: Bool

    public init(
        profileId: String,
        standard: String,
        originalText: String,
        transformedText: String,
        appliedRules: [String],
        metrics: VoiceTextMetrics,
        providerId: String? = nil,
        usedFallback: Bool = false
    ) {
        self.profileId = profileId
        self.standard = standard
        self.originalText = originalText
        self.transformedText = transformedText
        self.appliedRules = appliedRules
        self.metrics = metrics
        self.providerId = providerId
        self.usedFallback = usedFallback
    }
}

/// Single rule violation returned by `voice-profile@0.1::audit-text`.
public struct VoiceAuditViolation: Codable, Equatable, Sendable {
    public let ruleId: String
    public let severity: VoiceAuditSeverity
    public let message: String
    public let excerpt: String?
    public let suggestion: String?

    public init(
        ruleId: String,
        severity: VoiceAuditSeverity,
        message: String,
        excerpt: String? = nil,
        suggestion: String? = nil
    ) {
        self.ruleId = ruleId
        self.severity = severity
        self.message = message
        self.excerpt = excerpt
        self.suggestion = suggestion
    }
}

/// Summary metrics returned by `voice-profile@0.1::audit-text`.
public struct VoiceAuditMetrics: Codable, Equatable, Sendable {
    public let wordCount: Int
    public let sentenceCount: Int
    public let avgSentenceWords: Double
    public let maxSentenceWordsFound: Int
    public let estimatedGrade: Double

    public init(
        wordCount: Int,
        sentenceCount: Int,
        avgSentenceWords: Double,
        maxSentenceWordsFound: Int,
        estimatedGrade: Double
    ) {
        self.wordCount = wordCount
        self.sentenceCount = sentenceCount
        self.avgSentenceWords = avgSentenceWords
        self.maxSentenceWordsFound = maxSentenceWordsFound
        self.estimatedGrade = estimatedGrade
    }
}

/// Conformance audit result returned by `voice-profile@0.1::audit-text`.
public struct VoiceAuditResult: Codable, Equatable, Sendable {
    public let profileId: String
    public let standard: String
    public let score: Double
    public let passed: Bool
    public let violations: [VoiceAuditViolation]
    public let metrics: VoiceAuditMetrics
    public let providerId: String?
    public let usedFallback: Bool

    public init(
        profileId: String,
        standard: String,
        score: Double,
        passed: Bool,
        violations: [VoiceAuditViolation],
        metrics: VoiceAuditMetrics,
        providerId: String? = nil,
        usedFallback: Bool = false
    ) {
        self.profileId = profileId
        self.standard = standard
        self.score = score
        self.passed = passed
        self.violations = violations
        self.metrics = metrics
        self.providerId = providerId
        self.usedFallback = usedFallback
    }
}

/// Built-in fail-open fallback for `voice-profile@0.1` when zero providers are bound or in static demo mode.
public protocol VoiceProfileFallback: Sendable {
    func listProfiles() -> [VoiceProfileEntry]
    func getProfile(providerID: String?) -> VoiceProfileSpec
    func renderDirectives(
        audience: String,
        channel: VoiceChannel,
        task: String?,
        intensity: Double,
        providerID: String?
    ) -> VoiceDirectivesResult
}

/// Deterministic disconnected fallback for static demo builds and zero-provider environments.
public struct StaticVoiceProfileFallback: VoiceProfileFallback {
    public init() {}

    private static let defaultSpec = VoiceProfileSpec(
        profileId: "unavailable", name: "No profile", standard: "", tone: "", pace: "",
        readingGradeTarget: 0, maxSentenceWords: 0, activeVoiceRequired: false,
        jargonPolicy: "", formattingRules: [], principles: []
    )

    public func listProfiles() -> [VoiceProfileEntry] { [] }

    public func getProfile(providerID: String?) -> VoiceProfileSpec {
        Self.defaultSpec
    }

    public func renderDirectives(
        audience: String,
        channel: VoiceChannel,
        task: String?,
        intensity: Double,
        providerID: String?
    ) -> VoiceDirectivesResult {
        VoiceDirectivesResult(
            profileId: Self.defaultSpec.profileId, standard: "", systemPrompt: "",
            doRules: [], dontRules: [], checklist: [], providerId: nil, usedFallback: true
        )
    }
}

/// Strictly typed fail-open port for `voice-profile@0.1`.
/// Resolves both the active singleton binding and the shared catalog of all installed voice profiles.
public struct VoiceProfilePort: Sendable {
    public static let contract = "voice-profile@0.1"
    public static let defaultRange = "^0.1.0"

    private struct DirectivesWirePayload: Decodable {
        let profileId: String
        let standard: String
        let systemPrompt: String
        let doRules: [String]
        let dontRules: [String]
        let checklist: [String]
    }

    private struct TransformWirePayload: Decodable {
        let profileId: String
        let standard: String
        let originalText: String
        let transformedText: String
        let appliedRules: [String]
        let metrics: VoiceTextMetrics
    }

    private struct AuditWirePayload: Decodable {
        let profileId: String
        let standard: String
        let score: Double
        let passed: Bool
        let violations: [VoiceAuditViolation]
        let metrics: VoiceAuditMetrics
    }

    private let container: SpiContainer
    private let injectedProviders: [SpiProviderDescriptor]?
    private let explicitProvider: String?
    private let range: String
    private let fallback: any VoiceProfileFallback

    public init(
        container: SpiContainer,
        injectedProviders: [SpiProviderDescriptor]? = nil,
        explicitProvider: String? = nil,
        range: String = VoiceProfilePort.defaultRange,
        fallback: any VoiceProfileFallback = StaticVoiceProfileFallback()
    ) {
        self.container = container
        self.injectedProviders = injectedProviders
        self.explicitProvider = explicitProvider
        self.range = range
        self.fallback = fallback
    }

    public func activePlan(
        explicitProvider overrideProvider: String? = nil,
        requiredFeatures: [String] = []
    ) -> SpiSelectionPlan {
        let targetProvider = overrideProvider ?? explicitProvider
        let plan = SpiContractPlanHelper.resolve(
            contract: Self.contract, cardinality: "singleton", range: range,
            requiredFeatures: requiredFeatures, container: container,
            injectedProviders: injectedProviders, explicitProvider: targetProvider
        )
        guard let targetProvider else { return plan }
        return SpiSelectionPlan(
            contract: Self.contract, cardinality: "singleton",
            tier: plan.selected.isEmpty ? "fallback" : "explicit-override",
            directive: plan.selected.isEmpty ? "builtin" : targetProvider, selected: plan.selected
        )
    }

    public func allProvidersPlan(requiredFeatures: [String] = []) -> SpiSelectionPlan {
        SpiContractPlanHelper.resolve(
            contract: Self.contract, cardinality: "all", range: range,
            requiredFeatures: requiredFeatures, container: container,
            injectedProviders: injectedProviders, explicitProvider: nil
        )
    }

    /// Returns every registered voice profile in priority order, marking the active singleton binding.
    public func listProfiles() -> [VoiceProfileEntry] {
        let allProviders = allProvidersPlan().selected
        guard !allProviders.isEmpty else {
            return fallback.listProfiles()
        }
        let activeId = activePlan().selected.first?.id
        var entries: [VoiceProfileEntry] = []
        for provider in allProviders {
            guard let response = try? container.transport.invoke(
                descriptor: provider,
                op: "get-profile",
                params: [:]
            ),
                  response.ok,
                  let result = response.result,
                  let spec = try? result.decode(VoiceProfileSpec.self) else {
                continue
            }
            entries.append(
                VoiceProfileEntry(
                    providerId: provider.id,
                    name: spec.name,
                    priority: provider.effectivePriority,
                    features: provider.features ?? [],
                    spec: spec,
                    isActive: provider.id == activeId,
                    usedFallback: false
                )
            )
        }
        if entries.isEmpty {
            return fallback.listProfiles()
        }
        return entries
    }

    /// Fetches the active (or explicitly overridden) `VoiceProfileSpec`.
    public func getProfile(providerID: String? = nil) -> VoiceProfileSpec {
        guard let provider = activePlan(explicitProvider: providerID).selected.first,
              let response = try? container.transport.invoke(
                descriptor: provider,
                op: "get-profile",
                params: [:]
              ),
              response.ok,
              let result = response.result,
              let spec = try? result.decode(VoiceProfileSpec.self) else {
            return fallback.getProfile(providerID: providerID)
        }
        return spec
    }

    /// Renders ready-to-inject AI prompt directives for a target audience and output channel.
    public func renderDirectives(
        audience: String = "general",
        channel: VoiceChannel = .chat,
        task: String? = nil,
        intensity: Double = 1.0,
        providerID: String? = nil
    ) -> VoiceDirectivesResult {
        var params: [String: SpiJsonValue] = [
            "audience": .string(audience),
            "channel": .string(channel.rawValue),
            "intensity": .double(intensity),
        ]
        if let task {
            params["task"] = .string(task)
        }
        guard let provider = activePlan(explicitProvider: providerID).selected.first,
              let response = try? container.transport.invoke(
                descriptor: provider,
                op: "render-directives",
                params: params
              ),
              response.ok,
              let result = response.result,
              let decoded = try? result.decode(DirectivesWirePayload.self) else {
            return fallback.renderDirectives(
                audience: audience,
                channel: channel,
                task: task,
                intensity: intensity,
                providerID: providerID
            )
        }
        return VoiceDirectivesResult(
            profileId: decoded.profileId,
            standard: decoded.standard,
            systemPrompt: decoded.systemPrompt,
            doRules: decoded.doRules,
            dontRules: decoded.dontRules,
            checklist: decoded.checklist,
            providerId: provider.id,
            usedFallback: false
        )
    }

    /// Optionally transforms prose using the bound (or overridden) voice profile if it advertises `transform-text`.
    public func transformText(
        _ text: String,
        audience: String = "general",
        contentType: VoiceContentType = .general,
        providerID: String? = nil
    ) -> VoiceTransformResult? {
        let params: [String: SpiJsonValue] = [
            "text": .string(text),
            "audience": .string(audience),
            "contentType": .string(contentType.rawValue),
        ]
        guard let provider = activePlan(
            explicitProvider: providerID,
            requiredFeatures: ["transform-text"]
        ).selected.first,
              let response = try? container.transport.invoke(
                descriptor: provider,
                op: "transform-text",
                params: params
              ),
              response.ok,
              let result = response.result,
              let decoded = try? result.decode(TransformWirePayload.self) else {
            return nil
        }
        return VoiceTransformResult(
            profileId: decoded.profileId,
            standard: decoded.standard,
            originalText: decoded.originalText,
            transformedText: decoded.transformedText,
            appliedRules: decoded.appliedRules,
            metrics: decoded.metrics,
            providerId: provider.id,
            usedFallback: false
        )
    }

    /// Optionally audits prose against the bound (or overridden) voice profile if it advertises `audit-text`.
    public func auditText(
        _ text: String,
        contentType: VoiceContentType = .general,
        providerID: String? = nil
    ) -> VoiceAuditResult? {
        let params: [String: SpiJsonValue] = [
            "text": .string(text),
            "contentType": .string(contentType.rawValue),
        ]
        guard let provider = activePlan(
            explicitProvider: providerID,
            requiredFeatures: ["audit-text"]
        ).selected.first,
              let response = try? container.transport.invoke(
                descriptor: provider,
                op: "audit-text",
                params: params
              ),
              response.ok,
              let result = response.result,
              let decoded = try? result.decode(AuditWirePayload.self) else {
            return nil
        }
        return VoiceAuditResult(
            profileId: decoded.profileId,
            standard: decoded.standard,
            score: decoded.score,
            passed: decoded.passed,
            violations: decoded.violations,
            metrics: decoded.metrics,
            providerId: provider.id,
            usedFallback: false
        )
    }
}
