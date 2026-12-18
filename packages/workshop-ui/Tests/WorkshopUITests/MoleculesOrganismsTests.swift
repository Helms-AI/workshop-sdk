import AppKit
import SwiftUI
import Testing
import UIBase
import WorkshopTheme
@testable import WorkshopUI

private struct SampleRow: Identifiable, Sendable, Equatable {
    let id: String
    let name: String
    let status: String
    let updated: String
}

@MainActor
@Suite("Molecules & Organisms")
struct MoleculesOrganismsTests {
    @Test func formFieldDescriptorAndRendering() throws {
        let idleField = FormField(
            label: "Workspace Name",
            isRequired: true,
            hint: "Shown in the top bar.",
            validation: .idle
        ) {
            Text("workshop")
        }
        #expect(idleField.componentDescriptor.atomicLevel == .molecule)
        #expect(idleField.componentDescriptor.kind == .control)
        #expect(idleField.componentDescriptor.name == "Workspace Name")

        let invalidField = FormField(
            label: "API Endpoint",
            isRequired: true,
            hint: "Must use HTTPS.",
            validation: .invalid("URL must start with https://")
        ) {
            Text("http://example.local")
        }
        #expect(invalidField.componentDescriptor.atomicLevel == .molecule)
        #expect(invalidField.validation.isInvalid)

        for view in [AnyView(idleField), AnyView(invalidField)] {
            let renderer = ImageRenderer(
                content: view
                    .frame(width: 280)
                    .environment(\.adeTheme, .helms)
            )
            renderer.scale = 1
            let image = try #require(renderer.cgImage)
            #expect(image.height > 0)
        }
    }

    @Test func tokenInputDescriptorDraftCommitAndRendering() throws {
        var addedValues: [String] = []
        var removedValues: [String] = []
        var draftText = "  work/ios  "
        let draftBinding = Binding(get: { draftText }, set: { draftText = $0 })

        let input = TokenInput(
            values: ["personal", "work/mac"],
            draft: draftBinding,
            placeholder: "Add tag…",
            onAdd: { addedValues.append($0) },
            onRemove: { removedValues.append($0) }
        )

        #expect(input.componentDescriptor.atomicLevel == .molecule)
        #expect(input.componentDescriptor.kind == .control)
        #expect(input.tokens.count == 2)

        input.commitDraft()
        #expect(addedValues == ["work/ios"])
        #expect(draftText.isEmpty)

        // Duplicate draft does not call onAdd or clear draft
        draftText = "personal"
        input.commitDraft()
        #expect(addedValues == ["work/ios"])
        #expect(draftText == "personal")
        #expect(removedValues.isEmpty)

        let errorInput = TokenInput(
            tokens: [
                TokenItem(id: "work/ios", label: "work > ios", secondaryLabel: "+2"),
                TokenItem(id: "core", label: "core"),
            ],
            draft: .constant(""),
            error: "At least three tags required",
            onAdd: { _ in },
            onRemove: { _ in }
        )
        #expect(errorInput.activeError == "At least three tags required")

        let renderer = ImageRenderer(
            content: errorInput
                .frame(width: 280)
                .environment(\.adeTheme, .helms)
        )
        renderer.scale = 1
        let image = try #require(renderer.cgImage)
        #expect(image.height > 0)
    }

    @Test func searchBarDescriptorAndRendering() throws {
        let emptyBar = SearchBar(query: .constant(""), placeholder: "Search plugins…")
        #expect(emptyBar.componentDescriptor.atomicLevel == .molecule)
        #expect(emptyBar.componentDescriptor.kind == .control)

        let populatedBar = SearchBar(
            query: .constant("sample"),
            placeholder: "Search…",
            debounce: .milliseconds(150)
        ) {
            Tag("3", tone: .accent)
        }
        #expect(populatedBar.componentDescriptor.atomicLevel == .molecule)

        for view in [AnyView(emptyBar), AnyView(populatedBar)] {
            let renderer = ImageRenderer(
                content: view
                    .frame(width: 280)
                    .environment(\.adeTheme, .helms)
            )
            renderer.scale = 1
            let image = try #require(renderer.cgImage)
            #expect(image.height > 0)
        }
    }

