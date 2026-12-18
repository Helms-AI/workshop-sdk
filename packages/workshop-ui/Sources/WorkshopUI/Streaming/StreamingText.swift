import SwiftUI
import UIBase
import WorkshopTheme

/// One stretch of streamed text at one opacity and height.
public struct StreamingTextRun: Sendable, Equatable {
    public let text: String
    public let opacity: Double
    /// How far below its resting place the run sits, in points. It reaches zero as the run finishes fading in.
    public let rise: Double

    public init(text: String, opacity: Double, rise: Double = 0) {
        self.text = text
        self.opacity = opacity
        self.rise = rise
    }
}

/// Turns a pacer's released text into runs: settled text at full opacity, then each recent word fading in,
/// with the last few words held lower while the stream is still arriving.
public enum StreamingTextRendering {
    /// The opacity of the last words while streaming, newest last.
    public static let leadingEdge: [Double] = [0.85, 0.7, 0.55]

    /// The runs to draw at `time`.
    /// - Parameters:
    ///   - pacer: The pacer that holds the released text.
    ///   - time: The current time on the pacer's clock.
    ///   - fadeDuration: How long a new word takes to reach full opacity. Zero draws plain text.
    ///   - riseDistance: How far below its place a new word starts before it rises in.
    public static func runs(
        for pacer: StreamPacer, at time: Double, fadeDuration: Double, riseDistance: Double = 0
    ) -> [StreamingTextRun] {
        guard fadeDuration > 0 else { return plain(pacer.released) }
        let recent = pacer.recentWords
        let recentUTF8 = recent.reduce(0) { $0 + $1.text.utf8.count }
        let settledEnd = pacer.released.utf8.index(
            pacer.released.endIndex,
            offsetBy: -min(recentUTF8, pacer.released.utf8.count)
        )
        let settled = String(pacer.released[..<settledEnd])
        let edge = pacer.isDrained ? [] : leadingEdge
        var runs = plain(settled)
        for (index, word) in recent.enumerated() {
            let fromEnd = recent.count - 1 - index
            let fade = min(max((time - word.releasedAt) / fadeDuration, 0), 1)
            let hold = fromEnd < edge.count ? edge[edge.count - 1 - fromEnd] : 1
            let run = StreamingTextRun(text: word.text, opacity: fade * hold, rise: riseDistance * (1 - fade))
            append(run, to: &runs)
        }
        return runs
    }

    /// Whether any word is still fading at `time`, or complete words are waiting for release.
    public static func isAnimating(_ pacer: StreamPacer, at time: Double, fadeDuration: Double) -> Bool {
        if pacer.phase != .stopped && !StreamPacer.words(in: pacer.pending, isFinal: pacer.phase == .finished).isEmpty {
            return true
        }
        guard let last = pacer.recentWords.last else { return false }
        return time - last.releasedAt < fadeDuration
    }

    private static func plain(_ text: String) -> [StreamingTextRun] {
        text.isEmpty ? [] : [StreamingTextRun(text: text, opacity: 1)]
    }

    private static func append(_ run: StreamingTextRun, to runs: inout [StreamingTextRun]) {
        if let last = runs.last, last.opacity == run.opacity, last.rise == run.rise {
            runs[runs.count - 1] = StreamingTextRun(text: last.text + run.text, opacity: last.opacity, rise: last.rise)
        } else {
            runs.append(run)
        }
    }
}

/// Streamed reply text: whole words arrive at a steady pace, fade in and rise 2pt into place, the newest words sit
/// lighter, and there is no cursor. Text stays selectable with its real spaces. Under Reduce Motion words appear without fading.
@available(macOS 14, *)
public struct StreamingText: InspectableComponent {
    private let text: String
    private let phase: StreamPhase
    private let onSettled: (@MainActor () -> Void)?
    @Environment(\.adeTheme) private var theme
    @Environment(\.adeTypography) private var typography
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var pacer: StreamPacer
    @State private var now: Double
    /// The instant that the pacer's clock counts from.
    @State private var origin: ContinuousClock.Instant
    @State private var tickLoopRunning = false

    /// - Parameters:
    ///   - text: Everything received so far. Pass the growing text; the view buffers what is new.
    ///   - phase: Streaming, finished or stopped.
    ///   - configuration: The pace.
    ///   - onSettled: Called once the stream has finished or stopped and every shown word has faded in.
    public init(
        text: String, phase: StreamPhase, configuration: StreamPacerConfiguration = .standard,
        onSettled: (@MainActor () -> Void)? = nil
    ) {
        self.init(text: text, phase: phase, pacer: StreamPacer(configuration: configuration), now: 0,
                  onSettled: onSettled)
    }

    init(text: String, phase: StreamPhase, pacer: StreamPacer, now: Double, onSettled: (@MainActor () -> Void)? = nil) {
        self.text = text
        self.phase = phase
        self.onSettled = onSettled
        _pacer = State(initialValue: pacer)
        _now = State(initialValue: now)
        _origin = State(initialValue: ContinuousClock.now - .seconds(now))
    }

    public var componentDescriptor: ComponentDescriptor {
        ComponentDescriptor(
            id: "streaming-text",
            name: "Streaming Text",
            atomicLevel: .molecule,
            kind: .control,
            properties: [
                ComponentProperty(name: "phase", value: "\(phase)"),
                ComponentProperty(name: "length", value: "\(text.count)"),
            ]
        )
    }

