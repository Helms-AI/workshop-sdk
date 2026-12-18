import Foundation
import SPIKernel
import Testing

/// Public initializers, wire spelling and decoding must agree across SDK upgrades.
@Suite("Wire compatibility")
struct WireTests {
    private func roundTrip<Value: Codable & Equatable>(_ value: Value, keys: Set<String>) throws {
        let wire = try SpiJsonValue.fromEncodable(value)
        let fields = try #require(wire.objectValue, "\(Value.self) must encode as a JSON object")
        #expect(Set(fields.keys) == keys, "Unexpected fields in \(Value.self)")
        let decoded = try wire.decode(Value.self)
        #expect(decoded == value, "\(Value.self) changed during encoding")
    }

    @Test func testAccountPool() throws {
        try roundTrip(
            Wire.accountPoolEntry,
            keys: [
                "accountID", "providerID", "displayName", "priority", "isDefaultForProvider", "origin", "matchedTagPath", "excluded",
                "remainingQuotaPercent",
            ])
        try roundTrip(
            Wire.accountContinuationPolicy,
            keys: [
                "preferSameProviderFirst", "primaryCriterion", "secondaryCriterion", "crossProviderMode", "keepLocalOnlyTurnsLocal",
            ])
        try roundTrip(Wire.projectAccountPool, keys: ["projectID", "target", "entries", "continuationPolicy"])
        try roundTrip(
            Wire.accountFailoverSimulationRequest,
            keys: ["projectID", "target", "exhaustedAccountIDs", "currentProviderID", "localOnlyTurn"])
        try roundTrip(
            Wire.accountFailoverSimulationResult,
            keys: ["selectedAccountID", "selectedProviderID", "switchedProvider", "pausedForReview", "exhausted", "reason"])
    }

    @Test func testAgentMessaging() throws {
        try roundTrip(Wire.agentMessagingStatus, keys: ["connected", "identity", "transport", "endpoint", "actorKind", "providerId"])
        try roundTrip(
            Wire.agentMessagingSendRequest,
            keys: ["to", "body", "room", "subject", "marker", "replyTo", "submissionId", "correlationId"])
        try roundTrip(Wire.agentMessagingSendReceipt, keys: ["delivered", "messageId", "providerId"])
        try roundTrip(Wire.agentMessagingRoom, keys: ["name", "state"])
    }

    @Test func testAssistantChat() throws {
        try roundTrip(
            Wire.assistantChatCapabilities,
            keys: ["streaming", "cancellation", "prewarming", "toolCalls", "effortSelection", "sessionResume"])
        try roundTrip(Wire.assistantChatRequest, keys: ["correlationID", "prompt", "modelID", "effort", "projectID", "sessionID"])
        try roundTrip(Wire.assistantChatToolEvent, keys: ["id", "name", "summary", "ok"])
        try roundTrip(
            Wire.assistantChatDisplaySnapshot, keys: ["runID", "textLength", "checksum", "deltaCount", "toolCount", "finished"])
    }

    @Test func testAssistantMemory() throws {
        try roundTrip(
            Wire.assistantMemoryItem,
            keys: ["id", "projectID", "sourceThreadID", "kind", "title", "content", "tags", "pinned", "createdAt", "updatedAt"])
        try roundTrip(Wire.assistantMemoryQuery, keys: ["projectID", "promptText", "excludeThreadID", "limit"])
    }

    @Test func testCollaborationPolicy() throws {
        try roundTrip(
            Wire.collaborationAllowlistEntry,
            keys: ["id", "principalID", "displayName", "kind", "allowed", "requireExplicitApproval", "allowedRooms"])
        try roundTrip(
            Wire.collaborationPolicy,
            keys: [
                "trustTier", "requireOperatorApprovalForInvites", "allowRemoteTerminalShare", "allowExternalAgents",
                "redactSecretsBeforePublish", "allowlist",
            ])
        try roundTrip(
            Wire.collaborationAccessRequest, keys: ["projectID", "room", "principalID", "principalKind", "requestsTerminalShare"])
        try roundTrip(
            Wire.collaborationAccessVerdict, keys: ["allowed", "requiresOperatorApproval", "matchedEntryID", "reason", "failClosed"])
    }

    @Test func testCompanionBrain() throws {
        try roundTrip(Wire.companionAvailableModel, keys: ["id", "providerID", "providerName", "displayName", "isLocal", "costTier"])
        try roundTrip(
            Wire.companionBrainModelPreference,
            keys: [
                "enabled", "autoPickLowCost", "selectedModelID", "selectedProviderID", "cooldownSeconds", "maxResponseTokens",
                "allowAutonomousDecisions", "allowProactiveReminders",
            ])
        try roundTrip(
            Wire.companionNotificationContext, keys: ["id", "title", "body", "category", "sourcePluginID", "severity", "actionHint"])
        try roundTrip(Wire.companionProposedAction, keys: ["id", "actionID", "label", "rationale", "scope", "parameters"])
        try roundTrip(
            Wire.companionDecisionInput,
            keys: [
                "petName", "characterTagline", "trigger", "notification", "userPrompt", "ambientSignals", "recalledMemories",
                "availableActions", "preference", "resolvedModel",
            ])
        try roundTrip(
            Wire.companionDecisionOutput,
            keys: ["shouldSpeak", "speechText", "moodHint", "proposedActions", "newMemories", "usedModelID", "usedFallback"])
        try roundTrip(
            Wire.companionMemoryEntry,
            keys: [
                "id", "kind", "content", "tags", "importance", "createdAt", "lastAccessedAt", "accessCount", "dueAt", "triggerEvent",
                "completedAt",
            ])
        try roundTrip(Wire.companionMemoryDraft, keys: ["kind", "content", "tags", "importance", "dueAt", "triggerEvent"])
        try roundTrip(
            Wire.companionMemoryQuery, keys: ["queryText", "kinds", "limit", "includeCompletedReminders", "triggerEvent", "now"])
        try roundTrip(Wire.companionActionDescriptor, keys: ["id", "title", "summary", "scope", "providerID", "symbolName"])
        try roundTrip(Wire.companionActionInvocation, keys: ["actionID", "parameters", "userConfirmed"])
        try roundTrip(Wire.companionActionResult, keys: ["succeeded", "message", "followUpSpeech"])
        try roundTrip(Wire.companionAmbientSignal, keys: ["id", "source", "topic", "summary", "severity", "observedAt", "metadata"])
    }

    @Test func testCompanionCharacter() throws {
        try roundTrip(
            Wire.companionCharacterDescriptor,
            keys: [
                "id", "displayName", "author", "version", "tagline", "defaultGreeting", "rendererKind", "capabilities", "assetURI",
                "accentHex", "symbolName", "matchHarnessKeywords", "isBuiltIn",
            ])
    }

    @Test func testContextProvider() throws {
        try roundTrip(Wire.contextSnippet, keys: ["title", "content", "priority", "sourceProvider"])
        try roundTrip(Wire.contextCollectionResult, keys: ["items", "succeededProviders", "failedProviders"])
    }

    @Test func testDLPSanitizer() throws {
        try roundTrip(Wire.dlpScanVerdict, keys: ["decision", "findingsCount", "failClosed", "executedStages", "reason"])
        try roundTrip(Wire.dlpRedactionResult, keys: ["text", "redactedCount", "executedStages"])
    }

    @Test func testDetachedTurnRunner() throws {
        try roundTrip(Wire.detachedTurnDescriptor, keys: ["turnID", "projectID", "workerPID", "journalPath", "startedAt", "status"])
        try roundTrip(Wire.detachedTurnEvent, keys: ["turnID", "seq", "kind", "payload", "timestamp"])
    }