    @Test func toolbarPopoverDescriptorChevronAndRendering() throws {
        #expect(ToolbarPopover<Text, Text>.chevronSymbol == "chevron.down")

        let popover = ToolbarPopover(accessibilityName: "Filter Scope", width: 280) {
            Text("All Projects")
        } content: { close in
            Button("Close") { close() }
        }

        #expect(popover.componentDescriptor.atomicLevel == .molecule)
        #expect(popover.componentDescriptor.kind == .control)
        #expect(popover.componentDescriptor.name == "Filter Scope")
        #expect(popover.width == 280)

        let renderer = ImageRenderer(
            content: popover
                .environment(\.adeTheme, .helms)
        )
        renderer.scale = 1
        let image = try #require(renderer.cgImage)
        #expect(image.width > 0)
        #expect(image.height > 0)
    }

    @Test func breadcrumbBarDescriptorAndRendering() throws {
        let items = [
            BreadcrumbItem(id: "root", title: "Workshop", symbol: "folder"),
            BreadcrumbItem(id: "pkg", title: "packages/workshop-ui"),
            BreadcrumbItem(id: "leaf", title: "DataTable.swift", isCurrent: true),
        ]
        #expect(items[0] != items[1])
        #expect(items[2].isCurrent)

        let bar = BreadcrumbBar(items: items, onSelect: { _ in }) {
            Tag("Swift 6", tone: .info, preserveCase: true)
        }
        #expect(bar.componentDescriptor.atomicLevel == .molecule)
        #expect(bar.componentDescriptor.kind == .control)

        let simpleBar = BreadcrumbBar(items: items, onSelect: { _ in })
        #expect(simpleBar.componentDescriptor.atomicLevel == .molecule)

        for view in [AnyView(bar), AnyView(simpleBar)] {
            let renderer = ImageRenderer(
                content: view
                    .frame(width: 420)
                    .environment(\.adeTheme, .helms)
            )
            renderer.scale = 1
            let image = try #require(renderer.cgImage)
            #expect(image.height > 0)
        }
    }

    @Test func stepIndicatorClampingSummaryAndWideCompactRendering() throws {
        let titles = ["Choose Provider", "Configure Scope", "Verify & Finish"]
        let indicator = StepIndicator(titles: titles, current: 1)
        #expect(indicator.componentDescriptor.atomicLevel == .molecule)
        #expect(indicator.componentDescriptor.kind == .control)
        #expect(indicator.clampedCurrent == 1)
        #expect(indicator.compactSummary == "Step 2 of 3 · Configure Scope")

        let overflow = StepIndicator(titles: titles, current: 99)
        #expect(overflow.clampedCurrent == 2)
        #expect(overflow.compactSummary == "Step 3 of 3 · Verify & Finish")

        let underflow = StepIndicator(titles: titles, current: -5)
        #expect(underflow.clampedCurrent == 0)
        #expect(underflow.compactSummary == "Step 1 of 3 · Choose Provider")

        let empty = StepIndicator(titles: [], current: 0)
        #expect(empty.compactSummary == "Step 0 of 0")

        // Render both wide (full stepped track) and narrow (compact fallback)
        for width in [CGFloat(560), CGFloat(180)] {
            let renderer = ImageRenderer(
                content: indicator
                    .frame(width: width)
                    .environment(\.adeTheme, .helms)
            )
            renderer.scale = 1
            let image = try #require(renderer.cgImage)
            #expect(image.height > 0)
        }
    }

