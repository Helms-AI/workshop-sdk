import SwiftUI
import UIBase
import WorkshopTheme

/// Slot-aware horizontal bar container that automatically propagates `slotContext`
/// and exposes leading, center, and trailing pluggable slot regions.
@available(macOS 14, *)
public struct SlotBar<Leading: View, CenterSlot: View, Trailing: View, TrailingSlot: View>: View {
    @Environment(\.workshopTheme) private var theme
    @Environment(\.slotContext) private var slotContext
    public let slotID: String
    @ViewBuilder public let leading: () -> Leading
    @ViewBuilder public let centerSlot: () -> CenterSlot
    @ViewBuilder public let trailing: () -> Trailing
    @ViewBuilder public let trailingSlot: () -> TrailingSlot

    public init(
        slotID: String,
        @ViewBuilder leading: @escaping () -> Leading,
        @ViewBuilder centerSlot: @escaping () -> CenterSlot,
        @ViewBuilder trailing: @escaping () -> Trailing,
        @ViewBuilder trailingSlot: @escaping () -> TrailingSlot
    ) {
        self.slotID = slotID
        self.leading = leading
        self.centerSlot = centerSlot
        self.trailing = trailing
        self.trailingSlot = trailingSlot
    }

    public var body: some View {
        HStack(spacing: theme.space.s2) {
            leading()
            Spacer(minLength: theme.space.s1)
            centerSlot()
            Spacer(minLength: theme.space.s1)
            trailing()
            trailingSlot()
        }
        .environment(\.slotContext, slotContext.child(slotID))
    }
}