    @Test func testGitHubSettingsSync() throws {
        try roundTrip(Wire.gitHubSyncTarget, keys: ["repository", "branch", "documentPath", "saveMode"])
        try roundTrip(
            Wire.gitHubBranchProtectionStatus,
            keys: ["repository", "branch", "isProtected", "requiresPullRequest", "allowsDirectCommit", "reason"])
        try roundTrip(
            Wire.gitHubSyncStatus, keys: ["repository", "branch", "connected", "lastSyncedRevision", "pendingLocalChanges", "summary"])
        try roundTrip(
            Wire.gitHubSyncPlan,
            keys: ["target", "effectiveSaveMode", "settingKeys", "proposedCLIPlan", "proposedMCPTool", "requiresReview", "warnings"])
        try roundTrip(
            Wire.gitHubSyncApplyRequest,
            keys: ["requestID", "idempotencyID", "target", "settingKeys", "expectedRevision", "commitMessage"])
        try roundTrip(Wire.gitHubSyncApplyResult, keys: ["ok", "saveMode", "revision", "pullRequestURL", "message"])
    }

    @Test func testHarnessAuth() throws {
        try roundTrip(Wire.harnessTokenLifecycle, keys: ["expiresAt", "refreshable", "lastRefreshedAt", "expirySource"])
        try roundTrip(
            Wire.harnessAuthCapabilities,
            keys: [
                "supportedMethods", "allowsSimultaneousAuthMethods", "supportsRefreshToken", "supportsAutoRefresh",
                "supportsMultiProfile", "supportsLogout", "supportsExpiryInspection",
            ])
        try roundTrip(
            Wire.harnessAuthSubAccount,
            keys: ["id", "provider", "label", "method", "state", "email", "plan", "workspace", "tokenLifecycle"])
        try roundTrip(
            Wire.harnessAuthSnapshot,
            keys: [
                "harnessId", "activeMethod", "state", "email", "displayName", "workspace", "plan", "profileId", "tokenLifecycle",
                "capabilities", "subAccounts", "detailMessage", "checkedAt",
            ])
        try roundTrip(Wire.harnessAuthOperationResult, keys: ["ok", "snapshot", "outputLog", "failureReason", "verified"])
    }

    @Test func testHarnessDiscovery() throws {
        try roundTrip(Wire.discoveredHarnessInfo, keys: ["id", "configDir", "adapter", "binaryVersion", "version", "detected"])
        try roundTrip(Wire.harnessDiscoveryResult, keys: ["detectedIds", "harnesses", "updatedAt", "providerId", "usedFallback"])
        try roundTrip(Wire.harnessHomesResult, keys: ["homes", "updatedAt", "providerId", "usedFallback"])
    }

    @Test func testHarnessInstallerPolicy() throws {
        try roundTrip(
            Wire.harnessAllowedPackageRule,
            keys: [
                "id", "harnessID", "method", "packageIdentifier", "allowedScope", "allowQuietInstall", "requireChecksumVerification",
            ])
        try roundTrip(
            Wire.harnessInstallerPolicy,
            keys: ["approvalMode", "defaultScope", "recheckDiscoveryAfterInstall", "retainProcessLogs", "allowedRules"])
        try roundTrip(
            Wire.harnessInstallPlanRequest, keys: ["harnessID", "method", "packageIdentifier", "target", "scope", "checksumVerified"])
        try roundTrip(
            Wire.harnessInstallPlanEvaluation, keys: ["decision", "requiresTerminalPreview", "matchedRuleID", "reason", "failClosed"])
    }

    @Test func testHarnessLifecycle() throws {
        try roundTrip(
            Wire.harnessLifecycleCapabilities,
            keys: ["canInstall", "canUpdate", "canRemove", "installSummary", "updateSummary", "removeSummary"])
        try roundTrip(
            Wire.harnessLifecycleSnapshot,
            keys: [
                "harnessId", "displayName", "mark", "installed", "origin", "installedVersion", "latestVersion", "updateAvailable",
                "capabilities", "checkedAt",
            ])
        try roundTrip(Wire.harnessLifecycleOperationResult, keys: ["ok", "verified", "snapshot", "outputLog", "failureReason"])
    }

    @Test func testHotReload() throws {
        try roundTrip(
            Wire.hotReloadUpdateSignal,
            keys: ["buildID", "kind", "artifactPath", "changedModules", "builtAt", "requiresProcessRestart"])
    }

    @Test func testInvitationContracts() throws {
        try roundTrip(Wire.invitationPrincipalRef, keys: ["issuer", "subject", "displayHandle"])
        try roundTrip(Wire.invitationActor, keys: ["principal", "displayName", "organization"])
        try roundTrip(
            Wire.identityAttestation,
            keys: ["token", "principal", "audience", "devicePublicKey", "nonce", "issuedAt", "expiresAt", "providerId"])
        try roundTrip(
            Wire.targetClaimDescriptor,
            keys: [
                "targetContract", "endpoint", "tlsFingerprint", "namespace", "room", "claimId", "scopeMetadata", "expiresAt",
                "providerId",
            ])
        try roundTrip(
            Wire.signedInviteEnvelope,
            keys: [
                "version", "inviteId", "correlationId", "createdAt", "expiresAt", "inviter", "recipient", "target", "signature",
                "signerKeyId",
            ])
        try roundTrip(Wire.inviteDeliveryReceipt, keys: ["inviteId", "delivered", "channel", "hookProviderId", "queuedOffline"])
        try roundTrip(Wire.inviteHookFailure, keys: ["providerId", "code", "message"])
        try roundTrip(Wire.invitePublishSummary, keys: ["receipts", "failures"])
        try roundTrip(Wire.invitePollResult, keys: ["envelopes", "failures"])
        try roundTrip(
            Wire.boundInvitationConnection,
            keys: [
                "connectionId", "targetContract", "endpoint", "namespace", "room", "operatorAddress", "credentialRef", "projectScope",
                "providerId",
            ])
    }

    @Test func testNorthstarRoadmap() throws {
        try roundTrip(
            Wire.northstarObjectiveScore,
            keys: ["id", "title", "total", "shipped", "inProgress", "ready", "blocked", "percent", "health"])
        try roundTrip(
            Wire.trajectorySummary,
            keys: ["vision", "nonGoals", "decisionTriggers", "canonicalBranch", "canonicalSha", "wikiProjectionState"])
        try roundTrip(
            Wire.roadmapStepRecord,
            keys: [
                "id", "title", "summary", "tier", "horizon", "status", "objectiveIDs", "dependsOn", "exitCriteria",
                "verifiedCriteriaIndices", "humanPin", "issueNumber", "impact", "effort", "assignedWorktree", "correlatedThreadID",
            ])
        try roundTrip(
            Wire.roadmapIdeaRecord, keys: ["id", "title", "summary", "tier", "splitNeedsHuman", "agentPositions", "discussionNumber"])
        try roundTrip(
            Wire.realityDossierSummary,
            keys: ["repoSlug", "harvestedAt", "recentCommits", "humanPinnedIssues", "readyToVerifyStepIDs", "driftNotes"])
        try roundTrip(
            Wire.portfolioProjectScorecard,
            keys: [
                "id", "projectName", "repoPath", "initialized", "objectivesCount", "shippedSteps", "totalSteps", "nowHorizonCount",
                "blockedCount",
            ])
        try roundTrip(
            Wire.northstarWorkspaceSnapshot,
            keys: ["repoSlug", "repoPath", "initialized", "trajectory", "objectives", "steps", "ideas", "providerId", "usedFallback"])
        try roundTrip(
            Wire.stepUpsertCommand,
            keys: [
                "id", "title", "summary", "tier", "horizon", "status", "objectiveIDs", "dependsOn", "exitCriteria", "humanPin",
                "impact", "effort", "assignedWorktree", "correlatedThreadID",
            ])
        try roundTrip(Wire.verifyShipCommand, keys: ["stepID", "verifiedCriteriaIndices", "markShipped"])
        try roundTrip(Wire.swarmPlanBrief, keys: ["focusTopic", "targetHorizon", "antigravityPrompt", "claudePrompt", "codexPrompt"])
        try roundTrip(
            Wire.northstarSyncReceipt, keys: ["ok", "validatedStepCount", "acyclicDAG", "criticalPath", "syncedSurfaces", "summary"])
    }

    @Test func testNotifications() throws {
        try roundTrip(Wire.notificationAction, keys: ["id", "label", "style"])
        try roundTrip(
            Wire.notificationRequest,
            keys: [
                "id", "dedupeKey", "scope", "tone", "priority", "title", "message", "symbol", "durationSeconds", "persistent",
                "actions", "progress", "createdAt",
            ])
        try roundTrip(Wire.notificationReceipt, keys: ["id", "accepted", "clampedReasons"])
        try roundTrip(Wire.notificationDestinationDescriptor, keys: ["id", "displayName", "detail", "symbol", "supportsActions"])
    }

