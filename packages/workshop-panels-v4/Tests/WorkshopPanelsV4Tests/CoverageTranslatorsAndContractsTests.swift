import AppKit
import Foundation
import Observation
import SwiftUI
import Testing
import UIBase
import WorkshopContracts
import WorkshopPanels
import WorkshopPanelsV4
import WorkshopTheme
import WorkshopUI

// MARK: - Helper Decoder for PolyglotJSONValue Unsupported Branch

private struct UnsupportedSingleValueDecoder: Decoder {
    var codingPath: [any CodingKey] { [] }
    var userInfo: [CodingUserInfoKey: Any] { [:] }

    func container<Key: CodingKey>(keyedBy type: Key.Type) throws -> KeyedDecodingContainer<Key> {
        throw DecodingError.dataCorrupted(.init(codingPath: codingPath, debugDescription: "not keyed"))
    }

    func unkeyedContainer() throws -> any UnkeyedDecodingContainer {
        throw DecodingError.dataCorrupted(.init(codingPath: codingPath, debugDescription: "not unkeyed"))
    }

    func singleValueContainer() throws -> any SingleValueDecodingContainer {
        UnsupportedSingleValueContainer()
    }
}

private struct UnsupportedSingleValueContainer: SingleValueDecodingContainer {
    var codingPath: [any CodingKey] { [] }

    func decodeNil() -> Bool { false }
    func decode(_ type: Bool.Type) throws -> Bool { throw mismatch(type) }
    func decode(_ type: String.Type) throws -> String { throw mismatch(type) }
    func decode(_ type: Double.Type) throws -> Double { throw mismatch(type) }
    func decode(_ type: Float.Type) throws -> Float { throw mismatch(type) }
    func decode(_ type: Int.Type) throws -> Int { throw mismatch(type) }
    func decode(_ type: Int8.Type) throws -> Int8 { throw mismatch(type) }
    func decode(_ type: Int16.Type) throws -> Int16 { throw mismatch(type) }
    func decode(_ type: Int32.Type) throws -> Int32 { throw mismatch(type) }
    func decode(_ type: Int64.Type) throws -> Int64 { throw mismatch(type) }
    func decode(_ type: UInt.Type) throws -> UInt { throw mismatch(type) }
    func decode(_ type: UInt8.Type) throws -> UInt8 { throw mismatch(type) }
    func decode(_ type: UInt16.Type) throws -> UInt16 { throw mismatch(type) }
    func decode(_ type: UInt32.Type) throws -> UInt32 { throw mismatch(type) }
    func decode(_ type: UInt64.Type) throws -> UInt64 { throw mismatch(type) }
    func decode<T: Decodable>(_ type: T.Type) throws -> T { throw mismatch(type) }

    private func mismatch(_ type: Any.Type) -> DecodingError {
        DecodingError.typeMismatch(type, .init(codingPath: codingPath, debugDescription: "unsupported"))
    }
}

// MARK: - Helper Wrapper for OpenUIGenerativeBlockView Parent Store Swap

@Observable
@MainActor
private final class SwappableParentStoreHolder {
    var parentStore: PanelProjectionStore?
    var source: String
    var format: String
    var isStreaming: Bool

    init(
        parentStore: PanelProjectionStore?,
        format: String,
        source: String,
        isStreaming: Bool = false
    ) {
        self.parentStore = parentStore
        self.format = format
        self.source = source
        self.isStreaming = isStreaming
    }
}

private struct SwappableGenerativeBlockHost: View {
    let holder: SwappableParentStoreHolder
    let blockID: String
    let ownerPluginID: String?

    var body: some View {
        OpenUIGenerativeBlockView(
            blockID: blockID,
            format: holder.format,
            source: holder.source,
            isStreaming: holder.isStreaming,
            parentStore: holder.parentStore,
            ownerPluginID: ownerPluginID
        )
    }
}

// MARK: - PolyglotPanelContract Coverage Suite

@Suite("Coverage — PolyglotPanelContract")
struct PolyglotPanelContractCoverageTests {
    @Test("PolyglotPanelContractID validates canonical, legacy, and unsupported versions")
    func contractIDValidation() {
        #expect(PolyglotPanelContractID.isSupported(PolyglotPanelContractID.canonical))
        #expect(PolyglotPanelContractID.isSupported(PolyglotPanelContractID.legacyAlias))
        #expect(PolyglotPanelContractID.isSupported("ade/panel@0.1"))
        #expect(PolyglotPanelContractID.isSupported("ade/panel@0.2"))
        #expect(PolyglotPanelContractID.isSupported("ade/panel@0.3"))
        #expect(!PolyglotPanelContractID.isSupported("unknown/panel@9.9"))
        #expect(PolyglotPanelContractID.isV4(PolyglotPanelContractID.canonical))
        #expect(!PolyglotPanelContractID.isV4("ade/panel@0.3"))
    }

