import SwiftUI
import UIBase
import WorkshopTheme

/// A small quiet button that copies one value and confirms with "Copied" in place.
@available(macOS 14, *)
public struct CopyButton: InspectableComponent {
    private let value: String
    private let title: String
    private let accessibilityName: String
    private let clipboard: any ClipboardWriting
    @Environment(\.workshopTheme) private var theme
    @State private var isCopied: Bool

    /// - Parameters:
    ///   - value: The exact text to copy.
    ///   - title: The idle label.
    ///   - accessibilityName: What is copied, for the accessible label "Copy <name>".
    ///   - clipboard: Where the value goes.
    public init(
        value: String, title: String = "Copy", accessibilityName: String,
        clipboard: any ClipboardWriting = SystemClipboard()
    ) {
        self.init(
            value: value, title: title, accessibilityName: accessibilityName, clipboard: clipboard,
            isCopied: false)
    }

    init(value: String, title: String, accessibilityName: String, clipboard: any ClipboardWriting, isCopied: Bool) {
        self.value = value
        self.title = title
        self.accessibilityName = accessibilityName
        self.clipboard = clipboard
        _isCopied = State(initialValue: isCopied)
    }

    /// The words shown after a copy.
    public static let copiedTitle = "Copied"

    public var componentDescriptor: ComponentDescriptor {
        ComponentDescriptor(
            id: "atom.copy-button.\(TextInput.slug(accessibilityName))",
            name: "CopyButton",
            atomicLevel: .atom,
            kind: .control,
            properties: [
                ComponentProperty(name: "title", value: title, group: "content"),
                ComponentProperty(name: "copied", value: isCopied ? "true" : "false", group: "state"),
                ComponentProperty(name: "available", value: clipboard.isAvailable ? "true" : "false", group: "state"),
            ]
        )
    }

    public var componentBody: some View {
        Button(isCopied ? Self.copiedTitle : title) { copy() }
            .buttonStyle(.workshop(.quiet, size: .small))
            .disabled(!clipboard.isAvailable)
            .help(clipboard.isAvailable ? "Copy \(accessibilityName)" : "Clipboard unavailable")
            .accessibilityLabel("Copy \(accessibilityName)")
            .accessibilityValue(isCopied ? Self.copiedTitle : "")
            .task(id: isCopied) { await settle() }
    }

    private func copy() {
        guard clipboard.isAvailable else { return }
        clipboard.write(value)
        isCopied = true
    }

    private func settle() async {
        guard isCopied else { return }
        try? await Task.sleep(for: .seconds(theme.duration.pulse))
        isCopied = false
    }
}