    @Test func testPluginInstaller() throws {
        try roundTrip(
            Wire.pluginInspectResult,
            keys: [
                "repoSlug", "pinnedCommitSHA", "hostDerivedTier", "deliveryMode", "attestationVerified", "sdkProvenanceVerified",
                "pluginID", "name", "version", "summary", "license", "providedContracts", "requestedCapabilities", "uiSeams",
                "compatible", "requiresSdkRebuild", "blockingReasons",
            ])
        try roundTrip(
            Wire.installedPluginReleaseRecord,
            keys: [
                "id", "name", "version", "previousVersion", "repoSlug", "pinnedCommitSHA", "hostDerivedTier", "deliveryMode",
                "artifactSHA256", "sdkAbiEpoch", "providedContracts", "requestedCapabilities", "uiSeams", "enabledProjects",
                "globallyEnabled", "processRunID",
            ])
        try roundTrip(Wire.pluginInstallReceipt, keys: ["ok", "record", "processRunID", "processLogLines", "errorCode", "summary"])
    }

    @Test func testPolicyGuard() throws {
        try roundTrip(
            Wire.policyGuardVerdict,
            keys: ["decision", "shortCircuited", "failClosed", "executedStages", "reason", "ruleId", "decidingProvider"])
    }

    @Test func testProjectRegistry() throws {
        try roundTrip(
            Wire.localStorageConfiguration,
            keys: ["rootDirectory", "ownerScopedLayout", "worktreeStrategy", "worktreeTemplate", "configured"])
        try roundTrip(Wire.derivedRootProposal, keys: ["rootDirectory", "ownerScopedLayout", "sampleCount", "confidence"])
        try roundTrip(Wire.discoveredLocalRepo, keys: ["path", "name", "owner", "remoteURL", "branch", "alreadyRegistered"])
        try roundTrip(
            Wire.workshopProjectRecord,
            keys: [
                "id", "name", "localPath", "remoteURL", "owner", "defaultBranch", "activeWorktreePath", "worktreeCount",
                "lastOpenedAt",
            ])
    }

    @Test func testRulebookEngine() throws {
        try roundTrip(Wire.effectiveRuleSummary, keys: ["id", "title", "scope", "source", "globs"])
        try roundTrip(
            Wire.rulebookStatusResult, keys: ["initialized", "ruleCount", "harnesses", "driftDetected", "providerId", "usedFallback"])
        try roundTrip(Wire.effectiveRulesResult, keys: ["rules", "providerId", "usedFallback"])
        try roundTrip(Wire.rulebookSyncResult, keys: ["synced", "changedFiles", "checkOnly", "providerId"])
        try roundTrip(Wire.rulebookExplainResult, keys: ["ruleId", "summary", "source", "providerId"])
    }

    @Test func testSCMProvider() throws {
        try roundTrip(Wire.scmAccountSummary, keys: ["id", "provider", "handle", "displayName", "avatarURL", "host", "active"])
        try roundTrip(Wire.scmRepositoryQuery, keys: ["accountID", "search", "includePrivate", "limit"])
        try roundTrip(
            Wire.scmRepositoryDescriptor,
            keys: [
                "id", "provider", "owner", "name", "fullName", "cloneURL", "sshURL", "defaultBranch", "isPrivate", "summary",
                "localPath", "currentBranch", "isDirty", "updatedAt",
            ])
        try roundTrip(Wire.scmCloneRequest, keys: ["remoteURL", "destinationPath", "branch", "accountID"])
        try roundTrip(Wire.scmCloneResult, keys: ["ok", "localPath", "branch", "message", "repository"])
        try roundTrip(Wire.scmRepositoryCollectionResult, keys: ["repositories", "succeededProviders", "failedProviders"])
    }

    @Test func testSecretProvider() throws {
        try roundTrip(Wire.secretResolveResult, keys: ["values", "missing", "providerId"])
        try roundTrip(Wire.secretNamesResult, keys: ["names", "providerId"])
        try roundTrip(Wire.secretProviderHealth, keys: ["ok", "backend", "detail", "providerId"])
        try roundTrip(Wire.secretProvisionResult, keys: ["provisioned", "skipped", "dryRun", "providerId"])
    }

    @Test func testSettingsDestination() throws {
        try roundTrip(Wire.settingsScopeDescriptor, keys: ["scope", "label", "target", "writable", "enforced", "revision"])
        try roundTrip(Wire.settingsDestinationValue, keys: ["settingID", "value", "source", "revision", "enforced"])
        try roundTrip(Wire.settingsSnapshot, keys: ["scope", "target", "revision", "entries"])
        try roundTrip(
            Wire.settingsWriteRequest,
            keys: ["requestID", "idempotencyID", "settingID", "scope", "target", "value", "expectedRevision"])
        try roundTrip(Wire.settingsDiffEntry, keys: ["settingID", "previousValue", "proposedValue"])
        try roundTrip(Wire.settingsPatchPreview, keys: ["scope", "currentRevision", "conflict", "valid", "diffs", "diagnostics"])
        try roundTrip(Wire.settingsApplyResult, keys: ["applied", "conflict", "scope", "revision", "resolved", "message"])
    }

    @Test func testSettingsSchema() throws {
        try roundTrip(Wire.settingsControlOption, keys: ["value", "label"])
        try roundTrip(Wire.settingsFieldControl, keys: ["kind", "options", "minimum", "maximum"])
        try roundTrip(
            Wire.settingsSchemaField,
            keys: ["id", "section", "title", "summary", "control", "defaultValue", "scopes", "applicationTiming", "writePermission"])
        try roundTrip(Wire.settingsSchemaDocument, keys: ["id", "namespace", "version", "fields"])
        try roundTrip(Wire.settingsValidationResult, keys: ["fieldID", "valid", "issues"])
    }

    @Test func testShellSlot() throws {
        try roundTrip(Wire.shellSlotContribution, keys: ["slotID", "title", "role", "summary", "sourceProvider"])
        try roundTrip(Wire.shellSlotCollectionResult, keys: ["contributions", "succeededProviders", "failedProviders"])
        try roundTrip(Wire.debugExtensionDescriptor, keys: ["extensionID", "title", "surface", "summary", "sourceProvider"])
        try roundTrip(Wire.debugExtensionCollectionResult, keys: ["extensions", "succeededProviders", "failedProviders"])
    }

    @Test func testSpiKernel() throws {
        try roundTrip(Wire.spiProviderError, keys: ["code", "message", "retryable"])
        try roundTrip(Wire.spiWireRequest, keys: ["spi", "id", "contract", "op", "params"])
        try roundTrip(Wire.spiWireResponse, keys: ["spi", "id", "ok", "provider", "contractVersion", "result", "error"])
        try roundTrip(Wire.spiExecConfig, keys: ["command", "args", "timeoutMs"])
        try roundTrip(Wire.spiStateConfig, keys: ["path", "registryFile"])
        try roundTrip(Wire.spiHybridTransports, keys: ["state", "exec"])
        try roundTrip(Wire.spiHealthConfig, keys: ["mode", "path"])
        try roundTrip(
            Wire.spiProviderDescriptor,
            keys: [
                "spiVersion", "contract", "contractVersion", "id", "enabled", "priority", "features", "transport", "static", "state",
                "exec", "transports", "opRouting", "health",
            ])
    }

    @Test func testThemeAppearance() throws {
        try roundTrip(
            Wire.themeAppearanceSettings,
            keys: ["themeID", "density", "fontScale", "reducedMotion", "highContrast", "matchSystemAppearance"])
        try roundTrip(
            Wire.themePackDescriptor,
            keys: ["id", "name", "summary", "scheme", "isBuiltIn", "canvasHex", "surfaceHex", "accentHex", "textPrimaryHex"])
        try roundTrip(
            Wire.themeAppearancePreview,
            keys: [
                "themeID", "resolvedThemeID", "fallbackApplied", "scheme", "canvasHex", "surfaceHex", "accentHex", "textPrimaryHex",
            ])
    }

