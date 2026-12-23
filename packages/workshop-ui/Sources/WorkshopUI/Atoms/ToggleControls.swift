import SwiftUI
import UIBase
import WorkshopTheme

/// Draws the label as given. The system's plain style dims all of a disabled label, which
/// would hide whether a locked control is on.
@available(macOS 14, *)
private struct ToggleButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
    }
}

/// Token-driven square switch toggle style.
@available(macOS 14, *)
public struct SwitchToggleStyle: ToggleStyle {
    public init() {}

    public func makeBody(configuration: Configuration) -> some View {
        SwitchToggleBody(configuration: configuration)
    }
}

@available(macOS 14, *)
extension ToggleStyle where Self == SwitchToggleStyle {
    /// Workshop square switch toggle style.
    public static var switchControl: SwitchToggleStyle {
        SwitchToggleStyle()
    }
}

@available(macOS 14, *)
private struct SwitchToggleBody: View {
    let configuration: ToggleStyleConfiguration
    @Environment(\.adeTheme) private var theme
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isHovered = false
    @FocusState private var isFocused: Bool

    var body: some View {
        Button {
            configuration.isOn.toggle()
        } label: {
            HStack(spacing: theme.space.s2) {
                configuration.label
                    .opacity(isEnabled ? 1 : Metrics.disabledOpacity)
                track
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(ToggleButtonStyle())
        .focused($isFocused)
        .onHover { isHovered = $0 }
        .workshopCursor(.pointingHand)
        .accessibilityAddTraits(.isToggle)
        .accessibilityValue(configuration.isOn ? "On" : "Off")
    }

    private var track: some View {
        // A dimmed accent hides the thumb, so a locked switch uses muted colours instead.
        let trackFill = configuration.isOn && isEnabled ? theme.colors.accent : theme.colors.bg300
        let borderColor: ThemeColor = {
            guard isEnabled else { return theme.colors.line300 }
            if configuration.isOn {
                return isHovered ? theme.colors.accentHover : theme.colors.accent
            }
            return isHovered ? theme.colors.accentText : theme.colors.line300
        }()
        let thumbFill: ThemeColor = if isEnabled {
            configuration.isOn ? theme.colors.onAccent : theme.colors.text200
        } else {
            theme.colors.text300
        }

        return ZStack(alignment: configuration.isOn ? .trailing : .leading) {
            Rectangle()
                .fill(trackFill.color)
                .surfaceBorder(borderColor)
            Rectangle()
                .fill(thumbFill.color)
                .frame(width: theme.size.mark, height: theme.size.mark)
                .padding(theme.space.s0_5)
        }
        .frame(width: theme.size.control, height: theme.size.kind)
        .focusRing(isFocused: isFocused)
        .animation(Motion.animation(\.fast, in: theme, reduceMotion: reduceMotion), value: configuration.isOn)
    }
}

/// Token-driven square 1px-bordered checkbox toggle style (never circular).
@available(macOS 14, *)
public struct CheckboxToggleStyle: ToggleStyle {
    public init() {}

    public func makeBody(configuration: Configuration) -> some View {
        CheckboxToggleBody(configuration: configuration)
    }
}

@available(macOS 14, *)
extension ToggleStyle where Self == CheckboxToggleStyle {
    /// Workshop square checkbox toggle style (avoids colliding with `SwiftUI.ToggleStyle.checkbox` on macOS).
    public static var checkboxControl: CheckboxToggleStyle {
        CheckboxToggleStyle()
    }
}

@available(macOS 14, *)
private struct CheckboxToggleBody: View {
    let configuration: ToggleStyleConfiguration
    @Environment(\.adeTheme) private var theme
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isHovered = false
    @FocusState private var isFocused: Bool

    var body: some View {
        Button {
            configuration.isOn.toggle()
        } label: {
            HStack(spacing: theme.space.s2) {
                box
                configuration.label
                    .opacity(isEnabled ? 1 : Metrics.disabledOpacity)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(ToggleButtonStyle())
        .focused($isFocused)
        .onHover { isHovered = $0 }
        .workshopCursor(.pointingHand)
        .accessibilityAddTraits(.isToggle)
        .accessibilityValue(configuration.isOn ? "Checked" : "Unchecked")
    }

    private var box: some View {
        // A dimmed accent hides the check mark, so a locked box uses muted colours instead.
        let fill = configuration.isOn && isEnabled ? theme.colors.accent : theme.colors.bg100
        let borderColor: ThemeColor = {
            guard isEnabled else { return theme.colors.line300 }
            if configuration.isOn {
                return theme.colors.accent
            }
            return isHovered ? theme.colors.accentText : theme.colors.line300
        }()

        return ZStack {
            Rectangle()
                .fill(fill.color)
                .surfaceBorder(borderColor)
            if configuration.isOn {
                Image(systemName: "checkmark")
                    .font(theme.font(\.axis, weight: .bold))
                    .foregroundStyle(theme.color(isEnabled ? \.onAccent : \.text300))
            }
        }
        .frame(width: theme.size.icon, height: theme.size.icon)
        .focusRing(isFocused: isFocused)
        .animation(Motion.animation(\.fast, in: theme, reduceMotion: reduceMotion), value: configuration.isOn)
    }
}

/// Control variant rendered by ``ToggleRow``.
@available(macOS 14, *)
public enum ToggleControlStyle: String, Sendable, CaseIterable, Equatable {
    case switchControl
    case checkbox
}

/// Labeled setting row with optional subtitle, optional disabled reason, and switch or checkbox control.
@available(macOS 14, *)
public struct ToggleRow: InspectableComponent {
    private let title: String
    private let subtitle: String?
    private let disabledReason: String?
    private let controlStyle: ToggleControlStyle
    @Binding private var isOn: Bool
    @Environment(\.adeTheme) private var theme

    public init(
        _ title: String,
        subtitle: String? = nil,
        isOn: Binding<Bool>,
        style: ToggleControlStyle = .switchControl,
        disabledReason: String? = nil
    ) {
        self.title = title
        self.subtitle = subtitle
        self._isOn = isOn
        self.controlStyle = style
        self.disabledReason = disabledReason
    }

    public var componentDescriptor: ComponentDescriptor {
        ComponentDescriptor(
            id: "toggle-row.\(TextInput.slug(title))",
            name: title,
            atomicLevel: .atom,
            kind: .control
        )
    }

    public var componentBody: some View {
        VStack(alignment: .leading, spacing: theme.space.s1) {
            switch controlStyle {
            case .switchControl:
                HStack(alignment: .center, spacing: theme.space.s3) {
                    labelStack
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Toggle(isOn: $isOn) {
                        EmptyView()
                    }
                    .toggleStyle(.switchControl)
                    .labelsHidden()
                    .accessibilityLabel(title)
                }
            case .checkbox:
                Toggle(isOn: $isOn) {
                    labelStack
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .toggleStyle(CheckboxToggleStyle())
                .accessibilityLabel(title)
            }

            if let disabledReason, !disabledReason.isEmpty {
                Text(verbatim: disabledReason)
                    .font(theme.font(\.caption))
                    .foregroundStyle(theme.color(\.text300))
            }
        }
        .padding(.vertical, theme.space.s1_5)
        .disabled(disabledReason != nil)
    }

    private var labelStack: some View {
        VStack(alignment: .leading, spacing: theme.space.s0_5) {
            Text(verbatim: title)
                .font(theme.font(\.small, weight: .medium))
                .foregroundStyle(theme.color(\.text100))
            if let subtitle, !subtitle.isEmpty {
                Text(verbatim: subtitle)
                    .font(theme.font(\.caption))
                    .foregroundStyle(theme.color(\.text200))
            }
        }
    }
}

/// Truthful capability row that renders `On · Protected` with a lock icon and inline explanation
/// instead of a misleading `Off` toggle for host-protected system capabilities.
@available(macOS 14, *)
public struct ProtectedCapabilityRow: InspectableComponent {
    public let title: String
    public let subtitle: String?
    public let state: ProtectedCapabilityState
    @Environment(\.adeTheme) private var theme

    public init(
        title: String,
        subtitle: String? = nil,
        state: ProtectedCapabilityState
    ) {
        self.title = title
        self.subtitle = subtitle
        self.state = state
    }

    /// Truthful status text displayed in the lock badge.
    public var statusText: String {
        switch (state.isEnabled, state.isProtected) {
        case (true, true): "On · Protected"
        case (false, true): "Off · Protected"
        case (true, false): "On"
        case (false, false): "Off"
        }
    }

    public var componentDescriptor: ComponentDescriptor {
        ComponentDescriptor(
            id: "protected-capability.\(TextInput.slug(title))",
            name: title,
            atomicLevel: .atom,
            kind: .control
        )
    }

    public var componentBody: some View {
        let toneStyle = theme.style(for: state.isEnabled ? .info : .neutral)
        VStack(alignment: .leading, spacing: theme.space.s1) {
            HStack(alignment: .center, spacing: theme.space.s3) {
                VStack(alignment: .leading, spacing: theme.space.s0_5) {
                    Text(verbatim: title)
                        .font(theme.font(\.small, weight: .medium))
                        .foregroundStyle(theme.color(\.text100))
                    if let subtitle, !subtitle.isEmpty {
                        Text(verbatim: subtitle)
                            .font(theme.font(\.caption))
                            .foregroundStyle(theme.color(\.text200))
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                HStack(spacing: theme.space.s1) {
                    if state.isProtected {
                        Image(systemName: "lock.fill")
                            .font(theme.font(\.axis, weight: .semibold))
                            .accessibilityHidden(true)
                    }
                    Text(verbatim: statusText)
                        .font(theme.monospaced(\.label, weight: .medium))
                        .lineLimit(1)
                }
                .foregroundStyle(toneStyle.foreground.color)
                .padding(.horizontal, theme.space.s2)
                .frame(height: theme.size.tag)
                .background(toneStyle.ground.color)
                .surfaceBorder(toneStyle.rule)
            }

            if let reason = state.reason, !reason.isEmpty {
                Text(verbatim: reason)
                    .font(theme.font(\.caption))
                    .foregroundStyle(theme.color(\.text300))
            }
        }
        .padding(.vertical, theme.space.s1_5)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(title)
        .accessibilityValue(accessibilitySummary)
    }

    private var accessibilitySummary: String {
        if let reason = state.reason, !reason.isEmpty {
            return "\(statusText). \(reason)"
        }
        return statusText
    }
}

#if DEBUG
#Preview("Toggle Controls") {
    ThemeGallery {
        VStack(alignment: .leading, spacing: 8) {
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
    }
}
#endif
