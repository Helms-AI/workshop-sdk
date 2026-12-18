import Testing
@testable import WorkshopUI

struct StreamPacerTests {
    private static func words(_ count: Int) -> String {
        (1...count).map { "w\($0)" }.joined(separator: " ")
    }

    /// Advances in 60 Hz frames from `start` for `seconds`, returning the end time.
    private static func run(_ pacer: inout StreamPacer, from start: Double, seconds: Double) -> Double {
        let frames = Int(seconds * 60)
        for frame in 1...frames {
            pacer.advance(to: start + Double(frame) / 60)
        }
        return start + Double(frames) / 60
    }

    private static func releasedWordCount(_ pacer: StreamPacer) -> Int {
        pacer.released.split(whereSeparator: \.isWhitespace).count
    }

    @Test func releasesBetweenThirtyAndFortyFiveWordsPerSecond() {
        var pacer = StreamPacer()
        pacer.append(Self.words(400) + " ")
        pacer.advance(to: 0)
        let afterFirst = Self.releasedWordCount(pacer)
        #expect(afterFirst == 1)
        _ = Self.run(&pacer, from: 0, seconds: 2)
        let perSecond = Double(Self.releasedWordCount(pacer) - afterFirst) / 2
        #expect(perSecond >= 30 && perSecond <= 45)
    }

    @Test func smallBacklogMovesAtTheMinimumPace() {
        let configuration = StreamPacerConfiguration.standard
        #expect(configuration.wordsPerSecond(pendingWords: 3) == 30)
        #expect(configuration.wordsPerSecond(pendingWords: 40) == 40)
        #expect(configuration.wordsPerSecond(pendingWords: 500) == 45)
    }

    @Test func burstsAreSpreadOverTimeInsteadOfJumping() {
        var pacer = StreamPacer()
        pacer.advance(to: 0)
        pacer.append(Self.words(200) + " ")
        pacer.advance(to: 0.1)
        #expect(Self.releasedWordCount(pacer) <= 6)
        // A long idle gap must not bank credit for a later burst.
        var idle = StreamPacer()
        idle.advance(to: 0)
        idle.advance(to: 10)
        idle.append(Self.words(50) + " ")
        idle.advance(to: 10)
        #expect(Self.releasedWordCount(idle) == 1)
    }

    @Test func neverSplitsAWordThatIsStillArriving() {
        var pacer = StreamPacer()
        pacer.append("Hel")
        pacer.advance(to: 0)
        _ = Self.run(&pacer, from: 0, seconds: 1)
        #expect(pacer.released.isEmpty)
        pacer.append("lo wor")
        _ = Self.run(&pacer, from: 1, seconds: 1)
        #expect(pacer.released == "Hello")
        pacer.append("ld ")
        _ = Self.run(&pacer, from: 2, seconds: 1)
        #expect(pacer.released == "Hello world")
        #expect(pacer.pending == " ")
    }

    @Test func finishFlushesTheTrailingWordAndWhitespace() {
        var pacer = StreamPacer()
        pacer.append("Done here.\n")
        pacer.append("Last")
        pacer.advance(to: 0)
        _ = Self.run(&pacer, from: 0, seconds: 1)
        #expect(pacer.released == "Done here.")
        #expect(!pacer.isDrained)
        pacer.finish()
        _ = Self.run(&pacer, from: 1, seconds: 1)
        #expect(pacer.released == "Done here.\nLast")
        #expect(pacer.isDrained)
        pacer.append(" ignored")
        #expect(pacer.received == "Done here.\nLast")
    }

    @Test func finishReleasesTrailingWhitespaceWithTheLastWord() {
        #expect(StreamPacer.words(in: "a b  ", isFinal: true) == ["a", " b  "])
        #expect(StreamPacer.words(in: "  ", isFinal: true) == ["  "])
        #expect(StreamPacer.words(in: "  ", isFinal: false).isEmpty)
        #expect(StreamPacer.words(in: " a\n\tb c", isFinal: false) == [" a", "\n\tb"])
        #expect(StreamPacer.words(in: "", isFinal: true).isEmpty)
    }