    @Test func testVoiceProfile() throws {
        try roundTrip(
            Wire.voiceProfileSpec,
            keys: [
                "profileId", "name", "standard", "version", "tone", "pace", "readingGradeTarget", "maxSentenceWords",
                "activeVoiceRequired", "jargonPolicy", "formattingRules", "principles",
            ])
        try roundTrip(
            Wire.voiceProfileEntry, keys: ["providerId", "name", "priority", "features", "spec", "isActive", "usedFallback"])
        try roundTrip(
            Wire.voiceDirectivesResult,
            keys: ["profileId", "standard", "systemPrompt", "doRules", "dontRules", "checklist", "providerId", "usedFallback"])
        try roundTrip(
            Wire.voiceTextMetrics,
            keys: [
                "wordCountBefore", "wordCountAfter", "sentenceCountBefore", "sentenceCountAfter", "avgSentenceWordsBefore",
                "avgSentenceWordsAfter", "estimatedGradeBefore", "estimatedGradeAfter", "readingTimeSecAfter",
            ])
        try roundTrip(
            Wire.voiceTransformResult,
            keys: [
                "profileId", "standard", "originalText", "transformedText", "appliedRules", "metrics", "providerId", "usedFallback",
            ])
        try roundTrip(Wire.voiceAuditViolation, keys: ["ruleId", "severity", "message", "excerpt", "suggestion"])
        try roundTrip(
            Wire.voiceAuditMetrics,
            keys: ["wordCount", "sentenceCount", "avgSentenceWords", "maxSentenceWordsFound", "estimatedGrade"])
        try roundTrip(
            Wire.voiceAuditResult,
            keys: ["profileId", "standard", "score", "passed", "violations", "metrics", "providerId", "usedFallback"])
    }

    @Test func testWikiProvisioner() throws {
        try roundTrip(Wire.wikiPageSpec, keys: ["slug", "title", "sourcePath"])
        try roundTrip(
            Wire.wikiProvisionStatus, keys: ["repository", "availability", "wikiRemoteURL", "pageCount", "canProvision", "summary"])
        try roundTrip(Wire.wikiProvisionPlan, keys: ["repository", "availability", "actionable", "steps", "pages", "blockedReason"])
        try roundTrip(Wire.wikiProvisionRequest, keys: ["requestID", "idempotencyID", "repository", "enableIfDisabled", "pages"])
        try roundTrip(Wire.wikiProvisionResult, keys: ["ok", "availability", "provisionedPages", "revision", "message"])
        try roundTrip(Wire.wikiSyncRequest, keys: ["requestID", "idempotencyID", "repository", "pages", "commitMessage"])
        try roundTrip(Wire.wikiSyncResult, keys: ["ok", "syncedPages", "revision", "message"])
    }

    @Test func testWorkspaceWindowPolicy() throws {
        try roundTrip(Wire.workspaceWindowPolicy, keys: ["appLaunch", "projectOpen", "hubAccess", "lastWindowClose"])
        try roundTrip(Wire.workspaceWindowPolicyPreset, keys: ["id", "name", "summary", "policy"])
    }

    @Test func testWorktreeLifecycle() throws {
        try roundTrip(Wire.worktreeLifecycleOutcome, keys: ["ok", "message", "path", "providerId", "usedFallback"])
    }
}

/// Synthetic values fill every optional field to detect dropped keys.
enum Wire {
    // MARK: - AccountPool
    static let accountPoolEntry = AccountPoolEntry(
        accountID: "accountID", providerID: "providerID", displayName: "displayName", priority: 3, isDefaultForProvider: true,
        origin: .direct, matchedTagPath: "matchedTagPath", excluded: false, remainingQuotaPercent: 3)
    static let accountContinuationPolicy = AccountContinuationPolicy(
        preferSameProviderFirst: true, primaryCriterion: .quotaHeadroom, secondaryCriterion: .quotaHeadroom,
        crossProviderMode: .pauseForReview, keepLocalOnlyTurnsLocal: true)
    static let projectAccountPool = ProjectAccountPool(
        projectID: "projectID", target: "target", entries: [Wire.accountPoolEntry], continuationPolicy: Wire.accountContinuationPolicy)
    static let accountFailoverSimulationRequest = AccountFailoverSimulationRequest(
        projectID: "projectID", target: "target", exhaustedAccountIDs: ["exhaustedAccountIDs"], currentProviderID: "currentProviderID",
        localOnlyTurn: true)
    static let accountFailoverSimulationResult = AccountFailoverSimulationResult(
        selectedAccountID: "selectedAccountID", selectedProviderID: "selectedProviderID", switchedProvider: false,
        pausedForReview: false, exhausted: false, reason: "reason")

    // MARK: - AgentMessaging
    static let agentMessagingStatus = AgentMessagingStatus(
        connected: true, identity: "identity", transport: "static", endpoint: "https://example.invalid", actorKind: "actorKind",
        providerId: "providerId")
    static let agentMessagingSendRequest = AgentMessagingSendRequest(
        to: "to", body: "body", room: "room", subject: "subject", marker: "marker", replyTo: "replyTo", submissionId: "submissionId",
        correlationId: "correlationId")
    static let agentMessagingSendReceipt = AgentMessagingSendReceipt(delivered: true, messageId: "messageId", providerId: "providerId")
    static let agentMessagingRoom = AgentMessagingRoom(name: "name", state: "state")

    // MARK: - AssistantChat
    static let assistantChatCapabilities = AssistantChatCapabilities(
        streaming: true, cancellation: true, prewarming: true, toolCalls: true, effortSelection: true, sessionResume: true)
    static let assistantChatRequest = AssistantChatRequest(
        correlationID: "correlationID", prompt: "prompt", modelID: "modelID", effort: "effort", projectID: "projectID",
        sessionID: "sessionID")
    static let assistantChatToolEvent = AssistantChatToolEvent(id: "sample", name: "name", summary: "summary", ok: true)
    static let assistantChatDisplaySnapshot = AssistantChatDisplaySnapshot(
        runID: "runID", textLength: 3, checksum: 3, deltaCount: 3, toolCount: 3, finished: true)

    // MARK: - AssistantMemory
    static let assistantMemoryItem = AssistantMemoryItem(
        id: "sample", projectID: "projectID", sourceThreadID: "sourceThreadID", kind: .preference, title: "title", content: "content",
        tags: ["tags"], pinned: true, createdAt: Date(timeIntervalSince1970: 1_700_000_000),
        updatedAt: Date(timeIntervalSince1970: 1_700_000_000))
    static let assistantMemoryQuery = AssistantMemoryQuery(
        projectID: "projectID", promptText: "promptText", excludeThreadID: "excludeThreadID", limit: 3)

    // MARK: - CollaborationPolicy
    static let collaborationAllowlistEntry = CollaborationAllowlistEntry(
        id: "sample", principalID: "principalID", displayName: "displayName", kind: .person, allowed: true,
        requireExplicitApproval: true, allowedRooms: ["allowedRooms"])
    static let collaborationPolicy = CollaborationPolicy(
        trustTier: .localOnly, requireOperatorApprovalForInvites: true, allowRemoteTerminalShare: true, allowExternalAgents: true,
        redactSecretsBeforePublish: true, allowlist: [Wire.collaborationAllowlistEntry])
    static let collaborationAccessRequest = CollaborationAccessRequest(
        projectID: "projectID", room: "room", principalID: "principalID", principalKind: .person, requestsTerminalShare: true)
    static let collaborationAccessVerdict = CollaborationAccessVerdict(
        allowed: true, requiresOperatorApproval: true, matchedEntryID: "matchedEntryID", reason: "reason", failClosed: false)

