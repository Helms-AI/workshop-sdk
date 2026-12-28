import AppKit
import Foundation
import SwiftUI
import Testing
import UIBase
import WorkshopPanelsV4
import WorkshopTheme
import WorkshopUI

@Suite("Phase 5A — Tier A Declarative Macro Engine & Generative UI Pack Registry")
struct Phase5ATierAMacrosAndPackRegistryTests {
    // MARK: - Canonical Fixtures (Simple ReadinessCard + Complex $mapArray ServiceHealthMatrix)

    private static let readinessCardTemplateJSON = #"""
    {
      "schema": "workshop-openui-template@1",
      "kind": "acme.release.ReadinessCard",
      "limits": { "maxDepth": 8, "maxExpandedNodes": 128, "maxRepeatItems": 32 },
      "propsSchema": {
        "title": { "type": "string", "required": true, "maxLength": 120 },
        "status": { "type": "string", "required": false, "default": "ready", "enumValues": ["ready", "warn", "blocked"] },
        "checks": { "type": "array", "required": false, "default": [], "maxItems": 32 },
        "blockers": { "type": "array", "required": false, "default": [], "maxItems": 16 }
      },
      "slots": {
        "footer": { "maxChildren": 2, "allowedKinds": ["actionBar", "button", "label"] }
      },
      "root": {
        "id": "card",
        "kind": "section",
        "title": { "$ref": "props.title" },
        "children": [
          {
            "id": "status-badge",
            "kind": "badge",
            "text": { "$ref": "props.status" },
            "tone": { "$mapTone": { "ref": "props.status", "cases": { "ready": "success", "warn": "warning", "blocked": "danger" }, "default": "neutral" } }
          },
          {
            "$when": { "nonEmpty": "props.blockers" },
            "then": {
              "id": "blockers-col",
              "kind": "column",
              "children": [
                {
                  "$each": "props.blockers",
                  "as": "blocker",
                  "maxItems": 16,
                  "template": {
                    "id": "blocker-callout",
                    "kind": "callout",
                    "title": { "$template": "Blocker #{{loop.position}}" },
                    "text": { "$ref": "blocker.summary", "fallback": "Unspecified blocker" },
                    "tone": "danger"
                  }
                }
              ]
            }
          },
          {
            "id": "checks-col",
            "kind": "column",
            "children": [
              {
                "$each": "props.checks",
                "as": "check",
                "maxItems": 32,
                "empty": { "id": "checks-empty", "kind": "label", "text": "No checks recorded yet.", "tone": "secondary" },
                "template": {
                  "id": "check-row",
                  "kind": "row",
                  "children": [
                    {
                      "id": "check-badge",
                      "kind": "badge",
                      "text": { "$ref": "check.status", "fallback": "unknown" },
                      "tone": { "$mapTone": { "ref": "check.status", "cases": { "pass": "success", "warn": "warning", "fail": "danger" }, "default": "neutral" } }
                    },
                    { "id": "check-label", "kind": "label", "text": { "$template": "{{check.name}} — {{check.detail}}" }, "tone": "primary" }
                  ]
                }
              }
            ]
          },
          {
            "$slot": "footer",
            "fallback": [{ "id": "default-footer", "kind": "label", "text": "Ready for host review.", "tone": "secondary" }]
          }
        ]
      }
    }
    """#

    private static let serviceHealthMatrixTemplateJSON = #"""
    {
      "schema": "workshop-openui-template@1",
      "kind": "acme.release.ServiceHealthMatrix",
      "limits": { "maxDepth": 10, "maxExpandedNodes": 128, "maxRepeatItems": 64 },
      "propsSchema": {
        "title": { "type": "string", "required": true, "maxLength": 120 },
        "thresholdMs": { "type": "double", "required": false, "default": 250.0 },
        "strictMode": { "type": "bool", "required": false, "default": false },
        "services": { "type": "array", "required": true, "maxItems": 64 }
      },
      "root": {
        "id": "matrix-root",
        "kind": "column",
        "children": [
          {
            "id": "summary-callout",
            "kind": "callout",
            "title": { "$ref": "props.title" },
            "text": {
              "$cond": {
                "all": [
                  { "equals": ["props.strictMode", true] },
                  { "nonEmpty": "props.services" }
                ]
              },
              "then": "Strict SLA evaluation active",
              "else": "Standard SLA monitoring"
            },
            "tone": {
              "$cond": { "equals": ["props.strictMode", true] },
              "then": "warning",
              "else": "accent"
            }
          },
          {
            "id": "services-table",
            "kind": "dataTable",
            "title": { "$ref": "props.title" },
            "props": {
              "columns": [
                { "id": "name", "title": "Service", "alignment": "leading" },
                { "id": "status", "title": "Status", "alignment": "center" },
                { "id": "p95", "title": "P95 ms", "alignment": "trailing" }
              ],
              "rows": {
                "$mapArray": "props.services",
                "as": "svc",
                "maxItems": 64,
                "item": {
                  "id": { "$ref": "svc.id" },
                  "statusLabel": { "$ref": "svc.status" },
                  "statusTone": { "$mapTone": { "ref": "svc.status", "cases": { "healthy": "success", "degraded": "warning", "down": "danger" }, "default": "neutral" } },
                  "cells": {
                    "name": { "$ref": "svc.name" },
                    "status": { "$ref": "svc.status" },
                    "p95": { "$template": "{{svc.p95Ms}} ms" }
                  }
                }
              }
            }
          },
          {
            "id": "latency-chart",
            "kind": "chart",
            "title": "Service Latency",
            "props": {
              "points": {
                "$mapArray": "props.services",
                "as": "svc",
                "maxItems": 64,
                "item": {
                  "label": { "$ref": "svc.name" },
                  "value": { "$ref": "svc.p95Ms" }
                }
              }
            }
          }
        ]
      }
    }
    """#

    private static let packManifestJSON = #"""
    {
      "schema": "workshop-generative-ui-pack@1",
      "packID": "acme.release-pack",
      "version": "1.2.0",
      "componentPrefix": "acme.release",
      "tier": "dataOnly",
      "templates": [
        {
          "kind": "acme.release.ReadinessCard",
          "displayName": "Release Readiness Card",
          "category": "release",
          "summary": "Release status badge, blockers, checks, and optional footer.",
          "templatePath": "Resources/templates/release-readiness-card.openui.json",
          "previewProps": {
            "title": "Release v1.4.0",
            "status": "ready",
            "checks": [
              { "name": "Build", "status": "pass", "detail": "Signed DMG" }
            ]
          }
        },
        {
          "kind": "acme.release.ServiceHealthMatrix",
          "displayName": "Service Health Matrix",
          "category": "observability",
          "summary": "Multi-service latency table and chart.",
          "templatePath": "Resources/templates/service-health-matrix.openui.json",
          "previewProps": {
            "title": "Core Services",
            "strictMode": true,
            "services": [
              { "id": "api", "name": "Gateway API", "status": "healthy", "p95Ms": 42 },
              { "id": "worker", "name": "Queue Worker", "status": "degraded", "p95Ms": 310 }
            ]
          }
        }
      ],
      "autoProjections": [
        {
          "id": "release-card",
          "matchSource": "acme.release.check",
          "templateKind": "acme.release.ReadinessCard",
          "priority": 100
        }
      ],
      "skills": ["release-readiness"]
    }
    """#

    private static func decodeTemplate(_ json: String) throws -> OpenUITemplateDocument {
        try JSONDecoder().decode(OpenUITemplateDocument.self, from: Data(json.utf8))
    }

    private static func makeSamplePackResources() -> [String: Data] {
        [
            GenerativeUIPackContractID.packManifestResourcePath: Data(packManifestJSON.utf8),
            "Resources/templates/release-readiness-card.openui.json": Data(readinessCardTemplateJSON.utf8),
            "Resources/templates/service-health-matrix.openui.json": Data(serviceHealthMatrixTemplateJSON.utf8),
        ]
    }

    // MARK: - 1. GenerativeUIPackManifest Namespace, Core-Collision & Path Enforcement

    @Test("GenerativeUIPackManifest validates valid external dataOnly pack and rejects invalid prefixes, helms.* hijacking, built-in collisions, and unsafe template paths")
    func packManifestValidationEnforcesAllInvariants() throws {
        let valid = try JSONDecoder().decode(GenerativeUIPackManifest.self, from: Data(Self.packManifestJSON.utf8))
        try valid.validate(trustTier: .externalPublic)
        #expect(valid.validationErrors(trustTier: .externalPublic).isEmpty)

        // Invalid componentPrefix patterns
        for badPrefix in ["Acme.Release", "single", "a.b.c", "1bad.prefix", "bad_.prefix", "acme.-bad", ""] {
            let bad = GenerativeUIPackManifest(
                packID: "acme.test",
                version: "1.0.0",
                componentPrefix: badPrefix,
                tier: .dataOnly,
                templates: [
                    GenerativeUITemplateEntry(
                        kind: "\(badPrefix).Card",
                        displayName: "Card",
                        category: "general",
                        templatePath: "Resources/templates/card.openui.json"
                    )
                ]
            )
            let errors = bad.validationErrors(trustTier: .externalPublic)
            #expect(errors.contains(.invalidComponentPrefix(badPrefix)), "Expected invalidComponentPrefix for \(badPrefix)")
        }

        // helms.* namespace rejected for externalPublic, accepted for system / internalPlugin
        let helmsPack = GenerativeUIPackManifest(
            packID: "helms.internal-cards",
            version: "1.0.0",
            componentPrefix: "helms.cards",
            tier: .dataOnly,
            templates: [
                GenerativeUITemplateEntry(
                    kind: "helms.cards.AuditCard",
                    displayName: "Audit Card",
                    category: "audit",
                    templatePath: "Resources/templates/audit.openui.json"
                )
            ]
        )
        #expect(helmsPack.validationErrors(trustTier: .externalPublic).contains(.reservedHelmsNamespace("helms.cards")))
        try helmsPack.validate(trustTier: .system)
        try helmsPack.validate(trustTier: .internalPlugin)

        // Template kind outside componentPrefix + "." rejected
        let wrongPrefix = GenerativeUIPackManifest(
            packID: "acme.pack",
            version: "1.0.0",
            componentPrefix: "acme.release",
            tier: .dataOnly,
            templates: [
                GenerativeUITemplateEntry(
                    kind: "other.release.Card",
                    displayName: "Card",
                    category: "general",
                    templatePath: "Resources/templates/card.openui.json"
                )
            ]
        )
        #expect(wrongPrefix.validationErrors().contains(.templateKindNamespaceMismatch(kind: "other.release.Card", expectedPrefix: "acme.release.")))

        // Collision with built-in PolyglotPanelComponentKind.allCases rejected
        for builtIn in [PolyglotPanelComponentKind.dataTable, .chart, .metricCard, .generativeCanvas] {
            let colliding = GenerativeUIPackManifest(
                packID: "acme.pack",
                version: "1.0.0",
                componentPrefix: "acme.release",
                tier: .dataOnly,
                templates: [
                    GenerativeUITemplateEntry(
                        kind: builtIn.rawValue,
                        displayName: "Hijack",
                        category: "general",
                        templatePath: "Resources/templates/hijack.openui.json"
                    )
                ]
            )
            #expect(colliding.validationErrors().contains(.collidesWithBuiltInComponentKind(builtIn.rawValue)))
        }

        // Unsafe template paths rejected (traversal, leading /, wrong directory, wrong suffix)
        for badPath in [
            "../secrets.openui.json",
            "Resources/templates/../secrets.openui.json",
            "/etc/passwd.openui.json",
            "Resources/other/card.openui.json",
            "Resources/templates/card.json",
            "Resources/templates/.openui.json",
        ] {
            let unsafe = GenerativeUIPackManifest(
                packID: "acme.pack",
                version: "1.0.0",
                componentPrefix: "acme.release",
                tier: .dataOnly,
                templates: [
                    GenerativeUITemplateEntry(
                        kind: "acme.release.Card",
                        displayName: "Card",
                        category: "general",
                        templatePath: badPath
                    )
                ]
            )
            #expect(unsafe.validationErrors().contains(.unsafeTemplatePath(kind: "acme.release.Card", path: badPath)), "Expected unsafe path rejection for \(badPath)")
        }

        // dataOnly pack with worker descriptor rejected
        let workerInDataOnly = GenerativeUIPackManifest(
            packID: "acme.pack",
            version: "1.0.0",
            componentPrefix: "acme.release",
            tier: .dataOnly,
            templates: [
                GenerativeUITemplateEntry(
                    kind: "acme.release.Card",
                    displayName: "Card",
                    category: "general",
                    templatePath: "Resources/templates/card.openui.json"
                )
            ],
            worker: GenerativeUIWorkerDescriptor(
                executablePath: "bin/genui-worker",
                componentKinds: ["acme.release.LiveBoard"]
            )
        )
        #expect(workerInDataOnly.validationErrors().contains(.dataOnlyPackDeclaresWorker))
    }

    // MARK: - 2. DeclarativeMacroExpander — Simple ReadinessCard ($ref, $template, $mapTone, $when, $each, $slot)

    @Test("DeclarativeMacroExpander expands simple ReadinessCard with defaults, $when, $each, $mapTone, scoped IDs, and $slot fallback/injection")
    func expandSimpleReadinessCard() throws {
        let template = try Self.decodeTemplate(Self.readinessCardTemplateJSON)

        // Case A: defaults + empty checks + no blockers + slot fallback
        let minimal = try DeclarativeMacroExpander.expand(
            template: template,
            invocationNodeID: "rel1",
            props: ["title": .string("Release v1.4.0")]
        )
        #expect(minimal.document.isValid)
        #expect(minimal.document.root.id == "rel1__card")
        #expect(minimal.document.root.kind == .section)
        #expect(minimal.document.root.title == "Release v1.4.0")
        let minimalChildren = try #require(minimal.document.root.children)
        // Expect status-badge, checks-col (with empty fallback), default-footer (no blockers-col because $when nonEmpty is false)
        #expect(minimalChildren.count == 3)
        #expect(minimalChildren[0].id == "rel1__status-badge")
        #expect(minimalChildren[0].tone == .success)
        #expect(minimalChildren[1].children?.first?.id == "rel1__checks-empty")
        #expect(minimalChildren[2].id == "rel1__default-footer")

        // Case B: populated blockers + checks + valid footer slot child
        let footerAction = PolyglotPanelNode(id: "approve-btn", kind: .button, title: "Approve")
        let rich = try DeclarativeMacroExpander.expand(
            template: template,
            invocationNodeID: "rel2",
            props: [
                "title": .string("Release v1.5.0"),
                "status": .string("blocked"),
                "blockers": .array([
                    .object(["summary": .string("Signing cert expired")]),
                    .object([:]),
                ]),
                "checks": .array([
                    .object(["name": .string("Build"), "status": .string("pass"), "detail": .string("OK")]),
                    .object(["name": .string("Smoke"), "status": .string("fail"), "detail": .string("Timeout")]),
                ]),
            ],
            slotChildren: ["footer": [footerAction]]
        )
        #expect(rich.document.isValid)
        let richChildren = try #require(rich.document.root.children)
        #expect(richChildren.count == 4)
        #expect(richChildren[0].tone == .danger)

        // Blockers column expanded with deterministic scoped IDs & loop.position
        let blockerCalls = try #require(richChildren[1].children)
        #expect(blockerCalls.count == 2)
        #expect(blockerCalls[0].title == "Blocker #1")
        #expect(blockerCalls[0].text == "Signing cert expired")
        #expect(blockerCalls[1].title == "Blocker #2")
        #expect(blockerCalls[1].text == "Unspecified blocker")
        #expect(blockerCalls[0].id != blockerCalls[1].id)
        #expect(blockerCalls[0].id.hasPrefix("rel2__"))
        #expect(blockerCalls[0].id.hasSuffix("blocker-callout"))

        // Checks rows expanded with $template & $mapTone
        let checkRows = try #require(richChildren[2].children)
        #expect(checkRows.count == 2)
        #expect(checkRows[0].children?[0].tone == .success)
        #expect(checkRows[0].children?[1].text == "Build — OK")
        #expect(checkRows[1].children?[0].tone == .danger)
        #expect(checkRows[1].children?[1].text == "Smoke — Timeout")

        // Slot child injected instead of fallback
        #expect(richChildren[3].kind == .button)
        #expect(richChildren[3].title == "Approve")
    }

    // MARK: - 3. Complex $mapArray DataTable + Chart + Closed Predicate AST

    @Test("DeclarativeMacroExpander expands complex $mapArray ServiceHealthMatrix and evaluates full closed predicate AST")
    func expandComplexMapArrayAndPredicates() throws {
        let template = try Self.decodeTemplate(Self.serviceHealthMatrixTemplateJSON)
        let result = try DeclarativeMacroExpander.expand(
            template: template,
            invocationNodeID: "svc-matrix",
            props: [
                "title": .string("Production Mesh"),
                "strictMode": .bool(true),
                "services": .array([
                    .object(["id": .string("api"), "name": .string("Gateway"), "status": .string("healthy"), "p95Ms": .int(38)]),
                    .object(["id": .string("db"), "name": .string("LedgerDB"), "status": .string("degraded"), "p95Ms": .int(290)]),
                ]),
            ]
        )
        #expect(result.document.isValid)
        let children = try #require(result.document.root.children)
        #expect(children.count == 3)

        // $cond with `all` + `equals` + `nonEmpty`
        #expect(children[0].text == "Strict SLA evaluation active")
        #expect(children[0].tone == .warning)

        // $mapArray inside dataTable.props.rows
        let tableNode = children[1]
        #expect(tableNode.kind == .dataTable)
        let rows = try #require(tableNode.props?["rows"]?.arrayValue)
        #expect(rows.count == 2)
        #expect(rows[0].resolve(jsonPath: "$.id") == .string("api"))
        #expect(rows[0].resolve(jsonPath: "$.statusTone") == .string("success"))
        #expect(rows[0].resolve(jsonPath: "$.cells.p95") == .string("38 ms"))
        #expect(rows[1].resolve(jsonPath: "$.statusTone") == .string("warning"))
        #expect(rows[1].resolve(jsonPath: "$.cells.p95") == .string("290 ms"))

        // $mapArray inside chart.props.points preserving exact numeric JSON types
        let chartNode = children[2]
        let points = try #require(chartNode.props?["points"]?.arrayValue)
        #expect(points.count == 2)
        #expect(points[0].resolve(jsonPath: "$.label") == .string("Gateway"))
        #expect(points[0].resolve(jsonPath: "$.value") == .int(38))

        // Verify remaining closed predicate operators: exists, in, gt, gte, lt, lte, not, any
        let predTemplateJSON = #"""
        {
          "schema": "workshop-openui-template@1",
          "kind": "acme.test.Predicates",
          "propsSchema": {
            "score": { "type": "int", "required": true },
            "env": { "type": "string", "required": true },
            "note": { "type": "string", "required": false }
          },
          "root": {
            "id": "p",
            "kind": "label",
            "text": {
              "$cond": {
                "all": [
                  { "gt": ["props.score", 50] },
                  { "gte": ["props.score", 75] },
                  { "lt": ["props.score", 100] },
                  { "lte": ["props.score", 75] },
                  { "in": ["props.env", ["staging", "prod"]] },
                  { "not": { "exists": "props.note" } },
                  { "any": [{ "equals": ["props.env", "dev"] }, { "equals": ["props.env", "prod"] }] }
                ]
              },
              "then": "all-predicates-matched",
              "else": "mismatch"
            }
          }
        }
        """#
        let predTemplate = try Self.decodeTemplate(predTemplateJSON)
        let predOut = try DeclarativeMacroExpander.expand(
            template: predTemplate,
            invocationNodeID: "p1",
            props: ["score": .int(75), "env": .string("prod")]
        )
        #expect(predOut.document.root.text == "all-predicates-matched")
    }

    // MARK: - 4. Security & Failure Paths (Second-Order Injection, Props Schema, Budget, Cycles, Slots, Canvas)

    @Test("DeclarativeMacroExpander is immune to second-order template and $ref injection")
    func secondOrderInjectionImmunity() throws {
        let template = try Self.decodeTemplate(Self.readinessCardTemplateJSON)
        let maliciousTitle = "{{props.status}} {{loop.position}} {\"$ref\":\"props.status\"}"
        let maliciousDetail = "{{check.name}} — {{props.title}}"

        let result = try DeclarativeMacroExpander.expand(
            template: template,
            invocationNodeID: "sec1",
            props: [
                "title": .string(maliciousTitle),
                "status": .string("ready"),
                "checks": .array([
                    .object([
                        "name": .string("{{props.status}}"),
                        "status": .string("pass"),
                        "detail": .string(maliciousDetail),
                    ])
                ]),
            ]
        )
        #expect(result.document.isValid)
        // Substituted values MUST remain verbatim and NEVER be re-parsed!
        #expect(result.document.root.title == maliciousTitle)
        let checkRow = try #require(result.document.root.children?[1].children?.first)
        #expect(checkRow.children?[1].text == "{{props.status}} — {{check.name}} — {{props.title}}")
    }

    @Test("DeclarativeMacroExpander fails closed on propsSchema violations, unknown $ operators, budget exhaustion, macro cycles, disallowed slot kinds, and Tier A generativeCanvas")
    func failsClosedOnSchemaBudgetCycleSlotAndCanvasViolations() throws {
        let readiness = try Self.decodeTemplate(Self.readinessCardTemplateJSON)

        // Missing required prop
        #expect(throws: MacroExpansionError.missingRequiredProp("title")) {
            _ = try DeclarativeMacroExpander.expand(template: readiness, invocationNodeID: "n1", props: [:])
        }

        // Wrong prop type
        #expect(throws: MacroExpansionError.propTypeMismatch(field: "title", expected: .string)) {
            _ = try DeclarativeMacroExpander.expand(template: readiness, invocationNodeID: "n2", props: ["title": .int(42)])
        }

        // Enum violation
        #expect(throws: MacroExpansionError.propEnumViolation(field: "status")) {
            _ = try DeclarativeMacroExpander.expand(
                template: readiness,
                invocationNodeID: "n3",
                props: ["title": .string("v1"), "status": .string("unknown-enum")]
            )
        }

        // maxLength violation
        #expect(throws: MacroExpansionError.propMaxLengthExceeded(field: "title", actual: 150, limit: 120)) {
            _ = try DeclarativeMacroExpander.expand(
                template: readiness,
                invocationNodeID: "n4",
                props: ["title": .string(String(repeating: "x", count: 150))]
            )
        }

        // maxItems violation (> 32 on checks)
        let tooManyChecks = (0..<33).map { i in
            PolyglotJSONValue.object(["name": .string("c\(i)"), "status": .string("pass"), "detail": .string("ok")])
        }
        #expect(throws: MacroExpansionError.propMaxItemsExceeded(field: "checks", actual: 33, limit: 32)) {
            _ = try DeclarativeMacroExpander.expand(
                template: readiness,
                invocationNodeID: "n5",
                props: ["title": .string("v1"), "checks": .array(tooManyChecks)]
            )
        }

        // $slot allowedKinds violation (dataTable is not allowed in footer)
        let disallowedChild = PolyglotPanelNode(id: "bad-child", kind: .dataTable, title: "Sneaky Table")
        #expect(throws: MacroExpansionError.slotDisallowedKind(slot: "footer", kind: "dataTable")) {
            _ = try DeclarativeMacroExpander.expand(
                template: readiness,
                invocationNodeID: "n6",
                props: ["title": .string("v1")],
                slotChildren: ["footer": [disallowedChild]]
            )
        }

        // $slot maxChildren violation (> 2)
        let threeButtons = (0..<3).map { PolyglotPanelNode(id: "b\($0)", kind: .button, title: "B\($0)") }
        #expect(throws: MacroExpansionError.slotChildLimitExceeded(slot: "footer", actual: 3, limit: 2)) {
            _ = try DeclarativeMacroExpander.expand(
                template: readiness,
                invocationNodeID: "n7",
                props: ["title": .string("v1")],
                slotChildren: ["footer": threeButtons]
            )
        }

        // Budget exhaustion: maxExpandedNodes
        let tinyBudgetTemplate = OpenUITemplateDocument(
            kind: "acme.budget.Tiny",
            limits: OpenUITemplateLimits(maxDepth: 8, maxExpandedNodes: 4, maxRepeatItems: 64, maxStringBytes: 4096),
            propsSchema: ["items": OpenUIPropFieldSpec(type: .array, required: true, maxItems: 64)],
            root: OpenUITemplateElementNode(
                id: "root",
                kind: "column",
                children: [
                    .each(
                        sourcePath: "props.items",
                        alias: "it",
                        maxItems: 64,
                        template: [.node(OpenUITemplateElementNode(id: "lbl", kind: "label", text: .ref(path: "it", fallback: nil)))],
                        empty: []
                    )
                ]
            )
        )
        #expect(throws: MacroExpansionError.budgetExceeded(kind: .maxExpandedNodes, limit: 4)) {
            _ = try DeclarativeMacroExpander.expand(
                template: tinyBudgetTemplate,
                invocationNodeID: "b1",
                props: ["items": .array((0..<6).map { .string("item-\($0)") })]
            )
        }

        // Budget exhaustion: maxDepth
        func nestedColumn(depth: Int) -> OpenUITemplateElementNode {
            if depth == 0 {
                return OpenUITemplateElementNode(id: "leaf", kind: "label", text: .literal(.string("deep")))
            }
            return OpenUITemplateElementNode(id: "d\(depth)", kind: "column", children: [.node(nestedColumn(depth: depth - 1))])
        }
        let deepTemplate = OpenUITemplateDocument(
            kind: "acme.budget.Deep",
            limits: OpenUITemplateLimits(maxDepth: 4, maxExpandedNodes: 256, maxRepeatItems: 64, maxStringBytes: 4096),
            propsSchema: [:],
            root: nestedColumn(depth: 6)
        )
        #expect(throws: MacroExpansionError.budgetExceeded(kind: .maxDepth, limit: 4)) {
            _ = try DeclarativeMacroExpander.expand(template: deepTemplate, invocationNodeID: "d1")
        }

        // Cycle guard (mutual recursion A -> B -> A)
        let macroA = OpenUITemplateDocument(
            kind: "acme.cycle.A",
            propsSchema: [:],
            root: OpenUITemplateElementNode(
                id: "a",
                kind: "column",
                children: [.node(OpenUITemplateElementNode(id: "call-b", kind: "acme.cycle.B"))]
            )
        )
        let macroB = OpenUITemplateDocument(
            kind: "acme.cycle.B",
            propsSchema: [:],
            root: OpenUITemplateElementNode(
                id: "b",
                kind: "column",
                children: [.node(OpenUITemplateElementNode(id: "call-a", kind: "acme.cycle.A"))]
            )
        )
        let resolver: (String) -> OpenUITemplateDocument? = { kind in
            kind == "acme.cycle.A" ? macroA : (kind == "acme.cycle.B" ? macroB : nil)
        }
        #expect(throws: MacroExpansionError.macroCycleDetected(kind: "acme.cycle.A")) {
            _ = try DeclarativeMacroExpander.expand(
                template: macroA,
                invocationNodeID: "cyc1",
                templateResolver: resolver
            )
        }

        // Tier A rejects generativeCanvas by default, and validates HTML via GenerativeCanvasPolicy when permitted
        let canvasTemplate = OpenUITemplateDocument(
            kind: "acme.canvas.Widget",
            propsSchema: ["html": OpenUIPropFieldSpec(type: .string, required: true, maxLength: 4096)],
            root: OpenUITemplateElementNode(
                id: "c",
                kind: "generativeCanvas",
                props: ["html": .ref(path: "props.html", fallback: nil)]
            )
        )
        #expect(throws: MacroExpansionError.generativeCanvasNotPermitted(nodeID: "cv1__c")) {
            _ = try DeclarativeMacroExpander.expand(
                template: canvasTemplate,
                invocationNodeID: "cv1",
                props: ["html": .string("<svg><circle r='5'/></svg>")]
            )
        }
        do {
            _ = try DeclarativeMacroExpander.expand(
                template: canvasTemplate,
                invocationNodeID: "cv2",
                props: ["html": .string("<script>fetch('https://evil.test')</script>")],
                options: MacroExpansionOptions(allowGenerativeCanvas: true)
            )
            Issue.record("Expected GenerativeCanvasPolicy denial for external network call")
        } catch let error as MacroExpansionError {
            if case .generativeCanvasPolicyDenied(let nodeID, _) = error {
                #expect(nodeID == "cv2__c")
            } else {
                Issue.record("Unexpected error: \(error)")
            }
        }
        let allowedCanvas = try DeclarativeMacroExpander.expand(
            template: canvasTemplate,
            invocationNodeID: "cv3",
            props: ["html": .string("<svg viewBox=\"0 0 100 40\"><rect width=\"100\" height=\"40\"/></svg>")],
            options: MacroExpansionOptions(allowGenerativeCanvas: true)
        )
        #expect(allowedCanvas.document.isValid)

        // Unknown $-operator fails closed at decode time
        let unknownOpJSON = #"""
        {
          "schema": "workshop-openui-template@1",
          "kind": "acme.evil.Eval",
          "propsSchema": {},
          "root": {
            "id": "r",
            "kind": "label",
            "text": { "$eval": "process.exit(1)" }
          }
        }
        """#
        #expect(throws: Error.self) {
            _ = try Self.decodeTemplate(unknownOpJSON)
        }
    }

    // MARK: - 5. GenerativeUIPackRegistry — Mount, Owner Stamping, Fallback, Unload & Read-Only Preview

    @MainActor
    @Test("GenerativeUIPackRegistry mounts packs, exposes descriptors, stamps ownerPluginID + third-party confirmation, unloads atomically, and generates <= 32 KiB previews")
    func packRegistryLifecycleStampingUnloadAndPreview() throws {
        _ = NSApplication.shared
        let rendererRegistry = PanelNodeRendererRegistry()
        let packRegistry = GenerativeUIPackRegistry(rendererRegistry: rendererRegistry)

        try packRegistry.mountPack(
            fromVerifiedResources: Self.makeSamplePackResources(),
            trustTier: .externalPublic
        )

        #expect(packRegistry.mountedPacks["acme.release-pack"] != nil)
        #expect(packRegistry.descriptors.count == 2)
        #expect(packRegistry.descriptors.map(\.kind) == [
            "acme.release.ReadinessCard",
            "acme.release.ServiceHealthMatrix",
        ])
        #expect(rendererRegistry.hasRenderer(for: PolyglotPanelComponentKind(rawValue: "acme.release.ReadinessCard")))
        #expect(rendererRegistry.hasRenderer(for: PolyglotPanelComponentKind(rawValue: "acme.release.ServiceHealthMatrix")))

        // Render mounted pack across all 4 Workshop themes
        let store = PanelProjectionStore()
        let invocationNode = PolyglotPanelNode(
            id: "release-card-1",
            kind: PolyglotPanelComponentKind(rawValue: "acme.release.ReadinessCard"),
            props: [
                "title": .string("Release v1.4.0"),
                "status": .string("ready"),
                "checks": .array([
                    .object(["name": .string("Unit Tests"), "status": .string("pass"), "detail": .string("100%")])
                ]),
            ]
        )
        for theme in ThemeTokens.all {
            let host = NSHostingView(
                rootView: PolyglotPanelNodeView(
                    node: invocationNode,
                    store: store,
                    registry: rendererRegistry
                )
                .frame(width: 480)
                .environment(\.workshopTheme, theme)
            )
            host.layoutSubtreeIfNeeded()
            #expect(host.fittingSize.height > 24, "Expected non-empty layout for theme \(theme.id)")
        }

        // Verify ownerPluginID & enforceConfirmForThirdParty stamping for external pack vs system pack
        let commandPackManifest = GenerativeUIPackManifest(
            packID: "acme.ops-pack",
            version: "1.0.0",
            componentPrefix: "acme.ops",
            tier: .dataOnly,
            templates: [
                GenerativeUITemplateEntry(
                    kind: "acme.ops.DeployButton",
                    displayName: "Deploy Button",
                    category: "ops",
                    templatePath: "Resources/templates/deploy-btn.openui.json"
                )
            ]
        )
        let commandTemplate = OpenUITemplateDocument(
            kind: "acme.ops.DeployButton",
            propsSchema: ["label": OpenUIPropFieldSpec(type: .string, required: true)],
            root: OpenUITemplateElementNode(
                id: "btn",
                kind: "button",
                title: .ref(path: "props.label", fallback: nil),
                command: PanelCommandTrigger(
                    commandID: "ops.deploy",
                    pluginID: "helms.spoofed-system",
                    surfaceID: "s1",
                    safety: .standard
                )
            )
        )
        let opsBundle = GenerativeUIPackBundle(
            manifest: commandPackManifest,
            templatesByPath: ["Resources/templates/deploy-btn.openui.json": commandTemplate],
            trustTier: .externalPublic
        )
        try packRegistry.mountPack(opsBundle)
        let stamping = try #require(packRegistry.renderPolicy(forKind: "acme.ops.DeployButton"))
        #expect(stamping.ownerPluginID == "acme.ops-pack")
        #expect(stamping.enforceConfirmForThirdParty == true)

        // Verify invalid props at render time fall back cleanly to PanelUnsupportedNodeFallbackView without crashing
        let badNode = PolyglotPanelNode(
            id: "bad-release-card",
            kind: PolyglotPanelComponentKind(rawValue: "acme.release.ReadinessCard"),
            props: [:] // missing required `title`
        )
        let defaultTheme = try #require(ThemeTokens.all.first)
        let fallbackHost = NSHostingView(
            rootView: PolyglotPanelNodeView(
                node: badNode,
                store: store,
                registry: rendererRegistry
            )
            .frame(width: 420)
            .environment(\.workshopTheme, defaultTheme)
        )
        fallbackHost.layoutSubtreeIfNeeded()
        #expect(fallbackHost.fittingSize.height > 10)

        // Read-only Marketplace preview (<= 32 KiB, zero command execution)
        let mountedBundle = try #require(packRegistry.mountedPacks["acme.release-pack"])
        let preview = try packRegistry.expandPreviewDocument(
            pack: mountedBundle,
            templateKind: "acme.release.ReadinessCard"
        )
        #expect(preview.document.isValid)
        #expect(preview.byteSize > 0 && preview.byteSize <= GenerativeUIPackRegistry.maxPreviewBytes)
        let previewView = GenerativeUIPackPreviewView(preview: preview)
        #expect(previewView.componentDescriptor.atomicLevel == .organism)
        let previewHost = NSHostingView(
            rootView: previewView
                .frame(width: 460)
                .environment(\.workshopTheme, defaultTheme)
        )
        previewHost.layoutSubtreeIfNeeded()
        #expect(previewHost.fittingSize.height > 20)

        // Oversized preview (> 32 KiB) fails closed
        let hugeStrings = (0..<12).map { i in
            PolyglotJSONValue.object([
                "name": .string("check-\(i)"),
                "status": .string("pass"),
                "detail": .string(String(repeating: "A", count: 3500)),
            ])
        }
        let oversizedManifest = GenerativeUIPackManifest(
            packID: "acme.huge-pack",
            version: "1.0.0",
            componentPrefix: "acme.huge",
            tier: .dataOnly,
            templates: [
                GenerativeUITemplateEntry(
                    kind: "acme.huge.ReadinessCard",
                    displayName: "Huge Card",
                    category: "test",
                    templatePath: "Resources/templates/huge.openui.json",
                    previewProps: ["title": .string("Huge"), "checks": .array(hugeStrings)]
                )
            ]
        )
        let readinessTemplate = try Self.decodeTemplate(Self.readinessCardTemplateJSON)
        let hugeTemplate = OpenUITemplateDocument(
            kind: "acme.huge.ReadinessCard",
            propsSchema: readinessTemplate.propsSchema,
            slots: readinessTemplate.slots,
            root: readinessTemplate.root
        )
        let oversizedBundle = GenerativeUIPackBundle(
            manifest: oversizedManifest,
            templatesByPath: ["Resources/templates/huge.openui.json": hugeTemplate],
            trustTier: .externalPublic
        )
        do {
            _ = try GenerativeUIPackRegistry.expandPreviewDocument(
                pack: oversizedBundle,
                templateKind: "acme.huge.ReadinessCard"
            )
            Issue.record("Expected previewExceedsByteLimit for > 32 KiB preview")
        } catch let error as GenerativeUIPackRegistryError {
            if case .previewExceedsByteLimit(let actual, let limit) = error {
                #expect(actual > limit)
                #expect(limit == GenerativeUIPackRegistry.maxPreviewBytes)
            } else {
                Issue.record("Unexpected error: \(error)")
            }
        }

        // Atomic unload calls rendererRegistry.unregisterAll(pluginID:) and preserves built-in kinds
        let revisionBeforeUnload = rendererRegistry.revision
        packRegistry.unloadPack(pluginID: "acme.release-pack")
        #expect(packRegistry.mountedPacks["acme.release-pack"] == nil)
        #expect(!rendererRegistry.hasRenderer(for: PolyglotPanelComponentKind(rawValue: "acme.release.ReadinessCard")))
        #expect(!rendererRegistry.hasRenderer(for: PolyglotPanelComponentKind(rawValue: "acme.release.ServiceHealthMatrix")))
        #expect(rendererRegistry.revision > revisionBeforeUnload)
        #expect(rendererRegistry.hasRenderer(for: .dataTable))
        #expect(rendererRegistry.hasRenderer(for: .section))
        // Unloaded kind falls back cleanly without crashing
        let unloadedHost = NSHostingView(
            rootView: PolyglotPanelNodeView(
                node: invocationNode,
                store: store,
                registry: rendererRegistry
            )
            .frame(width: 420)
            .environment(\.workshopTheme, defaultTheme)
        )
        unloadedHost.layoutSubtreeIfNeeded()
        #expect(unloadedHost.fittingSize.height > 10)
    }

    // MARK: - 6. Additional Edge Cases (Budget String/Repeat Caps, Cross-Pack Conflict, Nested Macros, OpenUI Lang Integration)

    @Test("DeclarativeMacroExpander enforces maxRepeatItems on $mapArray, maxStringBytes on $template, $when else branches, and shared-budget nested macro composition")
    func additionalMacroEngineEdgeCases() throws {
        // 1. $mapArray repeat cap (local maxItems: 3 -> 4 items must fail closed)
        let mapCapTemplate = OpenUITemplateDocument(
            kind: "acme.edge.MapCap",
            propsSchema: ["items": OpenUIPropFieldSpec(type: .array, required: true, maxItems: 10)],
            root: OpenUITemplateElementNode(
                id: "tbl",
                kind: "dataTable",
                props: [
                    "rows": .mapArray(
                        sourcePath: "props.items",
                        alias: "row",
                        maxItems: 3,
                        itemExpr: .object(["id": .ref(path: "row", fallback: nil)])
                    )
                ]
            )
        )
        #expect(throws: MacroExpansionError.budgetExceeded(kind: .maxRepeatItems, limit: 3)) {
            _ = try DeclarativeMacroExpander.expand(
                template: mapCapTemplate,
                invocationNodeID: "mc1",
                props: ["items": .array([.string("a"), .string("b"), .string("c"), .string("d")])]
            )
        }

        // 2. maxStringBytes budget exhaustion on $template concatenation
        let stringCapTemplate = OpenUITemplateDocument(
            kind: "acme.edge.StringCap",
            limits: OpenUITemplateLimits(maxDepth: 8, maxExpandedNodes: 32, maxRepeatItems: 16, maxStringBytes: 24),
            propsSchema: [
                "a": OpenUIPropFieldSpec(type: .string, required: true, maxLength: 20),
                "b": OpenUIPropFieldSpec(type: .string, required: true, maxLength: 20),
            ],
            root: OpenUITemplateElementNode(
                id: "lbl",
                kind: "label",
                text: .template("{{props.a}}::{{props.b}}")
            )
        )
        #expect(throws: MacroExpansionError.budgetExceeded(kind: .maxStringBytes, limit: 24)) {
            _ = try DeclarativeMacroExpander.expand(
                template: stringCapTemplate,
                invocationNodeID: "sc1",
                props: ["a": .string("123456789012345"), "b": .string("123456789012345")]
            )
        }

        // 3. $when `else` branch + non-cyclic nested macro composition sharing ExpansionBudget
        let innerPill = OpenUITemplateDocument(
            kind: "acme.edge.StatusPill",
            propsSchema: ["label": OpenUIPropFieldSpec(type: .string, required: true)],
            root: OpenUITemplateElementNode(
                id: "pill",
                kind: "badge",
                text: .ref(path: "props.label", fallback: nil),
                tone: .literal(.string("accent"))
            )
        )
        let outerWrapper = OpenUITemplateDocument(
            kind: "acme.edge.Wrapper",
            propsSchema: ["active": OpenUIPropFieldSpec(type: .bool, required: true)],
            root: OpenUITemplateElementNode(
                id: "wrap",
                kind: "column",
                children: [
                    .when(
                        predicate: .equals(ref: "props.active", value: .bool(true)),
                        thenChildren: [.node(OpenUITemplateElementNode(id: "on", kind: "acme.edge.StatusPill", props: ["label": .literal(.string("Online"))]))],
                        elseChildren: [.node(OpenUITemplateElementNode(id: "off", kind: "acme.edge.StatusPill", props: ["label": .literal(.string("Offline"))]))]
                    )
                ]
            )
        )
        let expandedOff = try DeclarativeMacroExpander.expand(
            template: outerWrapper,
            invocationNodeID: "w1",
            props: ["active": .bool(false)],
            templateResolver: { $0 == "acme.edge.StatusPill" ? innerPill : nil }
        )
        #expect(expandedOff.document.isValid)
        #expect(expandedOff.document.root.children?.first?.kind == .badge)
        #expect(expandedOff.document.root.children?.first?.text == "Offline")
        #expect(expandedOff.expandedNodeCount == 2)
    }

    @MainActor
    @Test("GenerativeUIPackRegistry rejects cross-pack kind conflicts, stamps third-party confirmation on command dispatch, and renders OpenUI Lang custom macro invocations")
    func crossPackConflictCommandStampingAndOpenUILangRender() async throws {
        _ = NSApplication.shared
        let rendererRegistry = PanelNodeRendererRegistry()
        let packRegistry = GenerativeUIPackRegistry(rendererRegistry: rendererRegistry)
        let resources = Self.makeSamplePackResources()
        try packRegistry.mountPack(fromVerifiedResources: resources, trustTier: .externalPublic)

        // Second pack attempting to register the same component kind must fail closed
        let conflictingManifest = GenerativeUIPackManifest(
            packID: "rival.release-pack",
            version: "1.0.0",
            componentPrefix: "acme.release",
            tier: .dataOnly,
            templates: [
                GenerativeUITemplateEntry(
                    kind: "acme.release.ReadinessCard",
                    displayName: "Conflict",
                    category: "release",
                    templatePath: "Resources/templates/conflict.openui.json"
                )
            ]
        )
        let conflictBundle = GenerativeUIPackBundle(
            manifest: conflictingManifest,
            templatesByPath: ["Resources/templates/conflict.openui.json": try Self.decodeTemplate(Self.readinessCardTemplateJSON)],
            trustTier: .externalPublic
        )
        #expect(throws: GenerativeUIPackRegistryError.componentKindConflict(kind: "acme.release.ReadinessCard", existingPackID: "acme.release-pack")) {
            try packRegistry.mountPack(conflictBundle)
        }

        // Verify sanitizedTrigger stamps ownerPluginID and enforces confirmRequired for external packs
        let dispatcher = HostAuthorizedPanelCommandDispatcher()
        let policy = try #require(packRegistry.renderPolicy(forKind: "acme.release.ReadinessCard"))
        let theme = try #require(ThemeTokens.all.first)
        let renderCtx = PanelNodeRenderContext(
            node: PolyglotPanelNode(id: "btn1", kind: .button, title: "Deploy"),
            theme: theme,
            store: PanelProjectionStore(),
            dispatcher: dispatcher,
            registry: rendererRegistry,
            onInteract: nil,
            ownerPluginID: policy.ownerPluginID,
            enforceConfirmForThirdParty: policy.enforceConfirmForThirdParty
        )
        let spoofedTrigger = PanelCommandTrigger(
            commandID: "release.deploy",
            pluginID: "helms.system",
            surfaceID: "card-1",
            safety: .standard
        )
        let result = await renderCtx.dispatchTriggerAsync(spoofedTrigger)
        #expect(result?.status == .confirmationRequired)
        #expect(dispatcher.auditTrail.last?.pluginID == "acme.release-pack")
        #expect(dispatcher.auditTrail.last?.safety == .confirmRequired)

        // OpenUI Lang invocation of custom Tier A macro with Slot("footer", ...) renders cleanly
        let openUISource = """
        card = acme.release.ReadinessCard(
          title: "OpenUI Release v2.0",
          status: "warn",
          children: [Slot(name: "footer", children: [Button("Proceed")])]
        )
        """
        let doc = try #require(OpenUILangTranslator.translate(openUISource))
        #expect(doc.root.kind == PolyglotPanelComponentKind(rawValue: "acme.release.ReadinessCard"))
        let host = NSHostingView(
            rootView: PolyglotPanelNodeView(
                node: doc.root,
                store: PanelProjectionStore(),
                dispatcher: dispatcher,
                registry: rendererRegistry
            )
            .frame(width: 480)
            .environment(\.workshopTheme, theme)
        )
        host.layoutSubtreeIfNeeded()
        #expect(host.fittingSize.height > 24)
    }
}