    @Test("PolyglotJSONValue Codable, accessors, displayString, and jsonPath resolution cover all branches")
    func jsonValueAllBranches() throws {
        // Decode null and double explicitly via JSONDecoder
        let decodedNull = try JSONDecoder().decode(PolyglotJSONValue.self, from: Data("null".utf8))
        #expect(decodedNull == .null)
        #expect(decodedNull.displayString == "")
        #expect(decodedNull.stringValue == nil)
        #expect(decodedNull.intValue == nil)
        #expect(decodedNull.doubleValue == nil)
        #expect(decodedNull.boolValue == nil)
        #expect(decodedNull.arrayValue == nil)
        #expect(decodedNull.objectValue == nil)

        let decodedDouble = try JSONDecoder().decode(PolyglotJSONValue.self, from: Data("3.5".utf8))
        #expect(decodedDouble == .double(3.5))
        #expect(decodedDouble.intValue == 3)
        #expect(decodedDouble.doubleValue == 3.5)
        #expect(decodedDouble.displayString == "3.5")
        #expect(decodedDouble.boolValue == nil)
        #expect(decodedDouble.arrayValue == nil)

        // Unsupported single value throws dataCorrupted
        #expect(throws: DecodingError.self) {
            _ = try PolyglotJSONValue(from: UnsupportedSingleValueDecoder())
        }

        // Round-trip every case
        let composite: PolyglotJSONValue = .object([
            "s": .string("hello"),
            "i": .int(7),
            "d": .double(2.25),
            "bt": .bool(true),
            "bf": .bool(false),
            "n": .null,
            "a": .array([.string("zero"), .int(1), .object(["leaf": .string("ok")])]),
        ])
        let encoded = try JSONEncoder().encode(composite)
        let roundTripped = try JSONDecoder().decode(PolyglotJSONValue.self, from: encoded)
        #expect(roundTripped == composite)

        #expect(PolyglotJSONValue.int(7).doubleValue == 7.0)
        #expect(PolyglotJSONValue.bool(true).displayString == "true")
        #expect(PolyglotJSONValue.bool(false).displayString == "false")
        #expect(PolyglotJSONValue.array([.int(1)]).displayString == "1 items")
        #expect(composite.displayString == "7 fields")