    // MARK: - CompanionBrain
    static let companionAvailableModel = CompanionAvailableModel(
        id: "sample", providerID: "providerID", providerName: "providerName", displayName: "displayName", isLocal: true,
        costTier: .freeLocal)
    static let companionBrainModelPreference = CompanionBrainModelPreference(
        enabled: true, autoPickLowCost: true, selectedModelID: "selectedModelID", selectedProviderID: "selectedProviderID",
        cooldownSeconds: 0.5, maxResponseTokens: 3, allowAutonomousDecisions: true, allowProactiveReminders: true)
    static let companionNotificationContext = CompanionNotificationContext(
        id: "sample", title: "title", body: "body", category: "category", sourcePluginID: "sourcePluginID", severity: "severity",
        actionHint: "actionHint")
    static let companionProposedAction = CompanionProposedAction(
        id: "sample", actionID: "actionID", label: "label", rationale: "rationale", scope: .autonomous,
        parameters: ["sample": "parameters"])
    static let companionDecisionInput = CompanionDecisionInput(
        petName: "petName", characterTagline: "characterTagline", trigger: .notification,
        notification: Wire.companionNotificationContext, userPrompt: "userPrompt", ambientSignals: [Wire.companionAmbientSignal],
        recalledMemories: [Wire.companionMemoryEntry], availableActions: [Wire.companionActionDescriptor],
        preference: Wire.companionBrainModelPreference, resolvedModel: Wire.companionAvailableModel)
    static let companionDecisionOutput = CompanionDecisionOutput(
        shouldSpeak: true, speechText: "speechText", moodHint: "moodHint", proposedActions: [Wire.companionProposedAction],
        newMemories: [Wire.companionMemoryDraft], usedModelID: "usedModelID", usedFallback: false)
    static let companionMemoryEntry = CompanionMemoryEntry(
        id: "sample", kind: .reminder, content: "content", tags: ["tags"], importance: 0.5,
        createdAt: Date(timeIntervalSince1970: 1_700_000_000), lastAccessedAt: Date(timeIntervalSince1970: 1_700_000_000),
        accessCount: 3, dueAt: Date(timeIntervalSince1970: 1_700_000_000), triggerEvent: "triggerEvent",
        completedAt: Date(timeIntervalSince1970: 1_700_000_000))
    static let companionMemoryDraft = CompanionMemoryDraft(
        kind: .reminder, content: "content", tags: ["tags"], importance: 0.5, dueAt: Date(timeIntervalSince1970: 1_700_000_000),
        triggerEvent: "triggerEvent")
    static let companionMemoryQuery = CompanionMemoryQuery(
        queryText: "queryText", kinds: [.reminder], limit: 3, includeCompletedReminders: true, triggerEvent: "triggerEvent",
        now: Date(timeIntervalSince1970: 1_700_000_000))
    static let companionActionDescriptor = CompanionActionDescriptor(
        id: "sample", title: "title", summary: "summary", scope: .autonomous, providerID: "providerID", symbolName: "symbolName")
    static let companionActionInvocation = CompanionActionInvocation(
        actionID: "actionID", parameters: ["sample": "parameters"], userConfirmed: true)
    static let companionActionResult = CompanionActionResult(succeeded: true, message: "message", followUpSpeech: "followUpSpeech")
    static let companionAmbientSignal = CompanionAmbientSignal(
        id: "sample", source: "source", topic: "topic", summary: "summary", severity: "severity",
        observedAt: Date(timeIntervalSince1970: 1_700_000_000), metadata: ["sample": "metadata"])

    // MARK: - CompanionCharacter
    static let companionCharacterDescriptor = CompanionCharacterDescriptor(
        id: "sample", displayName: "displayName", author: "author", version: "1.0.0", tagline: "tagline",
        defaultGreeting: "defaultGreeting", rendererKind: .mesh3D, capabilities: [.cursorTracking], assetURI: "assetURI",
        accentHex: "accentHex", symbolName: "symbolName", matchHarnessKeywords: ["matchHarnessKeywords"], isBuiltIn: false)

    // MARK: - ContextProvider
    static let contextSnippet = ContextSnippet(title: "title", content: "content", priority: 3, sourceProvider: "sourceProvider")
    static let contextCollectionResult = ContextCollectionResult(
        items: [Wire.contextSnippet], succeededProviders: ["succeededProviders"], failedProviders: ["failedProviders"])

    // MARK: - DLPSanitizer
    static let dlpScanVerdict = DlpScanVerdict(
        decision: .allow, findingsCount: 3, failClosed: false, executedStages: 3, reason: "reason")
    static let dlpRedactionResult = DlpRedactionResult(text: "text", redactedCount: 3, executedStages: 3)

    // MARK: - DetachedTurnRunner
    static let detachedTurnDescriptor = DetachedTurnDescriptor(
        turnID: "turnID", projectID: "projectID", workerPID: 3, journalPath: "journalPath",
        startedAt: Date(timeIntervalSince1970: 1_700_000_000), status: .running)
    static let detachedTurnEvent = DetachedTurnEvent(
        turnID: "turnID", seq: 3, kind: .textDelta, payload: "payload", timestamp: Date(timeIntervalSince1970: 1_700_000_000))

    // MARK: - GitHubSettingsSync
    static let gitHubSyncTarget = GitHubSyncTarget(
        repository: "example/project", branch: "branch", documentPath: "documentPath", saveMode: .pullRequest)
    static let gitHubBranchProtectionStatus = GitHubBranchProtectionStatus(
        repository: "example/project", branch: "branch", isProtected: true, requiresPullRequest: true, allowsDirectCommit: true,
        reason: "reason")
    static let gitHubSyncStatus = GitHubSyncStatus(
        repository: "example/project", branch: "branch", connected: true, lastSyncedRevision: "lastSyncedRevision",
        pendingLocalChanges: 3, summary: "summary")
    static let gitHubSyncPlan = GitHubSyncPlan(
        target: Wire.gitHubSyncTarget, effectiveSaveMode: .pullRequest, settingKeys: ["settingKeys"],
        proposedCLIPlan: ["proposedCLIPlan"], proposedMCPTool: "proposedMCPTool", requiresReview: true, warnings: ["warnings"])
    static let gitHubSyncApplyRequest = GitHubSyncApplyRequest(
        requestID: "requestID", idempotencyID: "idempotencyID", target: Wire.gitHubSyncTarget, settingKeys: ["settingKeys"],
        expectedRevision: "expectedRevision", commitMessage: "commitMessage")
    static let gitHubSyncApplyResult = GitHubSyncApplyResult(
        ok: true, saveMode: .pullRequest, revision: "revision", pullRequestURL: "pullRequestURL", message: "message")

    // MARK: - HarnessAuth
    static let harnessTokenLifecycle = HarnessTokenLifecycle(
        expiresAt: Date(timeIntervalSince1970: 1_700_000_000), refreshable: true,
        lastRefreshedAt: Date(timeIntervalSince1970: 1_700_000_000), expirySource: .verified)
    static let harnessAuthCapabilities = HarnessAuthCapabilities(
        supportedMethods: [.oauth], allowsSimultaneousAuthMethods: true, supportsRefreshToken: true, supportsAutoRefresh: true,
        supportsMultiProfile: true, supportsLogout: true, supportsExpiryInspection: true)
    static let harnessAuthSubAccount = HarnessAuthSubAccount(
        id: "sample", provider: "provider", label: "label", method: .oauth, state: .signedOut, email: "sample@example.invalid",
        plan: "plan", workspace: "workspace", tokenLifecycle: Wire.harnessTokenLifecycle)
    static let harnessAuthSnapshot = HarnessAuthSnapshot(
        harnessId: "harnessId", activeMethod: .oauth, state: .signedOut, email: "sample@example.invalid", displayName: "displayName",
        workspace: "workspace", plan: "plan", profileId: "profileId", tokenLifecycle: Wire.harnessTokenLifecycle,
        capabilities: Wire.harnessAuthCapabilities, subAccounts: [Wire.harnessAuthSubAccount], detailMessage: "detailMessage",
        checkedAt: Date(timeIntervalSince1970: 1_700_000_000))
    static let harnessAuthOperationResult = HarnessAuthOperationResult(
        ok: true, snapshot: Wire.harnessAuthSnapshot, outputLog: "outputLog", failureReason: "failureReason", verified: true)

