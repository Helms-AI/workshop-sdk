import SwiftUI
import UIBase
import WorkshopTheme

#if DEBUG

/// Sample states of every component, shared by previews and snapshot tests.
@available(macOS 14, *)
enum ComponentGallery: String, CaseIterable, Sendable {
    case statusLight, statusPill, tag, buttons, hairlineAndCard, copyButton
    case inlineNotice, sectionHeader, sheetHeader, emptyState, selectableRow, destructiveAction
    case detailsList, identity, tagChips, segmentedControl, select, reveal
    case streamingText, thinkingLabel, workedSteps
    case streamCode, streamCodeSkeleton, streamTable
    case toolRun, requestCard
    case textInputs, toggles, iconButtons, progressIndicators, keycapAndDisclosure
    case formField, tokenInput, searchBar, breadcrumbAndSteps, toastCard
    case dataTable, templates
    case dockablePanel, elementInspector

    @MainActor @ViewBuilder var sample: some View {
        switch self {
        case .statusLight:
            VStack(alignment: .leading) {
                ForEach(StatusLightState.allCases, id: \.self) { StatusLight(state: $0, word: $0.rawValue) }
                StatusLightMark(state: .ok, color: ThemeTokens.helms.colors.agentClaude)
            }
        case .statusPill:
            VStack(alignment: .leading) {
                StatusPill(state: .ok, label: "Connected")
                StatusPill(state: .warn, label: "Update ready")
                StatusPill(state: .fail, label: "Failed")
                StatusPill(state: .busy, label: "Connecting")
                StatusPill(state: .live, label: "Live")
            }
        case .tag:
            HStack {
                ForEach(TagTone.allCases, id: \.self) { Tag($0.rawValue, tone: $0) }
                CodeTag("@helms-ai/ade-harness@2", tone: .info)
            }
        case .buttons:
            VStack(alignment: .leading) {
                ForEach(ButtonVariant.allCases, id: \.self) { variant in
                    HStack {
                        Button(variant.rawValue) {}.buttonStyle(.workshop(variant))
                        Button(variant.rawValue) {}.buttonStyle(.workshop(variant, size: .small))
                        WorkshopButtonBody(
                            label: Text("hover"), isPressed: false, variant: variant, size: .small,
                            isHoveredInitially: true)
                        WorkshopButtonBody(label: Text("pressed"), isPressed: true, variant: variant, size: .small)
                        Button("disabled") {}.buttonStyle(.workshop(variant, size: .small)).disabled(true)
                    }
                }
            }
        case .hairlineAndCard:
            VStack(alignment: .leading, spacing: ThemeTokens.helms.space.s2) {
                Card {
                    VStack(alignment: .leading, spacing: 0) {
                        HStack { Text("Chat room"); Spacer(); StatusLight(state: .live, word: "live") }
                        Hairline()
                        HStack { Text("7 participants"); Hairline(.vertical); Text("#sample") }
                    }
                }
                Card(accent: .accent) {
                    HStack { Text("Active workspace"); Spacer(); Tag("Ready", tone: .accent) }
                }
            }
        case .copyButton:
            HStack {
                CopyButton(value: "org.example.tags", accessibilityName: "plugin", clipboard: DiscardingClipboard())
                CopyButton(
                    value: "org.example.tags", title: "Copy", accessibilityName: "plugin",
                    clipboard: DiscardingClipboard(), isCopied: true)
            }
        case .inlineNotice:
            VStack {
                InlineNotice(tone: .info, message: "Tags sync when you save.")
                InlineNotice(tone: .success, message: "Saved 3 tags to Workshop.")
                InlineNotice(tone: .warning, message: "Offline. Showing saved history.") {}
                InlineNotice(tone: .danger, message: "Couldn’t reach GitHub. Try again.") {}
            }
        case .sectionHeader:
            VStack {
                SectionHeader("Connected accounts", count: 3) {
                    Button("Add account") {}.buttonStyle(.workshop(.default, size: .small))
                }
                SectionHeader("Rooms")
            }
        case .sheetHeader:
            VStack {
                SheetHeader(title: "Marketplace", subtitle: "12 plugins · 2 updates") {}
                SheetHeader(title: "Tags") {}
            }
        case .emptyState:
            VStack {
                EmptyState(
                    title: "No plugins installed", message: "Browse the marketplace to add one.",
                    action: ActionItem("Open marketplace") {})
                EmptyState(
                    .error, placement: .panel, title: "Couldn’t load plugins",
                    message: "The marketplace didn’t respond.", action: ActionItem("Try again") {})
                EmptyState(placement: .panel, title: "No rooms", message: "Nothing to show.")
            }
        case .selectableRow:
            VStack(spacing: 0) {
                SelectableRow(isSelected: false, accessibilityName: "Chat room", action: {}) { Text("Chat room") }
                SelectableRow(isSelected: false, accessibilityName: "Chat", isHoveredInitially: true, action: {}) {
                    Text("Chat")
                }
                SelectableRow(isSelected: true, accessibilityName: "Tags", action: {}) { Text("Tags") }
            }
        case .destructiveAction:
            VStack(alignment: .leading) {
                DestructiveAction(Self.uninstall) {}
                DestructiveAction(Self.uninstall, state: DestructiveActionState(phase: .confirming)) {}
                // In a narrow row the question takes its own line above the buttons.
                HStack {
                    Spacer()
                    DestructiveAction(Self.decline, state: DestructiveActionState(phase: .confirming)) {}
                    Button("Accept & connect") {}.buttonStyle(.workshop(.default, size: .small))
                }
                .frame(width: ThemeTokens.helms.size.bar * 6)
            }
        case .detailsList:
            DetailsList(title: "Tags details", fields: Self.fields, clipboard: DiscardingClipboard())
        case .identity:
            VStack(alignment: .leading) {
                IdentityRow(
                    name: "Alex Morgan", detail: "alex", kind: .operator,
                    presence: Presence(.ok, word: "online")) { Text("AM") }
                IdentityRow(name: "Assistant", detail: "Claude", kind: .agent, fill: .claude) { Text("AK") }
                AvatarStack(members: Self.members, action: {}) { member in Text(member.id.prefix(2).uppercased()) }
                AvatarStack(members: Array(Self.members.prefix(2)), action: {}) { member in Text(member.id) }
                HStack {
                    ForEach(AvatarFill.allCases, id: \.self) { fill in
                        AvatarTile(kind: .agent, fill: fill, size: .regular) { Text("AG") }
                    }
                }
            }
        case .tagChips:
            TagChips(
                chips: [
                    TagChip(id: "work/mobile", label: "work > mobile", nestedCount: 2),
                    TagChip(id: "sdk", label: "sdk"),
                ],
                draft: .constant("work >> mobile"),
                error: "Each level needs 1–64 letters, numbers or hyphens.",
                onAdd: { _ in }, onRemove: { _ in })
            .frame(width: ThemeTokens.helms.size.bar * 5)
        case .segmentedControl:
            if let options = try? SegmentOptions([
                SegmentOption("all", label: "All"), SegmentOption("installed", label: "Installed"),
                SegmentOption("updates", label: "Updates", count: 2),
            ]) {
                SegmentedControl("Show plugins", options: options, selection: .constant("updates"))
            }
        case .select:
            VStack(alignment: .leading) {
                // The face and field only: an offscreen renderer cannot draw the live menu button.
                SelectFace(title: "Sample workspace").modifier(SelectChrome(isHovered: false))
                SelectFace(title: "Choose…", isHovered: true).modifier(SelectChrome(isHovered: true))
                SelectFace(title: "staging").modifier(SelectChrome(isHovered: false)).disabled(true)
                StepperField("Cooldown", value: .constant(8), in: 1...30, step: 1, unit: "s")
            }
            .frame(width: ThemeTokens.helms.size.bar * 5)
        case .reveal:
            VStack {
                Text("Revealed").modifier(RevealModifier(index: 0, isInitiallyShown: true))
                Text("Staggered").reveal(index: 3)
            }
        case .streamingText:
            StreamingText(text: Self.sampleStream, phase: .streaming, pacer: Self.samplePacer, now: 1.05)
                .frame(width: ThemeTokens.helms.size.bar * 6)
        case .thinkingLabel:
            ThinkingLabel()
        case .workedSteps:
            VStack(alignment: .leading) {
                WorkedSteps(steps: Self.steps, elapsedSeconds: 12, isExpanded: .constant(true))
                WorkedSteps(steps: Self.steps.dropLast(1).map { $0 }, elapsedSeconds: 4, isExpanded: .constant(false))
            }
            .frame(width: ThemeTokens.helms.size.bar * 6)
        case .toolRun:
            VStack(alignment: .leading, spacing: ThemeTokens.helms.space.s4) {
                ToolRunView(run: Self.finishedToolRun, isExpanded: .constant(false))
                ToolRunView(run: Self.finishedToolRun, isExpanded: .constant(true))
                TranscriptMarker("Plan mode ended · Accept edits mode")
                ToolRunView(run: Self.liveToolRun, isExpanded: .constant(false))
                ToolRunView(run: Self.explainedToolRun, isExpanded: .constant(true))
            }
        case .requestCard:
            VStack(alignment: .leading, spacing: ThemeTokens.helms.space.s4) {
                RequestCard(prompt: Self.commandRequest, onAction: Self.ignore)
                RequestCard(prompt: Self.unansweredRequest, onAction: Self.ignore)
                // In a narrow panel the actions stack, and a long title wraps.
                RequestCard(prompt: Self.commandRequest, onAction: Self.ignore)
                    .frame(width: ThemeTokens.helms.size.bar * 4)
            }
        case .streamCode:
            VStack(alignment: .leading) {
                // Wrapped, because an offscreen renderer leaves a scrolling block's code undrawn.
                StreamCodeBlock(language: "swift", code: Self.sampleCode, clipboard: DiscardingClipboard(), wraps: true)
                StreamCodeBlock(language: "", code: "make check", clipboard: DiscardingClipboard())
            }
            .frame(width: ThemeTokens.helms.size.bar * 8)
        case .streamCodeSkeleton:
            VStack(alignment: .leading) {
                StreamCodeSkeleton(language: "swift")
                StreamCodeSkeleton()
            }
            .frame(width: ThemeTokens.helms.size.bar * 8)
        case .streamTable:
            VStack(alignment: .leading) {
                StreamTableBlock(rows: Self.sampleTable)
                StreamTableBlock(rows: Self.sampleWideTable)
            }
            .frame(width: ThemeTokens.helms.size.bar * 8, alignment: .leading)
        case .textInputs:
            VStack(alignment: .leading) {
                TextInput("Search plugins…", text: .constant(""), leadingSymbol: "magnifyingglass", isClearable: true)
                TextInput("Repository URL", text: .constant("https://example.org/sample/panel"), isClearable: true)
                TextInput("Contract ID", text: .constant("bad-ref"), isInvalid: true, isMonospaced: true)
                SecureInput("API token…", text: .constant(""), leadingSymbol: "key")
                TextArea("Add notes…", text: .constant(""), accessibilityLabel: "Notes")
            }
        case .toggles:
            VStack(alignment: .leading) {
                HStack {
                    Toggle("Live sync", isOn: .constant(true)).toggleStyle(.switchControl)
                    Toggle("Include hidden", isOn: .constant(true)).toggleStyle(.checkboxControl)
                }
                ToggleRow("Auto-save layout", subtitle: "Persist split widths per workspace", isOn: .constant(true))
                ToggleRow("Include hidden files", isOn: .constant(true), style: .checkbox)
                ToggleRow("Remote sync", isOn: .constant(false), disabledReason: "Connect an account to enable sync.")
                ProtectedCapabilityRow(
                    title: "Sandbox confinement",
                    subtitle: "Restricts plugin filesystem access",
                    state: ProtectedCapabilityState(
                        isEnabled: true,
                        isProtected: true,
                        reason: "Enforced by the Workshop host kernel."
                    )
                )
            }
        case .iconButtons:
            HStack {
                IconButton(systemName: "arrow.clockwise", accessibilityLabel: "Refresh") {}
                IconButton(systemName: "sidebar.left", accessibilityLabel: "Toggle Sidebar", isSelected: true) {}
                IconButton(systemName: "gearshape", accessibilityLabel: "Settings", size: .regular) {}
                IconButton(systemName: "trash", accessibilityLabel: "Delete") {}.disabled(true)
            }
        case .progressIndicators:
            VStack(alignment: .leading) {
                ProgressBar(value: 0.65, tone: .accent, accessibilityLabel: "Build progress")
                ProgressBar(value: nil, tone: .signal, accessibilityLabel: "Syncing")
                HStack {
                    ActivitySpinner(tone: .accent)
                    ActivitySpinner(tone: .signal)
                    SkeletonBlock(width: ThemeTokens.helms.size.bar * 3)
                }
                SkeletonRows(label: "Loading workspaces", count: 2)
            }
        case .keycapAndDisclosure:
            VStack(alignment: .leading) {
                HStack {
                    Keycap("⌘K")
                    Keycap("⇧⌘P")
                    Keycap("⎋", accessibilityLabel: "Escape")
                }
                DisclosureSection("Advanced Settings", isExpanded: .constant(true)) {
                    Tag("2 items", tone: .neutral)
                } content: {
                    VStack(alignment: .leading, spacing: 0) {
                        MenuRow("Open Command Palette", systemName: "command", shortcut: "⌘K") {}
                        MenuRow("Helms Default", systemName: "paintpalette", isSelected: true) {}
                        MenuRow("Export Diagnostics", systemName: "square.and.arrow.up", shortcut: "⇧⌘E") {} trailing: {
                            Tag("JSON", tone: .neutral)
                        }
                    }
                }
                DisclosureSection("Collapsed Section", isExpanded: .constant(false)) {
                    Text("Hidden")
                }
            }
        case .formField:
            VStack(alignment: .leading) {
                FormField(label: "Workspace name", isRequired: true, hint: "Shown in the window title and sidebar.") {
                    TextInput("Workshop", text: .constant("Workshop"))
                }
                FormField(
                    label: "Branch slug",
                    isRequired: true,
                    validation: .invalid("Use lowercase letters, numbers, or hyphens.")
                ) {
                    TextInput("feature-branch", text: .constant("Bad Branch!"), isInvalid: true, isMonospaced: true)
                }
            }
        case .tokenInput:
            VStack(alignment: .leading) {
                TokenInput(
                    tokens: Self.sampleTokens,
                    draft: .constant(""),
                    placeholder: "Add scope…",
                    onAdd: { _ in },
                    onRemove: { _ in }
                )
                TokenInput(
                    values: ["workshop", "mac"],
                    draft: .constant("workshop"),
                    placeholder: "Add tag…",
                    error: "workshop is already added.",
                    onAdd: { _ in },
                    onRemove: { _ in }
                )
            }
        case .searchBar:
            VStack(alignment: .leading) {
                SearchBar(query: .constant(""), placeholder: "Search plugins…")
                SearchBar(query: .constant("chat"), placeholder: "Filter rooms…") {
                    Tag("3 matches", tone: .neutral)
                }
            }
        case .breadcrumbAndSteps:
            VStack(alignment: .leading) {
                BreadcrumbBar(items: Self.sampleBreadcrumbs, onSelect: { _ in }) {
                    Tag("v2", tone: .info)
                }
                StepIndicator(titles: Self.sampleWizardSteps, current: 1)
                StepIndicator(titles: Self.sampleWizardSteps, current: 1)
                    .frame(width: ThemeTokens.helms.size.bar * 4, alignment: .leading)
            }
        case .toastCard:
            VStack(alignment: .leading) {
                ToastCard(
                    tone: .success,
                    title: "Plugin installed",
                    message: "Chat v1.0.0 is ready for this workspace.",
                    sourceLabel: "marketplace",
                    actions: [
                        ToastAction(id: "open", label: "Open", isPrimary: true),
                        ToastAction(id: "details", label: "Details"),
                    ],
                    onAction: { _ in },
                    onDismiss: {}
                )
                ToastCard(
                    tone: .signal,
                    title: "Building WorkshopUI",
                    message: "Running snapshot verification across all themes.",
                    progress: 0.72,
                    onAction: { _ in },
                    onDismiss: {}
                )
            }
        case .dataTable:
            DataTable(
                rows: Self.sampleTableRows,
                columns: Self.sampleTableColumns,
                selectedID: "workshop-ui",
                itemLabel: "packages",
                sort: .constant(TableSortState(columnID: "name", direction: .ascending)),
                onSelect: { _ in }
            )
            .frame(height: ThemeTokens.helms.size.bar * 5)
        case .templates:
            VStack(alignment: .leading) {
                ResponsiveSplit(breakpoint: 480, leadingFraction: 0.45, leadingMinWidth: 160, leadingMaxWidth: 260) {
                    VStack(alignment: .leading) {
                        SectionHeader("Packages", count: 3)
                        Text("WorkshopUI")
                    }
                } trailing: {
                    VStack(alignment: .leading) {
                        SectionHeader("Inspector")
                        Text("Strict concurrency enabled")
                    }
                }
                .frame(height: ThemeTokens.helms.size.bar * 2)

                SheetFrame(title: "Connect Repository", subtitle: "sample/panel", onDone: {}) {
                    Text("Configure local worktree and branch defaults.")
                        .padding(ThemeTokens.helms.space.s3)
                } footer: {
                    HStack {
                        Spacer()
                        Button("Connect") {}.buttonStyle(.workshop(.primary, size: .small))
                    }
                }
                .frame(height: ThemeTokens.helms.size.bar * 3.5)

                WizardFrame(
                    title: "New Plugin",
                    subtitle: "Scaffold a Workshop extension",
                    steps: Self.sampleWizardSteps,
                    currentStep: 0,
                    primaryTitle: "Continue",
                    isPrimaryEnabled: false,
                    disabledReason: "Choose a contract first.",
                    onBack: {},
                    onPrimary: {},
                    onCancel: {}
                ) {
                    Text("Select the SPI contract this plugin implements.")
                        .padding(ThemeTokens.helms.space.s3)
                }
                .frame(height: ThemeTokens.helms.size.bar * 4.5)

                PopoverFrame(title: "Quick Actions") {
                    MenuRow("Reload theme tokens", systemName: "arrow.clockwise", shortcut: "⌘R") {}
                }

                StatusFooterBar {
                    StatusLight(state: .live, word: "Connected")
                } center: {
                    Text("Helms Default")
                } trailing: {
                    Text("3 packages")
                }
            }
        case .dockablePanel:
            VStack(alignment: .leading, spacing: ThemeTokens.helms.space.s3) {
                DockablePanelChrome(
                    policy: Self.sampleDockPolicy,
                    state: .constant(DockablePanelState(policy: Self.sampleDockPolicy, location: .trailing))
                ) {
                    Tag("LIVE", tone: .success)
                } content: {
                    Text("Inspect components, seams, and extension slots.")
                        .padding(ThemeTokens.helms.space.s3)
                } footer: {
                    Text("3 slots active")
                        .padding(.horizontal, ThemeTokens.helms.space.s3)
                        .padding(.vertical, ThemeTokens.helms.space.s1_5)
                }
                .frame(height: ThemeTokens.helms.size.bar * 2.5)

                DockableWorkspaceHost(
                    leadingWidth: 120,
                    trailingWidth: 140,
                    bottomHeight: 72,
                    minCenterWidth: 260,
                    main: {
                        Text("Center Canvas")
                            .padding(ThemeTokens.helms.space.s3)
                    },
                    leading: {
                        Text("Explorer")
                            .padding(ThemeTokens.helms.space.s2)
                    },
                    trailing: {
                        Text("Inspector")
                            .padding(ThemeTokens.helms.space.s2)
                    },
                    bottom: {
                        Text("Console")
                            .padding(ThemeTokens.helms.space.s2)
                    }
                )
                .frame(height: ThemeTokens.helms.size.bar * 4)
            }
        case .elementInspector:
            VStack(alignment: .leading, spacing: ThemeTokens.helms.space.s3) {
                ElementHoverTooltip(
                    snapshot: Self.sampleSnapshots[2],
                    tokenSummary: "bg200 · line200 · text100"
                )
                BoxModelDiagram(snapshot: Self.sampleSnapshots[2])
                ComponentTreeView(
                    snapshots: Self.sampleSnapshots,
                    selectedID: Self.sampleSnapshots[2].id,
                    hoveredID: Self.sampleSnapshots[1].id,
                    searchQuery: .constant(""),
                    onSelect: { _ in },
                    onHover: { _ in }
                )
                .frame(height: ThemeTokens.helms.size.bar * 3.5)
                ElementAuditList(
                    findings: Self.sampleAuditFindings,
                    contrastRatio: 8.4
                )
                .frame(height: ThemeTokens.helms.size.bar * 4)
            }
        }
    }