        // resolve(jsonPath:) covering $, invalid prefix, object hit/miss, array valid/invalid/OOB, and primitive default
        #expect(composite.resolve(jsonPath: "$") == composite)
        #expect(composite.resolve(jsonPath: "invalid.path") == nil)
        #expect(composite.resolve(jsonPath: "$.missing") == nil)
        #expect(composite.resolve(jsonPath: "$.a.0") == .string("zero"))
        #expect(composite.resolve(jsonPath: "$.a.2.leaf") == .string("ok"))
        #expect(composite.resolve(jsonPath: "$.a.-1") == nil)
        #expect(composite.resolve(jsonPath: "$.a.99") == nil)
        #expect(composite.resolve(jsonPath: "$.a.notAnInt") == nil)
        #expect(composite.resolve(jsonPath: "$.s.child") == nil)
    }

    @Test("PolyglotTone, alignments, trends, log levels, diff models, and Codable envelopes cover all branches")
    func tonesDiffLinesAndModels() throws {
        // PolyglotTone aliases, colors, tagTones
        let aliases: [(String, PolyglotTone?)] = [
            ("primary", .primary), ("secondary", .secondary), ("accent", .accent),
            ("success", .success), ("warning", .warning), ("danger", .danger), ("neutral", .neutral),
            ("ok", .success), ("green", .success), ("pass", .success), ("passed", .success), ("healthy", .success),
            ("warn", .warning), ("amber", .warning), ("yellow", .warning), ("caution", .warning),
            ("info", .accent), ("blue", .accent), ("running", .accent), ("active", .accent),
            ("error", .danger), ("fail", .danger), ("failed", .danger), ("red", .danger), ("critical", .danger),
            ("muted", .neutral), ("gray", .neutral), ("grey", .neutral), ("subtle", .neutral), ("default", .neutral),
            ("unknown-tone", nil),
        ]
        for (raw, expected) in aliases {
            #expect(PolyglotTone.parse(raw) == expected)
        }
        let theme = ThemeTokens.helms
        for tone in PolyglotTone.allCases {
            _ = tone.color(in: theme)
            _ = tone.tagTone
        }

        // Alignments, trends, log levels
        #expect(PanelColumnAlignment.leading.horizontalAlignment == .leading)
        #expect(PanelColumnAlignment.center.horizontalAlignment == .center)
        #expect(PanelColumnAlignment.trailing.horizontalAlignment == .trailing)
        #expect(PanelMetricTrend.up.symbol == "arrow.up.right")
        #expect(PanelMetricTrend.down.symbol == "arrow.down.right")
        #expect(PanelMetricTrend.flat.symbol == "minus")
        for level in [PanelStreamLogLevel.debug, .info, .warn, .error] {
            _ = level.color(in: theme)
        }

        // PanelDiffLine encode + decode (with and without explicit id / line numbers)
        let explicitLine = PanelDiffLine(id: "line-1", kind: .context, oldLine: 10, newLine: 11, text: "let a = 1")
        let implicitLine = PanelDiffLine(kind: .added, text: "let b = 2")
        #expect(explicitLine.id == "line-1")
        #expect(implicitLine.id.hasPrefix("added-0-0-"))
        let encodedLine = try JSONEncoder().encode(explicitLine)
        let decodedLine = try JSONDecoder().decode(PanelDiffLine.self, from: encodedLine)
        #expect(decodedLine.kind == .context)
        #expect(decodedLine.oldLine == 10)
        #expect(decodedLine.newLine == 11)
        #expect(decodedLine.text == "let a = 1")

        let hunk = PanelDiffHunk(header: "@@ -1,1 +1,2 @@", lines: [explicitLine, implicitLine])
        #expect(hunk.id == "@@ -1,1 +1,2 @@")
        let diffVM = PanelDiffViewModel(title: "Diff", filePath: "File.swift", leftLabel: "Old", rightLabel: "New", hunks: [hunk])
        #expect(diffVM.filePath == "File.swift")

        let entry = PanelStreamLogEntry(seq: 5, timestamp: "12:00", level: .warn, text: "warned")
        #expect(entry.id == 5)
        let streamModel = PanelStreamLogModel(title: "Logs", runID: "run-1", followTail: false, maxVisibleLines: 500, entries: [entry])
        #expect(streamModel.maxVisibleLines == 200)

        let split = PanelSplitPaneModel(orientation: .vertical, mainMinWidth: 100)
        #expect(split.mainMinWidth == 240)

        // Node decodeProps nil & mismatch paths
        let emptyNode = PolyglotPanelNode(id: "n1", kind: .label)
        #expect(emptyNode.decodeProps(PanelMetricCardModel.self) == nil)
        let badPropsNode = PolyglotPanelNode(id: "n2", kind: .metricCard, props: ["unexpected": .int(1)])
        #expect(badPropsNode.decodeProps(PanelMetricCardModel.self) == nil)
    }

    @Test("PanelFormValidator covers explicit errors, default validation messages, and fallback values")
    func formValidatorAllBranches() {
        let fields: [PanelFormFieldSpec] = [
            PanelFormFieldSpec(id: "explicit", label: "Explicit", kind: .text, error: "Server rejected"),
            PanelFormFieldSpec(id: "blankErr", label: "BlankErr", kind: .text, value: "fallback", error: "   "),
            PanelFormFieldSpec(id: "code", label: "Code", kind: .text, validationPattern: "^[0-9]+$", validationMessage: nil),
            PanelFormFieldSpec(id: "emptyText", label: "Empty", kind: .text, required: true),
            PanelFormFieldSpec(id: "togDefaultTrue", label: "Tog1", kind: .toggle, boolValue: true, required: true),
            PanelFormFieldSpec(id: "togDefaultNil", label: "Tog2", kind: .toggle, boolValue: nil, required: true),
        ]
        let errors = PanelFormValidator.validate(
            fields: fields,
            textValues: ["code": "not-digits"],
            boolValues: [:]
        )
        #expect(errors["explicit"] == "Server rejected")
        #expect(errors["blankErr"] == nil)
        #expect(errors["code"] == "Code format is invalid.")
        #expect(errors["emptyText"] == "Empty is required.")
        #expect(errors["togDefaultTrue"] == nil)
        #expect(errors["togDefaultNil"] == "Tog2 must be enabled.")
    }

    @Test("PolyglotPanelDocument.validationErrors reports every structural error")
    func documentValidationAllErrorPaths() {
        let badTree = PolyglotPanelNode(
            id: "   ",
            kind: .column,
            children: [
                PolyglotPanelNode(id: "dup", kind: .label, text: "A"),
                PolyglotPanelNode(id: "dup", kind: .label, text: "B"),
                PolyglotPanelNode(
                    id: "form-1",
                    kind: .form,
                    props: [
                        "fields": .array([
                            .string("not-an-object"),
                            .object(["id": .string("f1"), "placeholder": .string(String(repeating: "a", count: 42))]),
                            .object(["id": .string("f1")]),
                        ]),
                    ]
                ),
                PolyglotPanelNode(
                    id: "table-1",
                    kind: .dataTable,
                    props: [
                        "columns": .array([
                            .string("not-an-object"),
                            .object(["id": .string("col1"), "title": .string("One")]),
                            .object(["id": .string("col1"), "title": .string("Two")]),
                        ]),
                    ]
                ),
            ]
        )
        let badDoc = PolyglotPanelDocument(
            contract: "unsupported/panel@9.9",
            panelID: "   ",
            revision: 0,
            root: badTree
        )
        let errs = badDoc.validationErrors
        #expect(!badDoc.isValid)
        #expect(errs.contains { $0.contains("Unsupported contract") })
        #expect(errs.contains { $0.contains("panelID must not be empty") })
        #expect(errs.contains { $0.contains("revision must be >= 1") })
        #expect(errs.contains { $0.contains("Node ID must not be empty") })
        #expect(errs.contains { $0.contains("Duplicate node ID: dup") })
        #expect(errs.contains { $0.contains("duplicate field ID: f1") })
        #expect(errs.contains { $0.contains("placeholder exceeds") })
        #expect(errs.contains { $0.contains("duplicate column ID: col1") })
    }
}

// MARK: - OpenUITranslators Coverage Suite

@Suite("Coverage — OpenUITranslators")
struct OpenUITranslatorsCoverageTests {

    // MARK: - Fence Extractor & Top-Level Translate Paths

    @Test("OpenUIFenceExtractor covers empty input, plain prose, non-UI code fences, and unclosed fences")
    func fenceExtractorAllPaths() {
        #expect(OpenUIFenceExtractor.extract(from: "").isEmpty)
        #expect(OpenUIFenceExtractor.extract(from: "Just plain text.") == [.markdown("Just plain text.")])

        let mixed = """
        Intro text
        ```swift
        let x = 1
        ```
        ```openui
        root = Label("Inside")
        ```
        ```canvas
        <div>streaming
        """
        let segments = OpenUIFenceExtractor.extract(from: mixed)
        #expect(segments.count == 3)
        if case .markdown(let md) = segments[0] {
            #expect(md.contains("let x = 1"))
        } else {
            Issue.record("Expected leading markdown segment")
        }
        #expect(segments[1] == .generativeUI(format: "openui", source: "root = Label(\"Inside\")", isClosed: true))
        #expect(segments[2] == .generativeUI(format: "canvas", source: "<div>streaming", isClosed: false))
    }