    // MARK: - HarnessDiscovery
    static let discoveredHarnessInfo = DiscoveredHarnessInfo(
        id: "sample", configDir: "configDir", adapter: "adapter", binaryVersion: "binaryVersion", version: "1.0.0", detected: true)
    static let harnessDiscoveryResult = HarnessDiscoveryResult(
        detectedIds: ["detectedIds"], harnesses: ["sample": Wire.discoveredHarnessInfo], updatedAt: "updatedAt",
        providerId: "providerId", usedFallback: false)
    static let harnessHomesResult = HarnessHomesResult(
        homes: ["sample": "homes"], updatedAt: "updatedAt", providerId: "providerId", usedFallback: false)

    // MARK: - HarnessInstallerPolicy
    static let harnessAllowedPackageRule = HarnessAllowedPackageRule(
        id: "sample", harnessID: "harnessID", method: .homebrewFormula, packageIdentifier: "packageIdentifier",
        allowedScope: .userLocal, allowQuietInstall: true, requireChecksumVerification: true)
    static let harnessInstallerPolicy = HarnessInstallerPolicy(
        approvalMode: .askEveryTime, defaultScope: .userLocal, recheckDiscoveryAfterInstall: true, retainProcessLogs: true,
        allowedRules: [Wire.harnessAllowedPackageRule])
    static let harnessInstallPlanRequest = HarnessInstallPlanRequest(
        harnessID: "harnessID", method: .homebrewFormula, packageIdentifier: "packageIdentifier", target: "target", scope: .userLocal,
        checksumVerified: true)
    static let harnessInstallPlanEvaluation = HarnessInstallPlanEvaluation(
        decision: .allowQuiet, requiresTerminalPreview: true, matchedRuleID: "matchedRuleID", reason: "reason", failClosed: false)

    // MARK: - HarnessLifecycle
    static let harnessLifecycleCapabilities = HarnessLifecycleCapabilities(
        canInstall: true, canUpdate: true, canRemove: true, installSummary: "installSummary", updateSummary: "updateSummary",
        removeSummary: "removeSummary")
    static let harnessLifecycleSnapshot = HarnessLifecycleSnapshot(
        harnessId: "harnessId", displayName: "displayName", mark: "mark", installed: true, origin: .npmGlobal(package: "sample"),
        installedVersion: "installedVersion", latestVersion: "latestVersion", updateAvailable: true,
        capabilities: Wire.harnessLifecycleCapabilities, checkedAt: Date(timeIntervalSince1970: 1_700_000_000))
    static let harnessLifecycleOperationResult = HarnessLifecycleOperationResult(
        ok: true, verified: true, snapshot: Wire.harnessLifecycleSnapshot, outputLog: "outputLog", failureReason: "failureReason")

    // MARK: - HotReload
    static let hotReloadUpdateSignal = HotReloadUpdateSignal(
        buildID: "buildID", kind: .nativeApp, artifactPath: "artifactPath", changedModules: ["changedModules"],
        builtAt: Date(timeIntervalSince1970: 1_700_000_000), requiresProcessRestart: true)

    // MARK: - InvitationContracts
    static let invitationPrincipalRef = InvitationPrincipalRef(issuer: "example", subject: "subject", displayHandle: "displayHandle")
    static let invitationActor = InvitationActor(
        principal: Wire.invitationPrincipalRef, displayName: "displayName", organization: "organization")
    static let identityAttestation = IdentityAttestation(
        token: "synthetic", principal: Wire.invitationPrincipalRef, audience: "audience", devicePublicKey: "devicePublicKey",
        nonce: "nonce", issuedAt: Date(timeIntervalSince1970: 1_700_000_000), expiresAt: Date(timeIntervalSince1970: 1_700_000_000),
        providerId: "providerId")
    static let targetClaimDescriptor = TargetClaimDescriptor(
        targetContract: "sample@1", endpoint: "https://example.invalid", tlsFingerprint: "tlsFingerprint", namespace: "namespace",
        room: "room", claimId: "claimId", scopeMetadata: ["sample": "scopeMetadata"],
        expiresAt: Date(timeIntervalSince1970: 1_700_000_000), providerId: "providerId")
    static let signedInviteEnvelope = SignedInviteEnvelope(
        version: "1.0.0", inviteId: "inviteId", correlationId: "correlationId", createdAt: Date(timeIntervalSince1970: 1_700_000_000),
        expiresAt: Date(timeIntervalSince1970: 1_700_000_000), inviter: Wire.invitationActor, recipient: Wire.invitationPrincipalRef,
        target: Wire.targetClaimDescriptor, signature: "synthetic", signerKeyId: "signerKeyId")
    static let inviteDeliveryReceipt = InviteDeliveryReceipt(
        inviteId: "inviteId", delivered: true, channel: "channel", hookProviderId: "hookProviderId", queuedOffline: true)
    static let inviteHookFailure = InviteHookFailure(providerId: "providerId", code: "code", message: "message")
    static let invitePublishSummary = InvitePublishSummary(receipts: [Wire.inviteDeliveryReceipt], failures: [Wire.inviteHookFailure])
    static let invitePollResult = InvitePollResult(envelopes: [Wire.signedInviteEnvelope], failures: [Wire.inviteHookFailure])
    static let boundInvitationConnection = BoundInvitationConnection(
        connectionId: "connectionId", targetContract: "sample@1", endpoint: "https://example.invalid", namespace: "namespace",
        room: "room", operatorAddress: "operatorAddress", credentialRef: "synthetic", projectScope: "projectScope",
        providerId: "providerId")

    // MARK: - NorthstarRoadmap
    static let northstarObjectiveScore = NorthstarObjectiveScore(
        id: "sample", title: "title", total: 3, shipped: 3, inProgress: 3, ready: 3, blocked: 3, percent: 3, health: "health")
    static let trajectorySummary = TrajectorySummary(
        vision: "vision", nonGoals: ["nonGoals"], decisionTriggers: ["decisionTriggers"], canonicalBranch: "canonicalBranch",
        canonicalSha: "canonicalSha", wikiProjectionState: "wikiProjectionState")
    static let roadmapStepRecord = RoadmapStepRecord(
        id: "sample", title: "title", summary: "summary", tier: .northStar, horizon: .now, status: .idea,
        objectiveIDs: ["objectiveIDs"], dependsOn: ["dependsOn"], exitCriteria: ["exitCriteria"], verifiedCriteriaIndices: [3],
        humanPin: true, issueNumber: 3, impact: 3, effort: 3, assignedWorktree: "assignedWorktree",
        correlatedThreadID: "correlatedThreadID")
    static let roadmapIdeaRecord = RoadmapIdeaRecord(
        id: "sample", title: "title", summary: "summary", tier: .northStar, splitNeedsHuman: true,
        agentPositions: ["sample": "agentPositions"], discussionNumber: 3)
    static let realityDossierSummary = RealityDossierSummary(
        repoSlug: "example/project", harvestedAt: "harvestedAt", recentCommits: ["recentCommits"],
        humanPinnedIssues: ["humanPinnedIssues"], readyToVerifyStepIDs: ["readyToVerifyStepIDs"], driftNotes: ["driftNotes"])
    static let portfolioProjectScorecard = PortfolioProjectScorecard(
        id: "sample", projectName: "projectName", repoPath: "repoPath", initialized: true, objectivesCount: 3, shippedSteps: 3,
        totalSteps: 3, nowHorizonCount: 3, blockedCount: 3)
    static let northstarWorkspaceSnapshot = NorthstarWorkspaceSnapshot(
        repoSlug: "example/project", repoPath: "repoPath", initialized: true, trajectory: Wire.trajectorySummary,
        objectives: [Wire.northstarObjectiveScore], steps: [Wire.roadmapStepRecord], ideas: [Wire.roadmapIdeaRecord],
        providerId: "providerId", usedFallback: false)
    static let stepUpsertCommand = StepUpsertCommand(
        id: "sample", title: "title", summary: "summary", tier: .northStar, horizon: .now, status: .idea,
        objectiveIDs: ["objectiveIDs"], dependsOn: ["dependsOn"], exitCriteria: ["exitCriteria"], humanPin: true, impact: 3, effort: 3,
        assignedWorktree: "assignedWorktree", correlatedThreadID: "correlatedThreadID")
    static let verifyShipCommand = VerifyShipCommand(stepID: "stepID", verifiedCriteriaIndices: [3], markShipped: true)
    static let swarmPlanBrief = SwarmPlanBrief(
        focusTopic: "focusTopic", targetHorizon: .now, antigravityPrompt: "antigravityPrompt", claudePrompt: "claudePrompt",
        codexPrompt: "codexPrompt")
    static let northstarSyncReceipt = NorthstarSyncReceipt(
        ok: true, validatedStepCount: 3, acyclicDAG: true, criticalPath: ["criticalPath"], syncedSurfaces: ["syncedSurfaces"],
        summary: "summary")

