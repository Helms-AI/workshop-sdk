import SwiftUI
import UIBase
import WorkshopTheme

/// A single dock that keeps panes mounted as its content changes between a pane and tabs.
public struct DockPaneGroup<ID: Hashable & Sendable, Content: View>: InspectableComponent {
    private let label: String
    private let group: DockGroup<ID>
    private let title: (ID) -> String
    private let select: (ID) -> Void
    private let content: (ID) -> Content

    /// The host supplies pane identities, localized titles, selection handling and pane contents.
    public init(
        _ label: String,
        group: DockGroup<ID>,
        title: @escaping (ID) -> String,
        select: @escaping (ID) -> Void,
        @ViewBuilder content: @escaping (ID) -> Content
    ) {
        self.label = label
        self.group = group
        self.title = title
        self.select = select
        self.content = content
    }

    public var componentDescriptor: ComponentDescriptor {
        ComponentDescriptor(
            id: "template.dock-pane-group.\(TextInput.slug(label))",
            name: label, atomicLevel: .template, kind: .surface
        )
    }

    @Environment(\.workshopTheme) private var theme
    @FocusState private var focusedTab: ID?

    public var componentBody: some View {
        VStack(spacing: 0) {
            if group.showsTabs {
                tabs
                Hairline(.horizontal)
            }
            ZStack(alignment: .topLeading) {
                ForEach(group.items, id: \.self) { id in
                    let active = id == group.selection
                    content(id)
                        .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity, alignment: .topLeading)
                        .opacity(active ? 1 : 0)
                        .disabled(!active)
                        .allowsHitTesting(active)
                        .accessibilityHidden(!active)
                        .transformEnvironment(\.inspectionHook) { hook in
                            if !active { hook = nil }
                        }
                }
            }
            .clipped()
            .contentShape(Rectangle())
        }
    }

    private var tabs: some View {
        ScrollViewReader { scroll in
            ScrollView(.horizontal) {
                HStack(spacing: 0) {
                    ForEach(group.items, id: \.self) { id in
                        SegmentButton(
                            option: SegmentOption(id, label: title(id)),
                            isPressed: id == group.selection
                        ) {
                            select(id)
                        }
                        .fixedSize()
                        .focused($focusedTab, equals: id)
                        .onKeyPress(.leftArrow) { step(from: id, by: -1) }
                        .onKeyPress(.rightArrow) { step(from: id, by: 1) }
                        .id(id)
                    }
                }
            }
            .scrollIndicators(.hidden)
            .frame(height: theme.size.controlSm)
            .background(theme.color(\.bg100))
            .accessibilityElement(children: .contain)
            .accessibilityLabel(label)
            .onChange(of: group, initial: true) { _, next in
                if let selection = next.selection {
                    scroll.scrollTo(selection, anchor: .center)
                }
            }
        }
    }

    private func step(from id: ID, by offset: Int) -> KeyPress.Result {
        guard let index = group.items.firstIndex(of: id) else { return .ignored }
        let count = group.items.count
        let next = group.items[(index + offset + count) % count]
        focusedTab = next
        select(next)
        return .handled
    }
}