    static let uninstall = DestructiveActionText(
        trigger: "Uninstall…", question: "Uninstall Tags?",
        confirm: "Uninstall")
    static let decline = DestructiveActionText(
        trigger: "Decline…", question: "Decline this invite from Bob?",
        confirm: "Decline")
    static let fields = [
        DetailField(label: "Plugin", value: "org.example.tags"),
        DetailField(label: "Digest", value: "sha256:" + String(repeating: "ab", count: 32)),
        DetailField(label: "Source", value: "https://plugins.example.org/tags/1.4.0"),
    ]
    static let members = ["am", "ak", "ch", "ds", "ex", "fy", "gz"].enumerated().map { index, id in
        AvatarStackMember(id: id, kind: index == 0 ? .operator : .agent, fill: index == 1 ? .claude : .neutral)
    }
    static let steps = [
        WorkedStep(id: "1", title: "Read TagPath.swift", status: .done(seconds: 0.4)),
        WorkedStep(id: "2", title: "Ran make check", status: .done(seconds: 41)),
        WorkedStep(id: "3", title: "Edited Tags.swift", status: .failed),
        WorkedStep(id: "4", title: "Stopped search", status: .stopped),
        WorkedStep(id: "5", title: "Ran swift test", status: .running),
    ]
    static let sampleStream = "Tags now compare full paths by level, so a parent includes every descendant."
    static let sampleCode = """
        /// Compares complete tag paths by level.
        @MainActor func matches(_ path: TagPath) -> Bool {
          let label = "ops/db"
          return zip(levels, path.levels).allSatisfy(==) && depth >= 2
        }
        """
    static let sampleTable = "| Suite | Tests | Result |\n|:--|--:|:-:|\n| WorkshopUI | 92 | **pass** |\n| Runtime | 14 | pass |"
    static let sampleWideTable = """
        | Rule | Why |
        |--|--|
        | Parents | A parent includes all of its descendants, so a tag on `ops` also covers `ops/db`. |
        | Siblings | Siblings never match by leaf name or by string prefix. |
        """
    static var samplePacer: StreamPacer {
        var pacer = StreamPacer()
        pacer.append(sampleStream)
        for step in 0...30 {
            pacer.advance(to: Double(step) / 30)
        }
        return pacer
    }