    @Test func stopKeepsReleasedTextAndDropsTheBuffer() {
        var pacer = StreamPacer()
        pacer.append(Self.words(100) + " ")
        pacer.advance(to: 0)
        _ = Self.run(&pacer, from: 0, seconds: 0.5)
        let shown = pacer.released
        #expect(!shown.isEmpty)
        pacer.stop()
        #expect(pacer.phase == .stopped)
        #expect(pacer.isDrained)
        #expect(pacer.pending.isEmpty)
        #expect(pacer.advance(to: 5) == nil)
        #expect(pacer.flush(at: 5) == nil)
        pacer.append("more")
        pacer.finish()
        pacer.stop()
        #expect(pacer.released == shown)
        #expect(pacer.phase == .stopped)
    }

    @Test func preservesRealWhitespaceExactly() {
        let text = "Line one,  two\n\n\tindented — “quoted” 🙂 end "
        var pacer = StreamPacer()
        for character in text {
            pacer.append(String(character))
        }
        pacer.finish()
        pacer.advance(to: 0)
        _ = Self.run(&pacer, from: 0, seconds: 2)
        #expect(pacer.released == text)
        #expect(text.hasPrefix(pacer.released))
    }

    @Test func ingestBuffersOnlyNewTextAndRestartsOnReplacement() {
        var pacer = StreamPacer()
        #expect(pacer.ingest(fullText: "") == .unchanged)
        #expect(pacer.ingest(fullText: "Hello ") == .appended("Hello "))
        #expect(pacer.ingest(fullText: "Hello there ") == .appended("there "))
        #expect(pacer.ingest(fullText: "Hello there ") == .unchanged)
        pacer.advance(to: 0)
        #expect(pacer.released == "Hello")
        #expect(pacer.ingest(fullText: "Other text") == .restarted)
        #expect(pacer.released.isEmpty)
        #expect(pacer.received == "Other text")
    }

    @Test func flushReleasesEverythingAtOnce() {
        var pacer = StreamPacer()
        pacer.append(Self.words(30))
        #expect(pacer.flush(at: 0) == Self.words(29))
        pacer.finish()
        #expect(pacer.flush(at: 0) == " w30")
        #expect(pacer.flush(at: 0) == nil)
        #expect(pacer.isDrained)
    }

    @Test func remembersOnlyTheMostRecentWords() {
        var pacer = StreamPacer()
        pacer.append(Self.words(40) + " ")
        pacer.flush(at: 3)
        #expect(pacer.recentWords.count == StreamPacer.recentWordLimit)
        #expect(pacer.recentWords.last == StreamWord(text: " w40", releasedAt: 3))
    }

    @Test func configurationClampsInvalidRates() {
        let odd = StreamPacerConfiguration(minimumWordsPerSecond: 0, maximumWordsPerSecond: -5, catchUpSeconds: 0)
        #expect(odd.minimumWordsPerSecond == 1)
        #expect(odd.maximumWordsPerSecond == 1)
        #expect(odd.catchUpSeconds == 0.01)
        #expect(StreamPacer(configuration: odd).configuration == odd)
    }

    @Test func timeGoingBackwardsReleasesNothingExtra() {
        var pacer = StreamPacer()
        pacer.append(Self.words(10) + " ")
        pacer.advance(to: 5)
        let first = pacer.released
        pacer.advance(to: 1)
        #expect(pacer.released == first)
    }
}