    // MARK: - Notifications
    static let notificationAction = NotificationAction(id: "sample", label: "label", style: .quiet)
    static let notificationRequest = NotificationRequest(
        id: "sample", dedupeKey: "dedupeKey", scope: .external(pluginID: "sample"), tone: .info, priority: .normal, title: "title",
        message: "message", symbol: "symbol", durationSeconds: 0.5, persistent: true, actions: [Wire.notificationAction],
        progress: 0.5, createdAt: Date(timeIntervalSince1970: 1_700_000_000))
    static let notificationReceipt = NotificationReceipt(id: "sample", accepted: true, clampedReasons: ["clampedReasons"])
    static let notificationDestinationDescriptor = NotificationDestinationDescriptor(
        id: "sample", displayName: "displayName", detail: "detail", symbol: "symbol", supportsActions: true)

    // MARK: - PluginInstaller
    static let pluginInspectResult = PluginInspectResult(
        repoSlug: "example/project", pinnedCommitSHA: "pinnedCommitSHA", hostDerivedTier: "hostDerivedTier",
        deliveryMode: .prebuiltRelease, attestationVerified: true, sdkProvenanceVerified: true, pluginID: "pluginID", name: "name",
        version: "1.0.0", summary: "summary", license: "UNKNOWN", providedContracts: ["providedContracts"],
        requestedCapabilities: ["requestedCapabilities"], uiSeams: ["uiSeams"], compatible: true, requiresSdkRebuild: false,
        blockingReasons: ["blockingReasons"])
    static let installedPluginReleaseRecord = InstalledPluginReleaseRecord(
        id: "sample", name: "name", version: "1.0.0", previousVersion: "previousVersion", repoSlug: "example/project",
        pinnedCommitSHA: "pinnedCommitSHA", hostDerivedTier: "hostDerivedTier", deliveryMode: .prebuiltRelease,
        artifactSHA256: "artifactSHA256", sdkAbiEpoch: 3, providedContracts: ["providedContracts"],
        requestedCapabilities: ["requestedCapabilities"], uiSeams: ["uiSeams"], enabledProjects: ["enabledProjects"],
        globallyEnabled: true, processRunID: "processRunID")
    static let pluginInstallReceipt = PluginInstallReceipt(
        ok: true, record: Wire.installedPluginReleaseRecord, processRunID: "processRunID", processLogLines: ["processLogLines"],
        errorCode: "errorCode", summary: "summary")

    // MARK: - PolicyGuard
    static let policyGuardVerdict = PolicyGuardVerdict(
        decision: .allow, shortCircuited: true, failClosed: false, executedStages: 3, reason: "reason", ruleId: "ruleId",
        decidingProvider: "decidingProvider")

    // MARK: - ProjectRegistry
    static let localStorageConfiguration = LocalStorageConfiguration(
        rootDirectory: "rootDirectory", ownerScopedLayout: true, worktreeStrategy: .centralizedCanonical,
        worktreeTemplate: "worktreeTemplate", configured: true)
    static let derivedRootProposal = DerivedRootProposal(
        rootDirectory: "rootDirectory", ownerScopedLayout: true, sampleCount: 3, confidence: .medium)
    static let discoveredLocalRepo = DiscoveredLocalRepo(
        path: "path", name: "name", owner: "owner", remoteURL: "remoteURL", branch: "branch", alreadyRegistered: true)
    static let workshopProjectRecord = WorkshopProjectRecord(
        id: "sample", name: "name", localPath: "localPath", remoteURL: "remoteURL", owner: "owner", defaultBranch: "defaultBranch",
        activeWorktreePath: "activeWorktreePath", worktreeCount: 3, lastOpenedAt: "lastOpenedAt")

    // MARK: - RulebookEngine
    static let effectiveRuleSummary = EffectiveRuleSummary(
        id: "sample", title: "title", scope: "sample", source: "source", globs: ["globs"])
    static let rulebookStatusResult = RulebookStatusResult(
        initialized: true, ruleCount: 3, harnesses: ["harnesses"], driftDetected: true, providerId: "providerId", usedFallback: false)
    static let effectiveRulesResult = EffectiveRulesResult(
        rules: [Wire.effectiveRuleSummary], providerId: "providerId", usedFallback: false)
    static let rulebookSyncResult = RulebookSyncResult(
        synced: true, changedFiles: ["changedFiles"], checkOnly: true, providerId: "providerId")
    static let rulebookExplainResult = RulebookExplainResult(
        ruleId: "ruleId", summary: "summary", source: "source", providerId: "providerId")

    // MARK: - SCMProvider
    static let scmAccountSummary = SCMAccountSummary(
        id: "sample", provider: .github, handle: "handle", displayName: "displayName", avatarURL: "avatarURL", host: "host",
        active: true)
    static let scmRepositoryQuery = SCMRepositoryQuery(accountID: "accountID", search: "search", includePrivate: true, limit: 3)
    static let scmRepositoryDescriptor = SCMRepositoryDescriptor(
        id: "sample", provider: .github, owner: "owner", name: "name", fullName: "fullName", cloneURL: "cloneURL", sshURL: "sshURL",
        defaultBranch: "defaultBranch", isPrivate: false, summary: "summary", localPath: "localPath", currentBranch: "currentBranch",
        isDirty: true, updatedAt: "updatedAt")
    static let scmCloneRequest = SCMCloneRequest(
        remoteURL: "remoteURL", destinationPath: "destinationPath", branch: "branch", accountID: "accountID")
    static let scmCloneResult = SCMCloneResult(
        ok: true, localPath: "localPath", branch: "branch", message: "message", repository: Wire.scmRepositoryDescriptor)
    static let scmRepositoryCollectionResult = SCMRepositoryCollectionResult(
        repositories: [Wire.scmRepositoryDescriptor], succeededProviders: ["succeededProviders"], failedProviders: ["failedProviders"])

    // MARK: - SecretProvider
    static let secretResolveResult = SecretResolveResult(values: ["sample": "values"], missing: ["missing"], providerId: "providerId")
    static let secretNamesResult = SecretNamesResult(names: ["names"], providerId: "providerId")
    static let secretProviderHealth = SecretProviderHealth(ok: true, backend: "backend", detail: "detail", providerId: "providerId")
    static let secretProvisionResult = SecretProvisionResult(
        provisioned: ["provisioned"], skipped: ["skipped"], dryRun: true, providerId: "providerId")

    // MARK: - SettingsDestination
    static let settingsScopeDescriptor = SettingsScopeDescriptor(
        scope: .personal, label: "label", target: "target", writable: true, enforced: true, revision: 3)
    static let settingsDestinationValue = SettingsDestinationValue(
        settingID: "settingID", value: .string("payload"), source: .personal, revision: 3, enforced: true)
    static let settingsSnapshot = SettingsSnapshot(
        scope: .personal, target: "target", revision: 3, entries: ["sample": .string("payload")])
    static let settingsWriteRequest = SettingsWriteRequest(
        requestID: "requestID", idempotencyID: "idempotencyID", settingID: "settingID", scope: .personal, target: "target",
        value: .string("payload"), expectedRevision: 3)
    static let settingsDiffEntry = SettingsDiffEntry(
        settingID: "settingID", previousValue: .string("payload"), proposedValue: .string("payload"))
    static let settingsPatchPreview = SettingsPatchPreview(
        scope: .personal, currentRevision: 3, conflict: false, valid: true, diffs: [Wire.settingsDiffEntry],
        diagnostics: ["diagnostics"])
    static let settingsApplyResult = SettingsApplyResult(
        applied: true, conflict: false, scope: .personal, revision: 3, resolved: Wire.settingsDestinationValue, message: "message")