    @Test("OpenUILangTranslator handles direct JSON fast path, implicit roots, cycles, imbalances, and identifiers")
    func topLevelTranslateAndStatementEdgeCases() throws {
        // Direct PolyglotPanelDocument JSON fast path
        let rawDoc = PolyglotPanelDocument(
            panelID: "direct.json",
            title: "Direct Title",
            revision: 2,
            root: PolyglotPanelNode(id: "r1", kind: .label, text: "Hello JSON")
        )
        let jsonString = try String(decoding: JSONEncoder().encode(rawDoc), as: UTF8.self)
        let direct = try #require(OpenUILangTranslator.translate(jsonString))
        #expect(direct == rawDoc)

        // Single unreferenced symbol (no `root =`)
        let singleUnref = """
        child = Badge("One")
        parent = Stack([child])
        """
        let singleDoc = try #require(OpenUILangTranslator.translate(singleUnref))
        #expect(singleDoc.root.id == "parent")

        // Multiple unreferenced symbols (no `root =`) -> auto-wrapped in column
        let multiUnref = """
        _first-1 = Label('First single quoted')
        second_2 = Label("Second")
        """
        let multiDoc = try #require(OpenUILangTranslator.translate(multiUnref))
        #expect(multiDoc.root.kind == .column)
        #expect(multiDoc.root.children?.count == 2)

        // Cyclic statements without `root =` (all symbols referenced -> candidates = resolvedOrder)
        let cyclicNoRoot = """
        a = Stack([b])
        b = Stack([a])
        """
        let cyclicDoc = try #require(OpenUILangTranslator.translate(cyclicNoRoot))
        #expect(cyclicDoc.root.kind == .column)

        // Unrecoverable delimiter imbalances reset cleanly and allow following statements;
        // bare words hit splitAssignment nil; dangling identifier hits resolveSymbol nil;
        // Stack(unknownRef) hits parseNodeOrList empty return.
        let recoverySource = """
        )))
        ]]]
        }}}
        baretokenwithoutparens
        broken = nonexistentRef
        emptyList = Stack(unknownRef)
        ok = Label('Recovered')
        """
        let recovered = try #require(OpenUILangTranslator.translate(recoverySource))
        #expect(recovered.isValid)
        #expect(recovered.root.children?.contains { $0.id == "ok" } == true)

        // Unknown escape (\x) and trailing backslash inside quoted string via public parseBindingExpression
        #expect(OpenUILangTranslator.parseBindingExpression("\"\\x\\\"") == nil)
        #expect(OpenUILangTranslator.parseBindingExpression("'single'") == nil)
    }

    // MARK: - Layout Nodes

    @Test("OpenUILangTranslator covers all layout node argument forms and fallbacks")
    func layoutNodeVariants() throws {
        let source = """
        sEmpty = Stack()
        sNamed = Stack(children: [Label("A")])
        rPos = Row([Label("B")])
        rNamed = HStack(children: [Label("C")])
        rEmpty = Row()
        cArr = Card([Label("D")], title: "Named Card", tone: "success")
        cChild = Card(title: "Child Card", child: Label("E"))
        cEmpty = Card()
        slEmpty = Slot()
        slNamed = Slot(title: "Named Slot")
        kPos = KPIGrid("Grid Title", [MetricCard("M", "1")])
        kPosEmpty = KPIGrid("Grid Empty")
        kNamed = KPIGrid(title: "Named Grid", children: [MetricCard("M2", "2")])
        kEmpty = KPIGrid()
        tNamed = Tabs(tabs: [
          Tab("id-1_a.b", "Clean ID", [Label("X")]),
          Tab(label: "Quoted Body", content: 'Inline single quoted text'),
          Tab("Child Tab", child: Label("Y")),
          Tab()
        ], title: "All Tabs")
        tEmpty = Tabs()
        aEmpty = Accordion()
        aNamed = Accordion(title: "Named Acc", children: [Label("Z")], expanded: true)
        root = Stack([
          sEmpty, sNamed, rPos, rNamed, rEmpty,
          cArr, cChild, cEmpty, slEmpty, slNamed,
          kPos, kPosEmpty, kNamed, kEmpty,
          tNamed, tEmpty, aEmpty, aNamed
        ])
        """
        let doc = try #require(OpenUILangTranslator.translate(source, panelID: "layout.cov"))
        #expect(doc.isValid, "Errors: \(doc.validationErrors)")
        let kids = try #require(doc.root.children)
        #expect(kids.count == 18)

        let tabsNode = kids[14]
        #expect(tabsNode.title == "All Tabs")
        #expect(tabsNode.children?[0].id == "id-1_a.b")
        #expect(tabsNode.children?[1].children?.first?.text == "Inline single quoted text")
        #expect(tabsNode.children?[2].children?.first?.text == "Y")
        #expect(tabsNode.children?[3].children?.isEmpty == true)
    }

    // MARK: - Core Display Nodes