    @Test func toastCardDescriptorProgressSymbolAndRendering() throws {
        let actions = [
            ToastAction(id: "open", label: "Open Logs", isPrimary: true),
            ToastAction(id: "retry", label: "Retry"),
        ]
        let toast = ToastCard(
            tone: .success,
            title: "Build Completed",
            message: "WorkshopUI compiled with zero warnings.",
            sourceLabel: "swift-build",
            progress: 1.5,
            actions: actions,
            onAction: { _ in },
            onDismiss: {}
        )

        #expect(toast.componentDescriptor.atomicLevel == .molecule)
        #expect(toast.componentDescriptor.kind == .surface)
        #expect(toast.resolvedSymbol == "checkmark.circle")
        #expect(toast.clampedProgress == 1.0)
        #expect(toast.radius == \.sm)

        let customToast = ToastCard(
            tone: .warning,
            title: "Sync Delayed",
            message: "Waiting on network.",
            symbol: "wifi.exclamationmark",
            progress: -0.2,
            onAction: { _ in },
            onDismiss: {}
        )
        #expect(customToast.resolvedSymbol == "wifi.exclamationmark")
        #expect(customToast.clampedProgress == 0.0)

        for theme in ThemeTokens.all {
            let renderer = ImageRenderer(
                content: toast
                    .frame(width: 340)
                    .environment(\.adeTheme, theme)
            )
            renderer.scale = 1
            let image = try #require(renderer.cgImage)
            #expect(image.height > 0)
        }
    }

    @Test func dataTableDescriptorPriorityFilteringAndRendering() throws {
        let rows = (1...12).map { index in
            SampleRow(
                id: "row-\(index)",
                name: "Repository \(index)",
                status: index % 2 == 0 ? "Clean" : "Dirty",
                updated: "\(index)m ago"
            )
        }
        let columns: [DataTableColumn<SampleRow>] = [
            DataTableColumn(
                spec: TableColumnSpec(id: "name", title: "Name", minWidth: 160, priority: 3, isSortable: true)
            ) { row in
                Text(verbatim: row.name)
            },
            DataTableColumn(
                spec: TableColumnSpec(id: "status", title: "Status", minWidth: 100, priority: 2, isSortable: true)
            ) { row in
                Tag(row.status, tone: row.status == "Clean" ? .success : .warning)
            },
            DataTableColumn(
                spec: TableColumnSpec(id: "updated", title: "Updated", minWidth: 100, priority: 1, isSortable: false),
                alignment: .trailing
            ) { row in
                Text(verbatim: row.updated)
            },
        ]

        // Responsive priority filtering preserves original display order
        let wideCols = DataTable<SampleRow, EmptyState>.visibleColumns(
            from: columns,
            availableWidth: 420,
            columnSpacing: 12
        )
        #expect(wideCols.map(\.id) == ["name", "status", "updated"])

        let mediumCols = DataTable<SampleRow, EmptyState>.visibleColumns(
            from: columns,
            availableWidth: 280,
            columnSpacing: 12
        )
        #expect(mediumCols.map(\.id) == ["name", "status"])

        let narrowCols = DataTable<SampleRow, EmptyState>.visibleColumns(
            from: columns,
            availableWidth: 180,
            columnSpacing: 12
        )
        #expect(narrowCols.map(\.id) == ["name"])

        let table = DataTable(
            rows: rows,
            columns: columns,
            selectedID: "row-2",
            itemLabel: "repositories",
            sort: .constant(TableSortState(columnID: "name", direction: .ascending)),
            onSelect: { _ in }
        )
        #expect(table.componentDescriptor.atomicLevel == .organism)
        #expect(table.componentDescriptor.kind == .panel)

        let emptyTable = DataTable(
            rows: [SampleRow](),
            columns: columns,
            itemLabel: "repositories"
        )
        #expect(emptyTable.componentDescriptor.atomicLevel == .organism)

        for view in [AnyView(table), AnyView(emptyTable)] {
            let renderer = ImageRenderer(
                content: view
                    .frame(width: 480, height: 260)
                    .environment(\.adeTheme, .helms)
            )
            renderer.scale = 1
            let image = try #require(renderer.cgImage)
            #expect(image.width == 480)
            #expect(image.height == 260)
        }
    }
}