    // MARK: - SettingsSchema
    static let settingsControlOption = SettingsControlOption(value: .string("payload"), label: "label")
    static let settingsFieldControl = SettingsFieldControl(
        kind: .toggle, options: [Wire.settingsControlOption], minimum: 0.5, maximum: 0.5)
    static let settingsSchemaField = SettingsSchemaField(
        id: "sample", section: .accounts, title: "title", summary: "summary", control: Wire.settingsFieldControl,
        defaultValue: .string("payload"), scopes: [.personal], applicationTiming: .immediate, writePermission: .userEditable)
    static let settingsSchemaDocument = SettingsSchemaDocument(
        id: "sample", namespace: "namespace", version: "1.0.0", fields: [Wire.settingsSchemaField])
    static let settingsValidationResult = SettingsValidationResult(fieldID: "fieldID", valid: true, issues: ["issues"])

    // MARK: - ShellSlot
    static let shellSlotContribution = ShellSlotContribution(
        slotID: "slotID", title: "title", role: "role", summary: "summary", sourceProvider: "sourceProvider")
    static let shellSlotCollectionResult = ShellSlotCollectionResult(
        contributions: [Wire.shellSlotContribution], succeededProviders: ["succeededProviders"], failedProviders: ["failedProviders"])
    static let debugExtensionDescriptor = DebugExtensionDescriptor(
        extensionID: "extensionID", title: "title", surface: "surface", summary: "summary", sourceProvider: "sourceProvider")
    static let debugExtensionCollectionResult = DebugExtensionCollectionResult(
        extensions: [Wire.debugExtensionDescriptor], succeededProviders: ["succeededProviders"], failedProviders: ["failedProviders"])

    // MARK: - SpiKernel
    static let spiProviderError = SpiProviderError(code: "code", message: "message", retryable: true)
    static let spiWireRequest = SpiWireRequest(
        spi: spiVersion, id: "sample", contract: "sample@1", op: "op", params: ["sample": .string("payload")])
    static let spiWireResponse = SpiWireResponse(
        spi: spiVersion, id: "sample", ok: true, provider: "provider", contractVersion: "1.0.0", result: .string("payload"),
        error: Wire.spiProviderError)
    static let spiExecConfig = SpiExecConfig(command: "command", args: ["args"], timeoutMs: 3)
    static let spiStateConfig = SpiStateConfig(path: "path", registryFile: "registryFile")
    static let spiHybridTransports = SpiHybridTransports(state: Wire.spiStateConfig, exec: Wire.spiExecConfig)
    static let spiHealthConfig = SpiHealthConfig(mode: "mode", path: "path")
    static let spiProviderDescriptor = SpiProviderDescriptor(
        spiVersion: spiVersion, contract: "sample@1", contractVersion: "1.0.0", id: "sample", enabled: true, priority: 3,
        features: ["features"], transport: "static", staticPayload: .string("payload"), state: Wire.spiStateConfig,
        exec: Wire.spiExecConfig, transports: Wire.spiHybridTransports, opRouting: ["sample": ["opRouting"]],
        health: Wire.spiHealthConfig)

    // MARK: - ThemeAppearance
    static let themeAppearanceSettings = ThemeAppearanceSettings(
        themeID: "themeID", density: .compact, fontScale: 0.5, reducedMotion: true, highContrast: true, matchSystemAppearance: true)
    static let themePackDescriptor = ThemePackDescriptor(
        id: "sample", name: "name", summary: "summary", scheme: .dark, isBuiltIn: false, canvasHex: "canvasHex",
        surfaceHex: "surfaceHex", accentHex: "accentHex", textPrimaryHex: "textPrimaryHex")
    static let themeAppearancePreview = ThemeAppearancePreview(
        themeID: "themeID", resolvedThemeID: "resolvedThemeID", fallbackApplied: true, scheme: .dark, canvasHex: "canvasHex",
        surfaceHex: "surfaceHex", accentHex: "accentHex", textPrimaryHex: "textPrimaryHex")

    // MARK: - VoiceProfile
    static let voiceProfileSpec = VoiceProfileSpec(
        profileId: "profileId", name: "name", standard: "standard", version: "1.0.0", tone: "tone", pace: "pace",
        readingGradeTarget: 0.5, maxSentenceWords: 3, activeVoiceRequired: true, jargonPolicy: "jargonPolicy",
        formattingRules: ["formattingRules"], principles: ["principles"])
    static let voiceProfileEntry = VoiceProfileEntry(
        providerId: "providerId", name: "name", priority: 3, features: ["features"], spec: Wire.voiceProfileSpec, isActive: true,
        usedFallback: false)
    static let voiceDirectivesResult = VoiceDirectivesResult(
        profileId: "profileId", standard: "standard", systemPrompt: "systemPrompt", doRules: ["doRules"], dontRules: ["dontRules"],
        checklist: ["checklist"], providerId: "providerId", usedFallback: false)
    static let voiceTextMetrics = VoiceTextMetrics(
        wordCountBefore: 3, wordCountAfter: 3, sentenceCountBefore: 3, sentenceCountAfter: 3, avgSentenceWordsBefore: 0.5,
        avgSentenceWordsAfter: 0.5, estimatedGradeBefore: 0.5, estimatedGradeAfter: 0.5, readingTimeSecAfter: 0.5)
    static let voiceTransformResult = VoiceTransformResult(
        profileId: "profileId", standard: "standard", originalText: "originalText", transformedText: "transformedText",
        appliedRules: ["appliedRules"], metrics: Wire.voiceTextMetrics, providerId: "providerId", usedFallback: false)
    static let voiceAuditViolation = VoiceAuditViolation(
        ruleId: "ruleId", severity: .info, message: "message", excerpt: "excerpt", suggestion: "suggestion")
    static let voiceAuditMetrics = VoiceAuditMetrics(
        wordCount: 3, sentenceCount: 3, avgSentenceWords: 0.5, maxSentenceWordsFound: 3, estimatedGrade: 0.5)
    static let voiceAuditResult = VoiceAuditResult(
        profileId: "profileId", standard: "standard", score: 0.5, passed: true, violations: [Wire.voiceAuditViolation],
        metrics: Wire.voiceAuditMetrics, providerId: "providerId", usedFallback: false)

    // MARK: - WikiProvisioner
    static let wikiPageSpec = WikiPageSpec(slug: "slug", title: "title", sourcePath: "sourcePath")
    static let wikiProvisionStatus = WikiProvisionStatus(
        repository: "example/project", availability: .enabled, wikiRemoteURL: "wikiRemoteURL", pageCount: 3, canProvision: true,
        summary: "summary")
    static let wikiProvisionPlan = WikiProvisionPlan(
        repository: "example/project", availability: .enabled, actionable: true, steps: ["steps"], pages: [Wire.wikiPageSpec],
        blockedReason: "blockedReason")
    static let wikiProvisionRequest = WikiProvisionRequest(
        requestID: "requestID", idempotencyID: "idempotencyID", repository: "example/project", enableIfDisabled: true,
        pages: [Wire.wikiPageSpec])
    static let wikiProvisionResult = WikiProvisionResult(
        ok: true, availability: .enabled, provisionedPages: ["provisionedPages"], revision: "revision", message: "message")
    static let wikiSyncRequest = WikiSyncRequest(
        requestID: "requestID", idempotencyID: "idempotencyID", repository: "example/project", pages: [Wire.wikiPageSpec],
        commitMessage: "commitMessage")
    static let wikiSyncResult = WikiSyncResult(ok: true, syncedPages: ["syncedPages"], revision: "revision", message: "message")

    // MARK: - WorkspaceWindowPolicy
    static let workspaceWindowPolicy = WorkspaceWindowPolicy(
        appLaunch: .projectsHub, projectOpen: .focusOrNewWindow, hubAccess: .titlebarAndShortcut, lastWindowClose: .reopenProjectsHub)
    static let workspaceWindowPolicyPreset = WorkspaceWindowPolicyPreset(
        id: "sample", name: "name", summary: "summary", policy: Wire.workspaceWindowPolicy)

    // MARK: - WorktreeLifecycle
    static let worktreeLifecycleOutcome = WorktreeLifecycleOutcome(
        ok: true, message: "message", path: "path", providerId: "providerId", usedFallback: false)
}