    struct GalleryTableRow: Identifiable, Sendable {
        let id: String
        let name: String
        let status: String
        let tests: Int
    }

    static let sampleTokens = [
        TokenItem(id: "read:repos", label: "read:repos", secondaryLabel: "ro"),
        TokenItem(id: "write:packages", label: "write:packages"),
    ]
    static let sampleBreadcrumbs = [
        BreadcrumbItem(id: "root", title: "Workshop", symbol: "shippingbox"),
        BreadcrumbItem(id: "plugins", title: "Plugins"),
        BreadcrumbItem(id: "bus", title: "Chat room", isCurrent: true),
    ]
    static let sampleWizardSteps = ["Contract", "Permissions", "Review"]
    static let sampleDockPolicy = DockablePanelPolicy(
        panelID: "inspector.devtools",
        title: "Inspector",
        allowedLocations: [.leading, .trailing, .bottom, .floating],
        defaultLocation: .trailing
    )
    static let sampleSnapshots: [ComponentGeometrySnapshot] = {
        let rootDescriptor = ComponentDescriptor(
            id: "page.workbench",
            name: "SamplePage",
            atomicLevel: .page,
            kind: .surface,
            sourceLocation: UIBase.SourceLocation(filePath: "Sample/Sources/Pages/SamplePage.swift", line: 24)
        )
        let panelDescriptor = ComponentDescriptor(
            id: "organism.plugin-list",
            name: "PluginList",
            atomicLevel: .organism,
            kind: .panel,
            sourceLocation: UIBase.SourceLocation(filePath: "packages/workshop-ui/Sources/WorkshopUI/Organisms/PluginList.swift", line: 42)
        )
        let atomDescriptor = ComponentDescriptor(
            id: "atom.tag.live",
            name: "Tag",
            atomicLevel: .atom,
            kind: .control,
            sourceLocation: UIBase.SourceLocation(filePath: "packages/workshop-ui/Sources/WorkshopUI/Atoms/Tag.swift", line: 28)
        )
        return [
            ComponentGeometrySnapshot(
                descriptor: rootDescriptor,
                parentID: nil,
                depth: 0,
                frame: CGRect(x: 0, y: 0, width: 1280, height: 800)
            ),
            ComponentGeometrySnapshot(
                descriptor: panelDescriptor,
                parentID: rootDescriptor.id,
                depth: 1,
                frame: CGRect(x: 16, y: 48, width: 320, height: 640)
            ),
            ComponentGeometrySnapshot(
                descriptor: atomDescriptor,
                parentID: panelDescriptor.id,
                depth: 2,
                frame: CGRect(x: 32, y: 84, width: 64, height: 20)
            ),
        ]
    }()
    static func ignore(_ action: RequestAction.ID) {}
    static let finishedToolRun = ToolRun(
        title: "Read 2 files, searched once, ran 1 command", note: ToolRunNote(text: "1 failed", isFailure: true),
        steps: [
            ToolStep(id: "read", label: "Read", subject: "Sources/Search/SearchField.swift", status: .done),
            ToolStep(id: "helper", label: "Asked a helper", status: .done, progress: "Took 2 steps"),
            ToolStep(id: "search", label: "Searched", subject: "filter", status: .done, isNested: true),
            ToolStep(id: "write", label: "Changed", subject: "Package.swift", status: .declined, isNested: true),
            ToolStep(
                id: "test", label: "Ran", subject: "swift test", status: .failed, statusText: "Failed · exit 1",
                output: ToolStepOutput(text: "Building…\nerror: no such module 'Tags'", omittedCharacters: 1200)),
            ToolStep(id: "late", label: "Read", subject: "README.md", status: .done),
        ])
    static let liveToolRun = ToolRun(
        title: "Ran 2 commands", runningText: "Running make check",
        steps: [
            ToolStep(id: "a", label: "Ran", subject: "make build", status: .done),
            ToolStep(id: "b", label: "Running", subject: "make check", status: .running),
        ])
    static let explainedToolRun = ToolRun(
        title: "Opened Settings",
        steps: [ToolStep(id: "a", label: "Opened", subject: "Settings", status: .done, reason: "The panel is open.")])
    static let commandRequest = RequestPrompt(
        id: "command", title: "Run this command?", asker: "Assistant", message: "It writes to the build folder.",
        preview: ToolStepOutput(text: "make check"),
        actions: [
            RequestAction(id: "once", title: "Allow once", role: .primary),
            RequestAction(id: "always", title: "Allow every command in this folder"),
            RequestAction(id: "no", title: "Decline", role: .quiet),
        ])
    static let unansweredRequest = RequestPrompt(
        id: "question", title: "Which database should this use?", asker: "Assistant",
        actions: [
            RequestAction(
                id: "send", title: "Send answer", role: .primary, unavailableReason: "Choose an answer, or skip."),
            RequestAction(id: "skip", title: "Skip", role: .quiet),
        ])
    static let sampleAuditFindings: [ElementAuditFinding] = [
        ElementAuditFinding(
            id: "audit.contrast",
            rule: "WCAG Contrast",
            severity: .pass,
            message: "Meets WCAG AAA contrast (8.40:1)",
            detail: "8.40:1"
        ),
        ElementAuditFinding(
            id: "audit.label",
            rule: "Accessibility Label",
            severity: .warning,
            message: "Control is missing an accessibility label",
            detail: "Tag.swift:28"
        ),
        ElementAuditFinding(
            id: "audit.badges",
            rule: "Badge Budget",
            severity: .fail,
            message: "Exceeds 2-badge budget (3 badges)",
            detail: "Limit each row to at most 2 badges"
        ),
    ]
    static let sampleTableRows = [
        GalleryTableRow(id: "ui-base", name: "UIBase", status: "ok", tests: 42),
        GalleryTableRow(id: "workshop-theme", name: "WorkshopTheme", status: "ok", tests: 28),
        GalleryTableRow(id: "workshop-ui", name: "WorkshopUI", status: "live", tests: 184),
        GalleryTableRow(id: "workshop-contracts", name: "WorkshopContracts", status: "ok", tests: 36),
        GalleryTableRow(id: "workshop-kit", name: "WorkshopKit", status: "warn", tests: 19),
    ]
    @MainActor static var sampleTableColumns: [DataTableColumn<GalleryTableRow>] {
        [
            DataTableColumn(
                spec: TableColumnSpec(id: "name", title: "Package", minWidth: 160, priority: 3, isSortable: true)
            ) { row in
                Text(verbatim: row.name)
            },
            DataTableColumn(
                spec: TableColumnSpec(id: "status", title: "Status", minWidth: 100, priority: 2)
            ) { row in
                Tag(row.status, tone: row.status == "warn" ? .warning : .success)
            },
            DataTableColumn(
                spec: TableColumnSpec(id: "tests", title: "Tests", minWidth: 80, priority: 1, isSortable: true),
                alignment: .trailing
            ) { row in
                Text(verbatim: "\(row.tests)")
            },
        ]
    }
}

/// Renders content once per theme, each on its own theme ground.
@available(macOS 14, *)
struct ThemeGallery<Content: View>: View {
    let themes: [ThemeTokens]
    let content: () -> Content

    init(themes: [ThemeTokens] = ThemeTokens.all, @ViewBuilder content: @escaping () -> Content) {
        self.themes = themes
        self.content = content
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(themes, id: \.id) { theme in
                ThemedSample(theme: theme, content: content)
            }
        }
    }
}

/// One sample on its theme's ground, with that theme in the environment.
@available(macOS 14, *)
struct ThemedSample<Content: View>: View {
    let theme: ThemeTokens
    let content: () -> Content

    var body: some View {
        content()
            .padding(theme.space.s4)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(theme.color(\.bg100))
            .environment(\.workshopTheme, theme)
            .environment(\.colorScheme, theme.scheme.colorScheme)
    }
}
#endif