    @Test("OpenUILangTranslator covers all core display node argument forms and fallbacks")
    func coreDisplayNodeVariants() throws {
        let source = """
        mEmpty = MetricCard()
        mNamed = MetricCard(label: "CPU", value: "42%", fallback: "N/A", categoryTag: "ops", actionLabel: "Inspect", command: "ops.inspect", safety: "readOnly")
        mTitleBind = MetricCard(title: "Mem", value: "$state.mem", tag: "sys")
        coEmpty = Callout()
        coBind = Callout(title: "Alert", bind: "$state.alert", fallback: "Waiting", actionLabel: "Fix", command: "ops.fix")
        coPosBind = Callout("Notice", "$state.notice")
        chEmpty = Chart()
        chFull = Chart(
          title: "Metrics",
          points: [("P1", 10, "s1"), { "label": "P2", "value": 20 }, ("P3", "notanumber")],
          tone: "success",
          chartType: "line",
          xAxisLabel: "Time",
          yAxisLabel: "Count",
          height: 220,
          showLegend: true,
          unit: "ms",
          subtitle: "Live"
        )
        tlEmpty = Timeline()
        tlFull = Timeline(
          title: "History",
          items: [{ "title": "JSON Item" }, "Plain Event", ("Step", "Desc", "custom-tone")]
        )
        abEmpty = ActionBar()
        abFull = ActionBar(actions: [
          { "label": "JSON Reply", "onReply": "r1", "payload": { "k": 1 } },
          { "id": "a2", "label": "JSON Cmd", "command": "cmd.run", "primary": false },
          "Plain Action",
          (label: "Named Tuple", id: "t1", primary: true, command: "cmd.two", safety: "confirmRequired", summary: "Run two", arguments: { "x": 2 }),
          ("Positional Cmd", "cmd.three", { "y": 3 })
        ])
        lEmpty = Label()
        lNamed = Label("Body", title: "Heading", fallback: "FB", tone: "accent")
        lBind = Label(bind: "$state.lbl")
        bEmpty = Badge()
        bBind = Badge(bind: "$state.bdg", fallback: "FB", tone: "ok")
        btnEmpty = Button()
        btnPosCmd = Button("Run", "ops.run", tone: "danger", primary: true)
        btnReply = Button(label: "Send", reply: "send-it", summary: "Send payload", payload: { "a": true })
        btnTitle = Button(title: "Title Only")
        tgEmpty = Toggle()
        tgLabel = Toggle(label: "Flag", value: "notabool")
        tgTitleBind = Toggle(title: "Bound", bind: "$state.flag")
        slBindFB = StatusLight("success", "$state.health", fallback: "Online")
        slBindNoFB = StatusLight("warning", "$state.warn")
        slStatic = StatusLight("danger", "Offline", state: "err", tone: "danger")
        slOneArgBind = Light("$state.status")
        slNamedBind = Light(bind: "$state.named", label: "Named Light")
        slEmpty = Light()
        cvEmpty = Canvas()
        cvNamed = Canvas(title: "Viz", html: "<div>ok</div>", height: 180)
        root = Stack([
          mEmpty, mNamed, mTitleBind,
          coEmpty, coBind, coPosBind,
          chEmpty, chFull,
          tlEmpty, tlFull,
          abEmpty, abFull,
          lEmpty, lNamed, lBind,
          bEmpty, bBind,
          btnEmpty, btnPosCmd, btnReply, btnTitle,
          tgEmpty, tgLabel, tgTitleBind,
          slBindFB, slBindNoFB, slStatic, slOneArgBind, slNamedBind, slEmpty,
          cvEmpty, cvNamed
        ])
        """
        let doc = try #require(OpenUILangTranslator.translate(source, panelID: "core.cov"))
        #expect(doc.isValid, "Errors: \(doc.validationErrors)")
        let kids = try #require(doc.root.children)
        #expect(kids.count == 32)
        #expect(kids[1].props?["categoryTag"]?.stringValue == "ops")
        #expect(kids[1].props?["actionLabel"]?.stringValue == "Inspect")
        #expect(kids[1].command?.safety == .readOnly)
        #expect(kids[7].props?["xAxisLabel"]?.stringValue == "Time")
        #expect(kids[7].props?["yAxisLabel"]?.stringValue == "Count")
        #expect(kids[7].props?["height"]?.doubleValue == 220)
        #expect(kids[11].props?["actions"]?.arrayValue?.count == 5)
        #expect(kids[18].command?.commandID == "ops.run")
        #expect(kids[19].props?["replySummary"]?.stringValue == "Send payload")
        #expect(kids[26].props?["state"]?.stringValue == "err")
    }

    // MARK: - Interactive v0.4 Nodes