struct StreamingTextRenderingTests {
    @Test func settledTextIsOneRunAndNewWordsFadeIn() {
        var pacer = StreamPacer()
        pacer.append("one two three four five six seven ")
        pacer.flush(at: 0)
        pacer.finish()
        pacer.flush(at: 1)
        let runs = StreamingTextRendering.runs(for: pacer, at: 1.125, fadeDuration: 0.25)
        #expect(runs.map(\.text).joined() == pacer.released)
        #expect(runs.first == StreamingTextRun(text: "one two three four five six seven", opacity: 1))
        #expect(runs.last == StreamingTextRun(text: " ", opacity: 0.5))
    }

    @Test func leadingEdgeHoldsTheLastWordsLowerWhileStreaming() {
        var pacer = StreamPacer()
        pacer.append("a b c d e ")
        pacer.flush(at: 0)
        let runs = StreamingTextRendering.runs(for: pacer, at: 10, fadeDuration: 0.2)
        #expect(runs.map(\.opacity) == [1, 0.85, 0.7, 0.55])
        #expect(runs.map(\.text) == ["a b", " c", " d", " e"])
        pacer.finish()
        pacer.flush(at: 10)
        let settled = StreamingTextRendering.runs(for: pacer, at: 20, fadeDuration: 0.2)
        #expect(settled == [StreamingTextRun(text: "a b c d e ", opacity: 1)])
    }

    @Test func newWordsRiseIntoPlaceAsTheyFade() {
        var pacer = StreamPacer()
        pacer.append("settled ")
        pacer.flush(at: 0)
        pacer.append("new ")
        pacer.finish()
        pacer.flush(at: 1)
        let runs = StreamingTextRendering.runs(for: pacer, at: 1.125, fadeDuration: 0.25, riseDistance: 2)
        #expect(runs == [StreamingTextRun(text: "settled", opacity: 1),
                         StreamingTextRun(text: " new ", opacity: 0.5, rise: 1)])
        #expect(StreamingText.lowestRise(runs) == 1)
        #expect(StreamingText.lowestRise([]) == 0)
        let attributed = StreamingText.attributed(runs, theme: .helms)
        #expect(attributed.runs.map(\.baselineOffset) == [nil, -1])
        let rested = StreamingTextRendering.runs(for: pacer, at: 5, fadeDuration: 0.25, riseDistance: 2)
        #expect(rested == [StreamingTextRun(text: "settled new ", opacity: 1)])
    }

    @Test func zeroFadeDrawsPlainText() {
        var pacer = StreamPacer()
        #expect(StreamingTextRendering.runs(for: pacer, at: 0, fadeDuration: 0).isEmpty)
        pacer.append("plain text ")
        pacer.flush(at: 0)
        #expect(StreamingTextRendering.runs(for: pacer, at: 0, fadeDuration: 0)
                == [StreamingTextRun(text: "plain text", opacity: 1)])
    }

    @Test func animatesWhileWordsAreDueOrFading() {
        var pacer = StreamPacer()
        #expect(!StreamingTextRendering.isAnimating(pacer, at: 0, fadeDuration: 0.2))
        pacer.append("partial")
        #expect(!StreamingTextRendering.isAnimating(pacer, at: 0, fadeDuration: 0.2))
        pacer.append(" ")
        #expect(StreamingTextRendering.isAnimating(pacer, at: 0, fadeDuration: 0.2))
        pacer.flush(at: 0)
        #expect(StreamingTextRendering.isAnimating(pacer, at: 0.1, fadeDuration: 0.2))
        #expect(!StreamingTextRendering.isAnimating(pacer, at: 0.3, fadeDuration: 0.2))
        pacer.stop()
        #expect(!StreamingTextRendering.isAnimating(pacer, at: 0.3, fadeDuration: 0.2))
    }

    @Test func shimmerProgressWrapsWithinItsPeriod() {
        #expect(ShimmerPhase.progress(at: 0, period: 2) == 0)
        #expect(ShimmerPhase.progress(at: 3, period: 2) == 0.5)
        #expect(ShimmerPhase.progress(at: -0.5, period: 2) == 0.75)
        #expect(ShimmerPhase.progress(at: 5, period: 0) == 0)
    }
}
