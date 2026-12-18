import AppKit
import SwiftUI
import Testing
import WorkshopContracts
@testable import WorkshopPanels

/// Drive the view's own accessibility tree in an offscreen window.
@MainActor
struct PanelInteractionTests {
    private func mount(_ content: some View) -> NSWindow {
        _ = NSApplication.shared
        let bounds = NSRect(x: 0, y: 0, width: 400, height: 600)
        let window = NSWindow(contentRect: bounds, styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        let host = NSHostingView(rootView: content
            .environment(\.accessibilityEnabled, true)
            .frame(width: bounds.width, height: bounds.height))
        host.frame = bounds
        window.contentView = host
        host.layoutSubtreeIfNeeded()
        host.displayIfNeeded()
        return window
    }

    /// SwiftUI exposes these AppKit selectors as optional Objective-C methods.
    private func find(_ label: String, in node: NSObject) -> NSObject? {
        let element = node as AnyObject
        if element.accessibilityLabel?() == label || element.accessibilityTitle?() == label {
            return node
        }
        for case let child as NSObject in element.accessibilityChildren?() ?? [] {
            if let match = find(label, in: child) { return match }
        }
        return nil
    }

    private func press(_ label: String, in window: NSWindow) throws {
        let root = try #require(window.contentView)
        let action = try #require(find(label, in: root), "Missing action \(label)") as AnyObject
        try #require(action.accessibilityPerformPress?() == true, "Cannot activate \(label)")
        root.layoutSubtreeIfNeeded()
    }

    @Test func controlsSendTypedInputsOnlyOnActivation() throws {
        var inputs: [PluginPanel.Input] = []
        let option = PluginPanel.Option(id: "review", label: "Review")
        let window = mount(VStack {
            PanelLeaf(.button("Apply")) { inputs.append($0) }
            PanelLeaf(.toggle("Include drafts", false)) { inputs.append($0) }
            PanelLeaf(.choice(prompt: "Stage", options: [option], action: "Advance")) { inputs.append($0) }
            PanelLeaf(.confirm("Delete…", question: "Delete draft?", verb: "Delete")) { inputs.append($0) }
        })
        defer { window.close() }
        #expect(inputs.isEmpty)
        try press("Apply", in: window)
        try press("Include drafts", in: window)
        try press("Advance", in: window)
        try press("Delete…", in: window)
        #expect(inputs == [.press, .change(true), .choose("review")])
        try press("Delete", in: window)
        #expect(inputs.last == .press)
        #expect(inputs.count == 4)
    }

    @Test func searchSelectionNeedsAnExplicitAction() throws {
        var inputs: [PluginPanel.Input] = []
        let option = PluginPanel.Option(id: "a", label: "Alex")
        let window = mount(PanelLeaf(.search(prompt: "Find", query: "", options: [option], action: "Choose")) {
            inputs.append($0)
        })
        defer { window.close() }
        try press("Alex", in: window)
        #expect(inputs.isEmpty)
        try press("Choose", in: window)
        #expect(inputs == [.choose("a")])
    }

    @Test func contactCanBeCancelledOrSentAsOneEvent() throws {
        let option = PanelSearchContractTests.ada
        var draft: PanelContactDraft?
        var inputs: [PluginPanel.Input] = []
        let binding = Binding(get: { draft }, set: { draft = $0 })
        let card = PanelCard(option: option, action: "Invite", draft: binding) { inputs.append($0) }
        let window = mount(card)
        defer { window.close() }
        try press("Message", in: window)
        #expect(draft?.option == option.id)
        #expect(draft?.kind == .message)
        #expect(inputs.isEmpty)
        let form = mount(card)
        defer { form.close() }
        try press("Cancel", in: form)
        #expect(draft == nil)
        #expect(inputs.isEmpty)
        draft = PanelContactDraft(option: option.id, kind: .mention, subject: "Status", body: "Ready?")
        let completed = mount(card)
        defer { completed.close() }
        try press("Post", in: completed)
        #expect(inputs == [.contact(option: option.id, kind: .mention, subject: "Status", body: "Ready?")])
        #expect(draft == nil)
    }
}

extension PanelInteractionTests {
    @Test func contactCanBeOpenedAndCancelledFromAPerson() throws {
        var inputs: [PluginPanel.Input] = []
        let window = mount(PanelLeaf(.person(PanelSearchContractTests.ada)) { inputs.append($0) })
        defer { window.close() }
        let root = try #require(window.contentView)
        window.recalculateKeyViewLoop()
        let contact = try #require(root.nextKeyView)
        try #require(window.makeFirstResponder(contact))
        root.layoutSubtreeIfNeeded()
        try press("Message Ada", in: window)
        try press("Cancel", in: window)
        #expect(inputs.isEmpty)
    }

    @Test func cancelSearchContactReturnsToTheSuggestion() throws {
        var inputs: [PluginPanel.Input] = []
        let option = PanelSearchContractTests.ada
        let window = mount(PanelLeaf(.search(prompt: "Find", query: "", options: [option], action: "Invite")) {
            inputs.append($0)
        })
        defer { window.close() }
        try press("Ada", in: window)
        try press("Message", in: window)
        try press("Cancel", in: window)
        #expect(inputs.isEmpty)
        try press("Invite", in: window)
        #expect(inputs == [.choose(option.id)])
    }
}

extension PanelInteractionTests {
    @Test func staleFormBindingCannotReopenOrEditAnotherDraft() throws {
        let saved = PanelContactDraft(option: "a", kind: .message, subject: "Review", body: "Hello")
        var active: PanelContactDraft? = saved
        let storage = Binding(get: { active }, set: { active = $0 })
        #expect(storage.contactDraft(for: "b") == nil)
        let form = try #require(storage.contactDraft(for: "a"))
        form.wrappedValue.body = "Updated"
        #expect(active?.body == "Updated")
        active = nil
        #expect(form.wrappedValue == saved)
        form.wrappedValue.subject = "Late edit"
        #expect(active == nil)
        for next in [PanelContactDraft(option: "a", kind: .mention), PanelContactDraft(option: "b", kind: .message)] {
            active = next
            #expect(form.wrappedValue == saved)
            form.wrappedValue.body = "Late edit"
            #expect(active == next)
        }
    }
}