    public var componentBody: some View {
        let fade = reduceMotion ? 0 : theme.duration.base
        let runs = StreamingTextRendering.runs(
            for: pacer, at: now, fadeDuration: fade, riseDistance: reduceMotion ? 0 : theme.space.s0_5)
        Text(Self.attributed(runs, theme: theme))
            .font(theme.font(\.body, for: .chat, typography: typography))
            .lineSpacing(typography.chat.lineSpacing)
            // A lowered run grows the text's frame; give that space back so the transcript never jumps.
            .padding(.bottom, -Self.lowestRise(runs))
            .textSelection(.enabled)
            .frame(maxWidth: .infinity, alignment: .leading)
            .onChange(of: text, initial: true) {
                pacer.ingest(fullText: text)
                if !tickLoopRunning { tickLoopRunning = true }
            }
            .onChange(of: phase, initial: true) {
                apply(phase)
                if !tickLoopRunning { tickLoopRunning = true }
            }
            .task(id: tickLoopRunning) {
                guard tickLoopRunning else { return }
                await tick(fade: fade)
                if !Task.isCancelled { tickLoopRunning = false }
            }
    }

    nonisolated static func attributed(_ runs: [StreamingTextRun], theme: ThemeTokens) -> AttributedString {
        var result = AttributedString()
        for run in runs {
            var piece: AttributedString
            if run.opacity >= 0.999 && run.rise == 0 && Self.containsBalancedInlineMarkdown(run.text) {
                piece = StreamingProse.inline(run.text, theme: theme)
                piece.foregroundColor = theme.color(\.text100)
            } else {
                piece = AttributedString(run.text)
                piece.foregroundColor = theme.color(\.text100).opacity(run.opacity)
            }
            if run.rise > 0 {
                piece.baselineOffset = -run.rise
            }
            result += piece
        }
        return result
    }

    /// Returns true only when `text` contains inline Markdown markers (`\``, `**`, `_`) and every
    /// delimiter count is balanced so partial streaming tokens never flash half-parsed syntax.
    nonisolated static func containsBalancedInlineMarkdown(_ text: String) -> Bool {
        let backticks = text.reduce(0) { $0 + ($1 == "`" ? 1 : 0) }
        let hasBold = text.contains("**")
        let hasItalic = text.contains("*")
        guard backticks > 0 || hasBold || hasItalic else { return false }
        if backticks % 2 != 0 { return false }
        if hasBold {
            let boldCount = text.components(separatedBy: "**").count - 1
            if boldCount % 2 != 0 { return false }
        }
        return true
    }

    /// The largest rise among the runs, which is how much a lowered run grows the frame.
    nonisolated static func lowestRise(_ runs: [StreamingTextRun]) -> Double {
        runs.map(\.rise).max() ?? 0
    }

    private func apply(_ phase: StreamPhase) {
        switch phase {
        case .streaming: break
        case .finished: pacer.finish()
        case .stopped: pacer.stop()
        }
    }

    private func tick(fade: Double) async {
        repeat {
            let elapsed = origin.duration(to: .now)
            let seconds = Double(elapsed.components.seconds) + Double(elapsed.components.attoseconds) * 1e-18
            pacer.advance(to: seconds)
            now = seconds
            try? await Task.sleep(for: .milliseconds(16))
        } while !Task.isCancelled && StreamingTextRendering.isAnimating(pacer, at: now, fadeDuration: fade)
        if !Task.isCancelled && pacer.isDrained { onSettled?() }
    }
}

/// The motion of a shimmer: where its highlight sits at a moment.
public enum ShimmerPhase {
    /// The highlight's position from 0 to 1 at `time`, repeating every `period` seconds.
    public static func progress(at time: Double, period: Double) -> Double {
        guard period > 0 else { return 0 }
        let value = time.truncatingRemainder(dividingBy: period) / period
        return value < 0 ? value + 1 : value
    }

    /// The mask a shimmer sweeps across its content: clear at both ends and `solid` in the middle.
    /// `progress` places it, from just before the leading edge at 0 to just past the trailing edge at 1.
    static func sweep(at progress: Double, solid: Color) -> LinearGradient {
        LinearGradient(
            stops: [
                .init(color: .clear, location: 0),
                .init(color: solid, location: 0.5),
                .init(color: .clear, location: 1),
            ],
            startPoint: UnitPoint(x: progress * 2 - 1, y: 0.5),
            endPoint: UnitPoint(x: progress * 2, y: 0.5))
    }
}

/// "Thinking" with a slow highlight sweeping across its letters. Static under Reduce Motion.
@available(macOS 14, *)
public struct ThinkingLabel: InspectableComponent {
    private let text: String
    @Environment(\.adeTheme) private var theme
    @Environment(\.adeTypography) private var typography
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(_ text: String = "Thinking") {
        self.text = text
    }

    public var componentDescriptor: ComponentDescriptor {
        ComponentDescriptor(
            id: "thinking-label",
            name: "Thinking Label",
            atomicLevel: .atom,
            kind: .control,
            properties: [
                ComponentProperty(name: "text", value: text),
            ]
        )
    }

    public var componentBody: some View {
        if reduceMotion {
            label(progress: nil)
        } else {
            TimelineView(.animation) { context in
                label(progress: ShimmerPhase.progress(
                    at: context.date.timeIntervalSinceReferenceDate, period: theme.duration.wave))
            }
        }
    }

    private func label(progress: Double?) -> some View {
        Text(text)
            .font(theme.font(\.small, weight: .medium))
            .foregroundStyle(theme.color(\.text300))
            .overlay {
                if let progress {
                    Text(text)
                        .font(theme.font(\.small, weight: .medium))
                        .foregroundStyle(theme.color(\.text100))
                        .mask { ShimmerPhase.sweep(at: progress, solid: theme.color(\.text100)) }
                }
            }
            .accessibilityLabel(text)
    }
}
