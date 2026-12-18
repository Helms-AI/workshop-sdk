import Foundation

/// How fast a stream pacer releases words.
public struct StreamPacerConfiguration: Sendable, Equatable {
    /// The slowest steady pace, in words per second.
    public let minimumWordsPerSecond: Double
    /// The fastest pace, used when a burst has built a backlog.
    public let maximumWordsPerSecond: Double
    /// How many seconds of backlog the pacer aims to clear at once. A larger value smooths bursts more.
    public let catchUpSeconds: Double

    /// 30 to 45 words per second, clearing a backlog over one second.
    public static let standard = StreamPacerConfiguration(
        minimumWordsPerSecond: 30, maximumWordsPerSecond: 45, catchUpSeconds: 1)

    /// Out-of-range values are clamped: rates to at least one word per second, the maximum to at least the minimum.
    public init(minimumWordsPerSecond: Double, maximumWordsPerSecond: Double, catchUpSeconds: Double) {
        let minimum = max(minimumWordsPerSecond, 1)
        self.minimumWordsPerSecond = minimum
        self.maximumWordsPerSecond = max(maximumWordsPerSecond, minimum)
        self.catchUpSeconds = max(catchUpSeconds, 0.01)
    }

    /// The pace for a backlog of `pendingWords` complete words.
    public func wordsPerSecond(pendingWords: Int) -> Double {
        min(max(Double(pendingWords) / catchUpSeconds, minimumWordsPerSecond), maximumWordsPerSecond)
    }
}

/// Where a stream is in its life.
public enum StreamPhase: String, Sendable, Equatable, CaseIterable {
    /// More text may arrive.
    case streaming
    /// No more text arrives; the pacer drains what it holds.
    case finished
    /// The person stopped the turn; buffered text is dropped and released text stays.
    case stopped
}

/// One released word with the time it was released, so a view can fade it in.
public struct StreamWord: Sendable, Equatable {
    /// The word with the whitespace that came before it, exactly as received.
    public let text: String
    /// The release time on the caller's clock, in seconds.
    public let releasedAt: Double

    public init(text: String, releasedAt: Double) {
        self.text = text
        self.releasedAt = releasedAt
    }
}

/// What feeding the pacer the whole text so far did.
public enum StreamIngest: Sendable, Equatable {
    /// The new text extended the old; the difference was buffered.
    case appended(String)
    /// Nothing new arrived.
    case unchanged
    /// The text no longer starts with what was received, so the pacer started over.
    case restarted
}

/// Buffers incoming text deltas and releases whole words at a smoothed pace.
///
/// The pacer is pure: the caller passes the time on every call. Released text is always an exact prefix of the
/// received text, so real spaces and line breaks survive and a word is never split.
public struct StreamPacer: Sendable, Equatable {
    /// How many recent words the pacer remembers for fading.
    public static let recentWordLimit = 16

    public let configuration: StreamPacerConfiguration
    /// Everything received so far.
    public private(set) var received = ""
    /// Everything released so far.
    public private(set) var released = ""
    /// The words released most recently, oldest first.
    public private(set) var recentWords: [StreamWord] = []
    public private(set) var phase: StreamPhase = .streaming
    private var releasedUTF8Count = 0
    private var credit: Double = 1
    private var lastTime: Double?

    public init(configuration: StreamPacerConfiguration = .standard) {
        self.configuration = configuration
    }

    /// Text received but not released. O(1) via tracked UTF-8 offset.
    public var pending: Substring {
        let start = received.utf8.index(received.startIndex, offsetBy: releasedUTF8Count)
        return received[start...]
    }

    /// Whether everything that will ever show has shown.
    public var isDrained: Bool {
        switch phase {
        case .stopped: true
        case .finished: pending.isEmpty
        case .streaming: false
        }
    }

    /// Adds a delta. Ignored after Stop or Finish.
    public mutating func append(_ delta: String) {
        guard phase == .streaming else { return }
        received += delta
    }

    /// Feeds the whole text so far and buffers only what is new.
    @discardableResult
    public mutating func ingest(fullText: String) -> StreamIngest {
        if fullText == received { return .unchanged }
        if fullText.utf8.count >= received.utf8.count && fullText.hasPrefix(received) {
            let start = fullText.utf8.index(fullText.startIndex, offsetBy: received.utf8.count)
            let delta = String(fullText[start...])
            append(delta)
            return .appended(delta)
        }
        self = StreamPacer(configuration: configuration)
        append(fullText)
        return .restarted
    }

    /// No more text will arrive. The trailing word becomes complete and drains at the same pace.
    public mutating func finish() {
        guard phase == .streaming else { return }
        phase = .finished
    }

    /// Stops at once. Text already released stays; buffered text is dropped.
    public mutating func stop() {
        guard phase != .stopped else { return }
        phase = .stopped
        received = released
    }

    /// Releases every buffered word at once, for example when the person scrolls away or turns animation off.
    @discardableResult
    public mutating func flush(at time: Double) -> String? {
        guard phase != .stopped else { return nil }
        let words = Self.words(in: pending, isFinal: phase == .finished)
        return release(words, at: time)
    }

    /// Moves the clock to `time` and releases the words now due. Returns the released text, or nil.
    @discardableResult
    public mutating func advance(to time: Double) -> String? {
        let elapsed = lastTime.map { max(0, time - $0) } ?? 0
        lastTime = time
        guard phase != .stopped else { return nil }
        let words = Self.words(in: pending, isFinal: phase == .finished)
        credit += configuration.wordsPerSecond(pendingWords: words.count) * elapsed
        let count = min(Int(credit), words.count)
        if count == words.count {
            credit = min(credit - Double(count), 1)
        } else {
            credit -= Double(count)
        }
        return release(Array(words.prefix(count)), at: time)
    }

    private mutating func release(_ words: [Substring], at time: Double) -> String? {
        guard !words.isEmpty else { return nil }
        let text = words.joined()
        released += text
        releasedUTF8Count += text.utf8.count
        recentWords.append(contentsOf: words.map { StreamWord(text: String($0), releasedAt: time) })
        recentWords.removeFirst(max(0, recentWords.count - Self.recentWordLimit))
        return text
    }

    /// Splits text into complete words. A word owns the whitespace before it and is complete once whitespace
    /// follows it. When `isFinal` is true the remainder, including trailing whitespace, completes the last word.
    public static func words(in text: Substring, isFinal: Bool) -> [Substring] {
        var words: [Substring] = []
        var start = text.startIndex
        var index = start
        var sawWord = false
        while index < text.endIndex {
            let isSpace = text[index].isWhitespace
            if isSpace && sawWord {
                words.append(text[start..<index])
                start = index
                sawWord = false
            } else if !isSpace {
                sawWord = true
            }
            index = text.index(after: index)
        }
        if isFinal && start < text.endIndex {
            if sawWord || words.isEmpty {
                words.append(text[start...])
            } else {
                let last = words.removeLast()
                words.append(text[last.startIndex...])
            }
        }
        return words
    }
}
