import SwiftUI
import UIBase
import WorkshopTheme

/// Short elapsed times: "0.4s", "12s", "2m 5s".
public enum ElapsedFormat {
    public static func short(seconds: Double) -> String {
        let value = max(seconds, 0)
        if value < 10 {
            return String(format: "%.1fs", value)
        }
        let whole = Int(value.rounded(.down))
        if whole < 60 { return "\(whole)s" }
        let minutes = whole / 60
        let rest = whole % 60
        return rest == 0 ? "\(minutes)m" : "\(minutes)m \(rest)s"
    }
}

/// The state of one worked step.
@available(macOS 14, *)
public enum WorkedStepStatus: Sendable, Equatable {
    case running
    case done(seconds: Double)
    case failed
    case stopped

    /// The light beside the step.
    public var light: StatusLightState {
        switch self {
        case .running: .busy
        case .done: .ok
        case .failed: .fail
        case .stopped: .neutral
        }
    }

    /// The word beside the light.
    public var word: String {
        switch self {
        case .running: "running"
        case .done(let seconds): ElapsedFormat.short(seconds: seconds)
        case .failed: "failed"
        case .stopped: "stopped"
        }
    }
}

/// One tool step, such as "Read TagPath.swift" or "Ran make check".
@available(macOS 14, *)
public struct WorkedStep: Identifiable, Sendable, Equatable {
    public let id: String
    public let title: String
    public let status: WorkedStepStatus

    public init(id: String, title: String, status: WorkedStepStatus) {
        self.id = id
        self.title = title
        self.status = status
    }
}

/// The title of a worked-steps group.
@available(macOS 14, *)
public enum WorkedStepsSummary {
    /// "Working for 4s" while any step runs, then "Worked for 12s".
    public static func title(steps: [WorkedStep], elapsedSeconds: Double) -> String {
        let verb = steps.contains { $0.status == .running } ? "Working" : "Worked"
        return "\(verb) for \(ElapsedFormat.short(seconds: elapsedSeconds))"
    }
}

/// A collapsible group of step rows under "Worked for Ns". The caller collapses it when the answer starts.
@available(macOS 14, *)
public struct WorkedSteps: InspectableComponent {
    private let steps: [WorkedStep]
    private let elapsedSeconds: Double
    @Binding private var isExpanded: Bool
    @Environment(\.adeTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(steps: [WorkedStep], elapsedSeconds: Double, isExpanded: Binding<Bool>) {
        self.steps = steps
        self.elapsedSeconds = elapsedSeconds
        _isExpanded = isExpanded
    }

    public var componentDescriptor: ComponentDescriptor {
        ComponentDescriptor(
            id: "worked-steps",
            name: "Worked Steps",
            atomicLevel: .organism,
            kind: .panel,
            properties: [
                ComponentProperty(name: "steps", value: "\(steps.count)"),
                ComponentProperty(name: "isExpanded", value: isExpanded ? "true" : "false"),
            ]
        )
    }

    public var componentBody: some View {
        VStack(alignment: .leading, spacing: theme.space.s1) {
            Button { toggle() } label: {
                HStack(spacing: theme.space.s1_5) {
                    Image(systemName: "chevron.right")
                        .rotationEffect(.degrees(isExpanded ? 90 : 0))
                        .accessibilityHidden(true)
                    Text(WorkedStepsSummary.title(steps: steps, elapsedSeconds: elapsedSeconds))
                }
                .font(theme.font(\.caption, weight: .medium))
                .foregroundStyle(theme.color(\.text300))
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityValue(isExpanded ? "Expanded" : "Collapsed")
            if isExpanded {
                VStack(alignment: .leading, spacing: theme.space.s0_5) {
                    ForEach(steps) { step in
                        HStack(spacing: theme.space.s2) {
                            Text(step.title)
                                .font(theme.font(\.small))
                                .foregroundStyle(theme.color(\.text200))
                                .lineLimit(1)
                                .truncationMode(.middle)
                                .textSelection(.enabled)
                            Spacer(minLength: theme.space.s2)
                            StatusLight(state: step.status.light, word: step.status.word)
                        }
                        .frame(minHeight: theme.size.controlXs)
                        .transition(.opacity)
                    }
                }
                .padding(.leading, theme.space.s4)
                .transition(.opacity)
            }
        }
        .animation(Motion.animation(\.base, in: theme, reduceMotion: reduceMotion), value: isExpanded)
        .animation(Motion.animation(\.base, in: theme, reduceMotion: reduceMotion), value: steps)
    }

    private func toggle() {
        isExpanded.toggle()
    }
}