    @Test("OpenUILangTranslator covers all interactive v0.4 node argument forms and fallbacks")
    func interactiveV4NodeVariants() throws {
        let source = """
        dtPos = DataTable(
          [("c1", "Col 1"), ("c2"), { "title": "No ID" }, { }, "Col 123", "!!!"],
          [("v1", "v2"), { "COL 1": "mapped", "unknown": "u" }, "bad-row"],
          title: "Full Table",
          filter: "$state.query",
          selectedRowID: "row-0",
          sortColumnID: "c1",
          sortDirection: "asc",
          emptyTitle: "No rows",
          emptyMessage: "Nothing here"
        )
        dtPosNoRows = DataTable(["OnlyCol"])
        dtEmpty = DataTable()
        dtBound = DataTable(title: "Bound Table", bind: "$state.rows")
        spArr = SplitPane([Label("L1"), Label("R1")], title: "Split Array", collapsible: true)
        spNamed = SplitPane(children: [Label("L2"), Label("R2")], orientation: "vertical", secondaryWidth: 300)
        dfEmpty = DiffView()
        dfTitle = DiffView(title: "My Diff", filePath: "Sources/A.swift")
        fmFull = Form(
          [
            {
              "id": "dup",
              "label": "Dup",
              "placeholder": "123456789012345678901234567890123456789012345",
              "options": [{ "id": "o1" }, { "label": "L2" }, { }, 42]
            },
            { "id": "dup" },
            { },
            ("t1", "Tuple Toggle", "toggle"),
            ("t2", "Tuple Default"),
            "bad-field"
          ],
          title: "My Form",
          cancelLabel: "Dismiss",
          onReply: "submit-form",
          summary: "Form submitted"
        )
        fmEmpty = Form()
        fmNamed = Form(title: "Named Form", fields: [])
        slEmpty = StreamLog()
        slBound = StreamLog(title: "Bound Log", bind: "$state.logs", followTail: false, maxVisibleLines: 50)
        slFull = StreamLog("Logs", [
          { "text": "json obj" },
          { "seq": 9, "level": "debug" },
          ("warn", "12:00:00", "three part"),
          "plain log line"
        ])
        chEmpty = Choice()
        chPrompt = Choice(prompt: "Pick", options: [
          { "id": "a", "label": "A" },
          { "id": "a", "label": "A2" },
          { },
          "Plain Opt",
          "Plain Opt"
        ])
        chTitle = Choice(title: "Pick Title", options: [("x", "X", "Detail")])
        cfEmpty = Confirm()
        cfLabel = Confirm(label: "Delete", question: "Delete item?")
        cfTitle = Confirm(title: "Reset", text: "Reset state?", verb: "Reset")
        srEmpty = Search()
        srPrompt = Search(prompt: "Find", bind: "$state.results")
        srTitle = Search(title: "Lookup", options: ["Alpha"])
        pEmpty = Person()
        pPos = Person("Ada", "Engineer")
        pLabelRole = Person(label: "Grace", role: "Lead")
        pName = Person(name: "Alan")
        root = Stack([
          dtPos, dtPosNoRows, dtEmpty, dtBound,
          spArr, spNamed,
          dfEmpty, dfTitle,
          fmFull, fmEmpty, fmNamed,
          slEmpty, slBound, slFull,
          chEmpty, chPrompt, chTitle,
          cfEmpty, cfLabel, cfTitle,
          srEmpty, srPrompt, srTitle,
          pEmpty, pPos, pLabelRole, pName
        ])
        """
        let doc = try #require(OpenUILangTranslator.translate(source, panelID: "interactive.cov"))
        #expect(doc.isValid, "Errors: \(doc.validationErrors)")
        let kids = try #require(doc.root.children)
        #expect(kids.count == 27)
        #expect(kids[0].props?["filterBinding"]?.objectValue?["projectionKey"]?.stringValue == "$state")
        #expect(kids[0].props?["emptyTitle"]?.stringValue == "No rows")
        #expect(kids[8].props?["cancelLabel"]?.stringValue == "Dismiss")
        #expect(kids[8].props?["replySummary"]?.stringValue == "Form submitted")
        #expect(kids[13].props?["entries"]?.arrayValue?.count == 4)
        #expect(kids[15].props?["options"]?.arrayValue?.count == 5)
    }

    // MARK: - Phase 3 Workflow, Code, Media & Custom Nodes

