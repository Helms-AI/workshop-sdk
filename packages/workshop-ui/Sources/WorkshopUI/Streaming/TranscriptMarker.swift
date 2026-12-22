import SwiftUI
import UIBase
import WorkshopTheme

/// A thin line with a few words that marks a change between two parts of a conversation, such as "Plan mode".
@available(macOS 14, *)
public struct TranscriptMarker: InspectableComponent {
    private let text: String
    private let spoken: String
    @Environment(\.workshopTheme) private var theme

    /// - Parameters:
    ///   - text: The words between the two rules.
    ///   - accessibilityLabel: What assistive technology reads when the words alone say too little.
    public init(_ text: String, accessibilityLabel: String? = nil) {
        self.text = text
        spoken = accessibilityLabel ?? text
    }

    public var componentDescriptor: ComponentDescriptor {
        ComponentDescriptor(
            id: "molecule.transcript-marker", name: "TranscriptMarker", atomicLevel: .molecule, kind: .surface)
    }

    public var componentBody: some View {
        HStack(spacing: theme.space.s2_5) {
            Hairline().frame(minWidth: theme.space.s2)
            Text(verbatim: text)
                .font(theme.font(\.caption))
                .foregroundStyle(theme.color(\.text300))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .layoutPriority(1)
            Hairline().frame(minWidth: theme.space.s2)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
    }
}
