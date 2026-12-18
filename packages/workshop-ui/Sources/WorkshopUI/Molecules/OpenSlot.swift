import SwiftUI
import UIBase
import WorkshopTheme

/// Styled open extension slot backed by `UIBase.OpenSlotPrimitive`.
///
/// Renders mounted `SlotContributionItem` chips in normal mode, an interactive `+` trigger
/// or active `SlotDraftItem` preview in Developer Mode, or a dashed outline in Debug Mode.
@available(macOS 14, *)
public struct OpenSlot: View {
    public let slotID: String
    public let label: String
    public let axis: OpenSlotAxis

    @Environment(\.workshopTheme) private var theme
    @Environment(\.inspectionHook) private var inspectionHook
    @Environment(\.slotContributions) private var slotContributions
    @State private var isHovered = false

    public init(slotID: String, label: String, axis: OpenSlotAxis = .horizontal) {
        self.slotID = slotID
        self.label = label
        self.axis = axis
    }

    private var contributions: [SlotContributionItem] {
        slotContributions[slotID] ?? []
    }

    public var body: some View {
        let mode = OpenSlotPrimitive.resolve(
            slotID: slotID,
            contributions: contributions,
            hook: inspectionHook
        )
        switch mode {
        case .contributions(let items):
            contributionsView(items)
                .slotChild(slotID)
        case .developerDraft(let draft):
            developerDraftView(draft)
                .slotChild(slotID)
        case .developerTrigger:
            developerTriggerView
                .slotChild(slotID)
        case .debugOutline:
            debugOutlineView
                .slotChild(slotID)
        case .hidden:
            EmptyView()
        }
    }

    @ViewBuilder
    private func contributionsView(_ items: [SlotContributionItem]) -> some View {
        switch axis {
        case .horizontal:
            HStack(spacing: theme.space.s1_5) {
                ForEach(items) { item in
                    contributionChip(item)
                }
            }
        case .vertical:
            VStack(alignment: .leading, spacing: theme.space.s1_5) {
                ForEach(items) { item in
                    contributionChip(item)
                }
            }
        }
    }

    private func contributionChip(_ item: SlotContributionItem) -> some View {
        HStack(spacing: theme.space.s1) {
            StatusLightMark(state: .live)
            Text(item.title)
                .font(theme.font(\.caption, weight: .medium))
                .foregroundStyle(theme.color(\.text100))
                .lineLimit(1)
        }
        .padding(.horizontal, theme.space.s2)
        .frame(minHeight: theme.size.tag)
        .background(theme.color(\.bg200))
        .surfaceBorder(theme.colors.line200)
        .help(item.summary.isEmpty ? item.sourceProvider : "\(item.summary) (\(item.sourceProvider))")
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(item.title) from \(item.sourceProvider)")
    }

    private func developerDraftView(_ draft: SlotDraftItem) -> some View {
        let tone: Tone = draft.isReady ? .success : .accent
        let style = theme.style(for: tone)
        return Button {
            inspectionHook?.onSelectOpenSlot(slotID)
        } label: {
            HStack(spacing: theme.space.s1_5) {
                StatusLightMark(state: draft.isReady ? .ok : .busy)
                Text(draft.title)
                    .font(theme.monospaced(\.label, weight: .semibold))
                    .foregroundStyle(style.foreground.color)
                    .lineLimit(1)
            }
            .padding(.horizontal, theme.space.s2)
            .frame(minHeight: theme.size.controlXs)
            .background(style.ground.color)
            .surfaceBorder(style.rule, dashed: !draft.isReady)
        }
        .buttonStyle(.plain)
        .help(draft.summary)
        .accessibilityLabel("Draft in \(label): \(draft.title)")
    }

    private var developerTriggerView: some View {
        Button {
            inspectionHook?.onSelectOpenSlot(slotID)
        } label: {
            HStack(spacing: theme.space.s1) {
                Image(systemName: "plus")
                    .font(theme.font(\.axis, weight: .bold))
                Text(label)
                    .font(theme.monospaced(\.label, weight: .medium))
                    .lineLimit(1)
            }
            .foregroundStyle(isHovered ? theme.color(\.accentText) : theme.color(\.text300))
            .padding(.horizontal, theme.space.s2)
            .frame(minHeight: theme.size.controlXs)
            .background(isHovered ? theme.color(\.accentSoft) : theme.color(\.bg200).opacity(0.6))
            .surfaceBorder(isHovered ? theme.colors.accent : theme.colors.line300, dashed: true)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .accessibilityLabel("Add contribution to \(label)")
    }

    private var debugOutlineView: some View {
        HStack(spacing: theme.space.s1) {
            Text(AtomicLevel.slot.shortLabel)
                .font(theme.monospaced(\.axis, weight: .bold))
                .foregroundStyle(theme.color(\.accentText))
            Text(slotID)
                .font(theme.monospaced(\.axis))
                .foregroundStyle(theme.color(\.text300))
                .lineLimit(1)
        }
        .padding(.horizontal, theme.space.s1_5)
        .frame(minHeight: theme.size.tag)
        .background(theme.color(\.accentSoft).opacity(0.4))
        .surfaceBorder(theme.colors.accent, dashed: true)
        .accessibilityLabel("Open slot \(label)")
    }
}