    @Test("OpenUILangTranslator covers all Phase 3 workflow, code, media, and custom node forms")
    func phase3AndCustomNodeVariants() throws {
        let source = """
        clPos = Checklist(
          [{ "label": "JSON Check" }, ("Tuple Bool", true, "Extra"), ("Tuple Detail", "Just detail"), "Plain Check"],
          title: "Tasks",
          allowBulkActions: true,
          actionLabel: "Apply"
        )
        clEmpty = Checklist()
        clNamed = Checklist(title: "Named Tasks", items: [])
        stPos = Stepper(["One", "Two"], title: "Wizard", currentStep: 1, children: [Label("Body")])
        stEmpty = Stepper()
        stNamed = Wizard(title: "Named Wiz", steps: [])
        kvPairs = KeyValue({ "host": "localhost", "port": 8080 }, title: "Config")
        kvList = KeyValue([{ "key": "K1", "value": "V1" }, ("K2", "V2", "success"), "ignored"])
        kvEmpty = KV()
        kvNamed = Properties(title: "Named KV", items: [])
        prEmpty = Progress()
        prNamed = Progress(title: "Build", value: 80, max: 100, variant: "bar", dangerThreshold: 90)
        gaLabel = Gauge(label: "CPU", value: 50)
        tvPos = TreeView([{ "id": "n1", "label": "Root" }], title: "Files")
        tvEmpty = TreeView()
        tvNamed = Tree(title: "Named Tree", nodes: [])
        kbPos = Kanban([{ "id": "todo", "title": "Todo", "cards": [] }], title: "Sprint")
        kbEmpty = Kanban()
        kbNamed = Board(title: "Named Board", columns: [])
        cbEmpty = CodeBlock()
        cbOnePos = Code("let x = 1", lang: "swift", wrapLines: true, maxLines: 20)
        mdEmpty = Markdown()
        mdPlain = MD("# Hello", plain: true)
        imEmpty = Image()
        imCaption = Image(path: "a.png", caption: "Cap", maxHeight: 200)
        imTitle = Img(src: "b.png", title: "TitleCap")
        baEmpty = BeforeAfter()
        baFull = Compare("a.png", "b.png", initialSplit: 0.4, height: 300)
        crPos = Carousel([Label("Slide 1")], title: "Slides", itemLabel: "Slide")
        crEmpty = Carousel()
        crItems = Gallery(title: "Named Gal", items: ["a", "b"])
        dpEmpty = DocumentPreview()
        dpTitle = Preview(path: "README.md", title: "Readme")
        cuPos = CustomWidget("PosTitle", "PosText", tone: "warning", custom_1: bareIdentifier)
        cuNamed = CustomWidget(title: "NamedT", text: "NamedText")
        root = Stack([
          clPos, clEmpty, clNamed,
          stPos, stEmpty, stNamed,
          kvPairs, kvList, kvEmpty, kvNamed,
          prEmpty, prNamed, gaLabel,
          tvPos, tvEmpty, tvNamed,
          kbPos, kbEmpty, kbNamed,
          cbEmpty, cbOnePos,
          mdEmpty, mdPlain,
          imEmpty, imCaption, imTitle,
          baEmpty, baFull,
          crPos, crEmpty, crItems,
          dpEmpty, dpTitle,
          cuPos, cuNamed
        ])
        """
        let doc = try #require(OpenUILangTranslator.translate(source, panelID: "phase3.cov"))
        #expect(doc.isValid, "Errors: \(doc.validationErrors)")
        let kids = try #require(doc.root.children)
        #expect(kids.count == 35)
        #expect(kids[0].props?["allowBulkActions"]?.boolValue == true)
        #expect(kids[3].props?["currentStep"]?.intValue == 1)
        #expect(kids[6].props?["pairs"]?.objectValue?["host"]?.stringValue == "localhost")
        #expect(kids[11].props?["dangerThreshold"]?.doubleValue == 90)
        #expect(kids[20].props?["wrapLines"]?.boolValue == true)
        #expect(kids[20].props?["maxLines"]?.intValue == 20)
        #expect(kids[22].props?["plain"]?.boolValue == true)
        #expect(kids[24].props?["maxHeight"]?.doubleValue == 200)
        #expect(kids[27].props?["initialSplit"]?.doubleValue == 0.4)
        #expect(kids[28].props?["itemLabel"]?.stringValue == "Slide")
        #expect(kids[33].props?["custom_1"]?.stringValue == "bareIdentifier")
    }

    // MARK: - Binding Expression Parser

    @Test("OpenUILangTranslator.parseBindingExpression covers $state, canonical/custom $workshop, $plugin, and invalid paths")
    func parseBindingExpressionAllBranches() throws {
        let stateRoot = try #require(OpenUILangTranslator.parseBindingExpression("$state", fallback: "fb"))
        #expect(stateRoot.projectionKey == "$state")
        #expect(stateRoot.jsonPath == "$")
        #expect(stateRoot.fallbackText == "fb")
        #expect(OpenUILangTranslator.parseBindingExpression("$state.") == nil)

        let workshopExact = try #require(OpenUILangTranslator.parseBindingExpression("$workshop.monitoring.health"))
        #expect(workshopExact.projectionKey == "workshop.monitoring.health")
        #expect(workshopExact.jsonPath == "$")

        let workshopCustomRoot = try #require(OpenUILangTranslator.parseBindingExpression("$workshop.custom"))
        #expect(workshopCustomRoot.projectionKey == "workshop.custom")
        #expect(workshopCustomRoot.jsonPath == "$")

        let workshopCustomTail = try #require(OpenUILangTranslator.parseBindingExpression("$workshop.custom.a.b"))
        #expect(workshopCustomTail.projectionKey == "workshop.custom")
        #expect(workshopCustomTail.jsonPath == "$.a.b")

        #expect(OpenUILangTranslator.parseBindingExpression("$workshop.") == nil)

        let pluginRoot = try #require(OpenUILangTranslator.parseBindingExpression("$plugin.acme.status"))
        #expect(pluginRoot.projectionKey == "plugin.acme.status")
        #expect(pluginRoot.scope == .project)
        #expect(pluginRoot.jsonPath == "$")

        let pluginTail = try #require(OpenUILangTranslator.parseBindingExpression("$plugin.acme.status.count"))
        #expect(pluginTail.projectionKey == "plugin.acme.status")
        #expect(pluginTail.jsonPath == "$.count")

        #expect(OpenUILangTranslator.parseBindingExpression("$plugin.onlytwo") == nil)
        #expect(OpenUILangTranslator.parseBindingExpression("$unknown.foo") == nil)
        #expect(OpenUILangTranslator.parseBindingExpression("notabinding") == nil)
    }

    // MARK: - A2UI Translator & Memoizer

    @Test("A2UITranslator and OpenUITranslationMemoizer cover all error, default, and cache paths")
    @MainActor
    func a2uiAndMemoizerAllBranches() throws {
        // Invalid JSON / non-object JSON
        #expect(A2UITranslator.translate("not json") == nil)
        #expect(A2UITranslator.translate("[1, 2, 3]") == nil)

        // Missing or empty components
        #expect(A2UITranslator.translate(#"{ "surfaceUpdate": { "components": [] } }"#) == nil)
        #expect(A2UITranslator.translate(#"{ "surfaceId": "s1" }"#) == nil)

        // Non-empty components array with no valid entries -> orderedIDs.first is nil -> "" fallback
        #expect(A2UITranslator.translate(#"{ "surfaceUpdate": { "components": [123] } }"#) == nil)

        // Valid A2UI without surfaceId and without beginRendering (falls back to assistant.a2ui and orderedIDs.first)
        let minimalA2UI = """
        {
          "title": "A2UI Card",
          "dataModelUpdate": { "contents": { "status": "green" } },
          "surfaceUpdate": {
            "components": [
              { "id": "root-1", "component": { "Text": { "text": "Live", "bind": "$.status" } } }
            ]
          }
        }
        """
        let translated = try #require(A2UITranslator.translate(minimalA2UI))
        #expect(translated.document.panelID == "assistant.a2ui")
        #expect(translated.document.title == "A2UI Card")
        #expect(translated.document.root.id == "root-1")
        #expect(translated.patches.count == 1)

        // OpenUITranslationMemoizer covers a2ui, openui, nil, and cache hit
        let memoizer = OpenUITranslationMemoizer()
        let firstA2UI = try #require(memoizer.resolve(format: "a2ui", source: minimalA2UI, panelID: "p1"))
        #expect(firstA2UI.document.panelID == "assistant.a2ui")
        #expect(memoizer.parseCount == 1)
        _ = memoizer.resolve(format: "A2UI", source: minimalA2UI, panelID: "p1")
        #expect(memoizer.parseCount == 1)

        let unparseable = memoizer.resolve(format: "openui", source: "   ", panelID: "p1")
        #expect(unparseable == nil)
        #expect(memoizer.parseCount == 2)
    }

    // MARK: - OpenUIGenerativeBlockView & Layered Store Cache

    @Test("OpenUIGenerativeBlockView renders titled surface, canvas with nil owner, streaming/error fallback, and parent store swap")
    @MainActor
    func generativeBlockViewAllRenderBranches() throws {
        _ = NSApplication.shared
        let theme = ThemeTokens.helms

        // 1. Titled A2UI surface + parent store swap (hits title rendering AND cachedStore.copyLocalOverlay)
        let store1 = PanelProjectionStore()
        let store2 = PanelProjectionStore()
        let titledA2UI = """
        {
          "title": "Deployment Summary",
          "dataModelUpdate": { "contents": { "state": "ok" } },
          "surfaceUpdate": {
            "components": [
              { "id": "r1", "component": { "Badge": { "text": "Healthy", "tone": "success" } } }
            ]
          }
        }
        """
        let holder = SwappableParentStoreHolder(
            parentStore: store1,
            format: "a2ui",
            source: titledA2UI
        )
        let host = NSHostingView(
            rootView: SwappableGenerativeBlockHost(holder: holder, blockID: "blk-title", ownerPluginID: "helms.assistant")
                .environment(\.workshopTheme, theme)
                .frame(width: 420, height: 140)
        )
        host.frame = NSRect(x: 0, y: 0, width: 420, height: 140)
        host.layoutSubtreeIfNeeded()
        host.displayIfNeeded()

        // Swap parentStore while preserving @State storeCache so copyLocalOverlay runs
        holder.parentStore = store2
        RunLoop.main.run(until: Date().addingTimeInterval(0.05))
        host.layoutSubtreeIfNeeded()
        host.displayIfNeeded()

        // 2. Unparseable surface in streaming state
        let streamingView = OpenUIGenerativeBlockView(
            blockID: "blk-stream",
            format: "openui",
            source: "   ",
            isStreaming: true
        )
        .environment(\.workshopTheme, theme)
        .frame(width: 360, height: 80)
        let streamHost = NSHostingView(rootView: streamingView)
        streamHost.frame = NSRect(x: 0, y: 0, width: 360, height: 80)
        streamHost.layoutSubtreeIfNeeded()
        streamHost.displayIfNeeded()

        // 3. Unparseable surface in settled (non-streaming) state
        let failedView = OpenUIGenerativeBlockView(
            blockID: "blk-fail",
            format: "openui",
            source: "   ",
            isStreaming: false
        )
        .environment(\.workshopTheme, theme)
        .frame(width: 360, height: 80)
        let failHost = NSHostingView(rootView: failedView)
        failHost.frame = NSRect(x: 0, y: 0, width: 360, height: 80)
        failHost.layoutSubtreeIfNeeded()
        failHost.displayIfNeeded()

        // 4. Canvas format with nil ownerPluginID (hits ownerPluginID ?? "helms.assistant")
        let canvasView = OpenUIGenerativeBlockView(
            blockID: "blk-canvas",
            format: "canvas",
            source: "<div>hello</div>",
            isStreaming: false,
            ownerPluginID: nil
        )
        .environment(\.workshopTheme, theme)
        .frame(width: 360, height: 120)
        let canvasHost = NSHostingView(rootView: canvasView)
        canvasHost.frame = NSRect(x: 0, y: 0, width: 360, height: 120)
        canvasHost.layoutSubtreeIfNeeded()
        canvasHost.displayIfNeeded()
        #expect(canvasHost.fittingSize.width >= 0)
    }
}
