import SwiftUI
import WorkshopTheme

/// What one stretch of code is, for colouring.
enum CodeTokenKind: String, Sendable, Equatable, CaseIterable {
    case plain, keyword, string, comment, number, type

    /// The theme role that draws this kind. Each role reads at 4.5:1 or better on the code ground, `bg-000`,
    /// in every shipped theme.
    func color(in theme: ThemeTokens) -> ThemeColor {
        switch self {
        case .plain: theme.colors.text100
        case .keyword: theme.colors.info
        case .string: theme.colors.success
        case .comment: theme.colors.text300
        case .number: theme.colors.warning
        case .type: theme.colors.prMerged
        }
    }
}

/// One stretch of code of one kind. Joined in order, the tokens give the code back unchanged.
struct CodeToken: Sendable, Equatable {
    let text: String
    let kind: CodeTokenKind
}

/// Colours code by its fence language. The same code and language always give the same tokens.
///
/// It is a lexer, not a parser: it knows words, strings, comments and numbers, and nothing about structure.
/// A language it does not know, and code over ``byteLimit``, stays plain.
enum CodeHighlighter {
    /// The largest code, in UTF-8 bytes, that is coloured.
    static let byteLimit = 60_000

    /// The tokens of `code` in the language a fence names, such as "swift" or "ts".
    static func tokens(in code: String, language: String) -> [CodeToken] {
        guard !code.isEmpty else { return [] }
        guard code.utf8.count <= byteLimit, let grammar = CodeGrammar.named(language) else {
            return [CodeToken(text: code, kind: .plain)]
        }
        var lexer = CodeLexer(bytes: Array(code.utf8), grammar: grammar)
        return lexer.run()
    }

    /// The tokens as one text, each in its kind's theme colour.
    static func attributed(_ tokens: [CodeToken], theme: ThemeTokens) -> AttributedString {
        var result = AttributedString()
        for token in tokens {
            var piece = AttributedString(token.text)
            piece.foregroundColor = token.kind.color(in: theme).color
            result += piece
        }
        return result
    }
}

/// How a quote mark reads in a language.
enum CodeQuote: Sendable, Equatable {
    /// Punctuation, such as an apostrophe in Swift.
    case none
    /// A string where a backslash escapes the next character.
    case escaped
    /// A string with no escapes, such as a shell single quote or a Go raw string.
    case literal
    /// One character or one escape, as in C or Rust. Anything else is punctuation, such as a Rust lifetime.
    case character
}

/// The marks that open and close a block comment.
struct CodeCommentPair: Sendable, Equatable {
    let open: [UInt8]
    let close: [UInt8]

    init(_ open: String, _ close: String) {
        self.open = Array(open.utf8)
        self.close = Array(close.utf8)
    }
}

/// What the lexer looks for in one language family. A grammar is data; the lexer is shared.
struct CodeGrammar: Sendable, Equatable {
    var keywords: Set<String> = []
    /// Built-in type names.
    var types: Set<String> = []
    var lineComments: [[UInt8]] = []
    var blockComment: CodeCommentPair?
    /// The comment mark counts only at a line start or after a space, as `#` does in shell and YAML.
    var commentNeedsSpace = false
    var singleQuote = CodeQuote.none
    /// Backtick strings may span lines.
    var backtick = CodeQuote.none
    /// Three quotes open a string that may span lines.
    var tripleQuotes = false
    /// A word that starts with a capital letter is a type.
    var capitalizedTypes = false
    /// Keywords and types match in any letter case, as in SQL.
    var foldsCase = false
    /// `@name` is a keyword: an attribute, annotation or decorator.
    var attributes = false
    /// `#name` is a keyword: a compiler directive or macro.
    var directives = false
    /// A dash continues a word, and a keyword counts only between spaces or statement marks. Shell and YAML.
    var dashedWords = false
    /// The mark that ends a bare key at the start of a line: `:` in YAML, `=` in TOML.
    var keySeparator: UInt8?
    /// A quoted string followed by `:` is a key, as in JSON.
    var keyedStrings = false

    /// The grammar for a fence's info string, or nil for a language that stays plain.
    ///
    /// Only the first word counts, so "swift title=Tags.swift" and "js{1,3}" resolve to their language.
    static func named(_ fenceInfo: String) -> CodeGrammar? {
        let name = fenceInfo.drop { $0 == " " }.prefix { !" \t{,:".contains($0) }.lowercased()
        return aliases[name]
    }

    private static func words(_ list: String) -> Set<String> {
        Set(list.split(separator: " ").map(String.init))
    }

    private static func marks(_ list: String...) -> [[UInt8]] {
        list.map { Array($0.utf8) }
    }

    private static let slashComments = CodeCommentPair("/*", "*/")

    static let swift = CodeGrammar(
        keywords: words("""
            actor any as associatedtype async await break case catch class continue default defer deinit didSet do \
            else enum extension fallthrough false fileprivate final for func get guard if import in indirect init \
            inout internal is isolated lazy let mutating nil nonisolated nonmutating open override private protocol \
            public repeat required rethrows return self Self set some static struct subscript super switch throw \
            throws true try typealias unowned var weak where while willSet
            """),
        lineComments: marks("//"), blockComment: slashComments, tripleQuotes: true, capitalizedTypes: true,
        attributes: true, directives: true)

    static let javascript = CodeGrammar(
        keywords: words("""
            as async await break case catch class const continue debugger default delete do else export extends \
            false finally for from function if import in instanceof let new null of return static super switch this \
            throw true try typeof undefined var void while with yield
            """),
        lineComments: marks("//"), blockComment: slashComments, singleQuote: .escaped, backtick: .escaped,
        capitalizedTypes: true, attributes: true)

    static let typescript: CodeGrammar = {
        var grammar = javascript
        grammar.keywords.formUnion(words("""
            abstract declare enum implements infer interface is keyof namespace override private protected public \
            readonly satisfies type
            """))
        grammar.types = words("any bigint boolean never number object string symbol unknown")
        return grammar
    }()

    static let python = CodeGrammar(
        keywords: words("""
            False None True and as assert async await break class cls continue def del elif else except finally \
            for from global if import in is lambda nonlocal not or pass raise return self try while with yield
            """),
        types: words("bool bytes dict float int list set str tuple"),
        lineComments: marks("#"), singleQuote: .escaped, tripleQuotes: true, capitalizedTypes: true,
        attributes: true)

    static let shell = CodeGrammar(
        keywords: words("""
            break case continue declare do done elif else esac exit export fi for function if in local readonly \
            return select source then typeset unset until while
            """),
        lineComments: marks("#"), commentNeedsSpace: true, singleQuote: .literal, dashedWords: true)

    static let json = CodeGrammar(
        keywords: words("true false null"), lineComments: marks("//"), blockComment: slashComments,
        keyedStrings: true)

    static let yaml = CodeGrammar(
        keywords: words("true false null yes no on off"), lineComments: marks("#"), commentNeedsSpace: true,
        singleQuote: .literal, dashedWords: true, keySeparator: UInt8(ascii: ":"), keyedStrings: true)

    static let toml = CodeGrammar(
        keywords: words("true false"), lineComments: marks("#"), singleQuote: .literal, tripleQuotes: true,
        keySeparator: UInt8(ascii: "="))

    static let go = CodeGrammar(
        keywords: words("""
            break case chan const continue default defer else fallthrough false for func go goto if import \
            interface iota map nil package range return select struct switch true type var
            """),
        types: words("""
            any bool byte complex128 complex64 error float32 float64 int int16 int32 int64 int8 rune string uint \
            uint16 uint32 uint64 uint8 uintptr
            """),
        lineComments: marks("//"), blockComment: slashComments, singleQuote: .character, backtick: .literal)

    static let rust = CodeGrammar(
        keywords: words("""
            as async await break const continue crate dyn else enum extern false fn for if impl in let loop match \
            mod move mut pub ref return self Self static struct super trait true type unsafe use where while
            """),
        types: words("bool char f32 f64 i128 i16 i32 i64 i8 isize str u128 u16 u32 u64 u8 usize"),
        lineComments: marks("//"), blockComment: slashComments, singleQuote: .character, capitalizedTypes: true)

    static let c = CodeGrammar(
        keywords: words("""
            auto break case catch class const constexpr continue default delete do else enum explicit extern false \
            for friend goto if inline namespace new nil noexcept nullptr operator override private protected public \
            return self sizeof static struct super switch template this throw true try typedef typename union using \
            virtual volatile while
            """),
        types: words("""
            bool char double float id int int16_t int32_t int64_t int8_t long short signed size_t uint16_t \
            uint32_t uint64_t uint8_t unsigned void
            """),
        lineComments: marks("//"), blockComment: slashComments, singleQuote: .character, capitalizedTypes: true,
        attributes: true, directives: true)

    static let java = CodeGrammar(
        keywords: words("""
            abstract assert break case catch class const continue default do else enum extends false final finally \
            for goto if implements import instanceof interface native new null package private protected public \
            record return sealed static super switch synchronized this throw throws transient true try var volatile \
            while yield
            """),
        types: words("boolean byte char double float int long short void"),
        lineComments: marks("//"), blockComment: slashComments, singleQuote: .character, tripleQuotes: true,
        capitalizedTypes: true, attributes: true)

    static let kotlin = CodeGrammar(
        keywords: words("""
            abstract as break by catch class companion const constructor continue data do else enum false final \
            finally for fun if import in init inline interface internal is lateinit null object open operator \
            override package private protected public return sealed super suspend this throw true try typealias \
            val var when while
            """),
        lineComments: marks("//"), blockComment: slashComments, singleQuote: .character, tripleQuotes: true,
        capitalizedTypes: true, attributes: true)

    static let csharp = CodeGrammar(
        keywords: words("""
            abstract as async await base break case catch checked class const continue default delegate do else \
            enum event explicit extern false finally fixed for foreach get goto if implicit in interface internal \
            is lock namespace new null operator out override params private protected public readonly record ref \
            return sealed set sizeof stackalloc static struct switch this throw true try typeof unchecked unsafe \
            using var virtual volatile while yield
            """),
        types: words("bool byte char decimal double float int long object sbyte short string uint ulong ushort void"),
        lineComments: marks("//"), blockComment: slashComments, singleQuote: .character, capitalizedTypes: true,
        directives: true)

    static let ruby = CodeGrammar(
        keywords: words("""
            alias and begin break case class def do else elsif end ensure false for if in module next nil not or \
            redo rescue retry return self super then true undef unless until when while yield
            """),
        lineComments: marks("#"), singleQuote: .escaped, capitalizedTypes: true)

    static let sql = CodeGrammar(
        keywords: words("""
            add all alter and as asc begin between by case check column commit constraint create cross database \
            default delete desc distinct drop else end exists foreign from full group having if in index inner \
            insert into is join key left like limit not null offset on or order outer primary references returning \
            right rollback select set table then union unique update values view when where with
            """),
        types: words("""
            bigint boolean char date decimal double float int integer json numeric real serial smallint text time \
            timestamp uuid varchar
            """),
        lineComments: marks("--"), blockComment: slashComments, singleQuote: .literal, foldsCase: true)

    /// Fence names, in lower case, and the grammar each resolves to.
    private static let aliases: [String: CodeGrammar] = {
        let families: [(names: String, grammar: CodeGrammar)] = [
            ("swift", swift),
            ("js javascript jsx mjs cjs node", javascript),
            ("ts typescript tsx mts cts", typescript),
            ("py python python3", python),
            ("sh bash zsh shell ksh", shell),
            ("json jsonc json5 jsonl ndjson", json),
            ("yaml yml", yaml),
            ("toml ini env dotenv properties", toml),
            ("go golang", go),
            ("rust rs", rust),
            ("c h cpp c++ cc cxx hpp objc objective-c objectivec m mm", c),
            ("java", java),
            ("kotlin kt kts", kotlin),
            ("cs csharp c#", csharp),
            ("rb ruby", ruby),
            ("sql sqlite postgres postgresql psql mysql", sql),
        ]
        var table: [String: CodeGrammar] = [:]
        for family in families {
            for name in family.names.split(separator: " ") {
                table[String(name)] = family.grammar
            }
        }
        return table
    }()
}

/// Splits code into coloured stretches in one pass over its UTF-8 bytes.
///
/// Every mark the lexer looks for is ASCII, and the bytes of a longer character only ever join a word, a string
/// or a comment whole. So a token never splits a character, and the tokens always join back to the exact code.
private struct CodeLexer {
    private let bytes: [UInt8]
    private let grammar: CodeGrammar
    private var index = 0
    private var tokens: [CodeToken] = []
    /// Where the stretch being gathered starts, and its kind. Neighbours of one kind become one token.
    private var runStart = 0
    private var runKind = CodeTokenKind.plain
    /// Whether only spaces and list dashes came before `index` on its line.
    private var isLineStart = true

    init(bytes: [UInt8], grammar: CodeGrammar) {
        self.bytes = bytes
        self.grammar = grammar
    }

    mutating func run() -> [CodeToken] {
        while index < bytes.count {
            step()
        }
        flush()
        return tokens
    }

    private mutating func step() {
        let byte = bytes[index]
        let wasLineStart = isLineStart
        if let end = commentEnd() {
            take(.comment, to: end)
        } else if let end = keyEnd() {
            take(.type, to: end)
        } else if let end = stringEnd() {
            take(grammar.keyedStrings && nextMark(after: end) == Byte.colon ? .type : .string, to: end)
        } else if Byte.isDigit(byte) {
            take(.number, to: numberEnd())
        } else if Byte.isWordStart(byte) {
            let end = wordEnd()
            take(wordKind(end: end), to: end)
        } else if let end = sigilEnd() {
            take(.keyword, to: end)
        } else {
            take(.plain, to: index + 1)
        }
        if byte == Byte.newline {
            isLineStart = true
        } else if !Byte.isBlank(byte) {
            // A list dash, as in YAML's "- name: value", still leaves the key first on its line.
            let isListDash = byte == Byte.minus && wasLineStart && index < bytes.count && bytes[index] == Byte.space
            isLineStart = isListDash
        }
    }

    private mutating func take(_ kind: CodeTokenKind, to end: Int) {
        if kind != runKind {
            flush()
            runKind = kind
        }
        index = end
    }

    private mutating func flush() {
        guard runStart < index else { return }
        tokens.append(CodeToken(text: String(decoding: bytes[runStart..<index], as: UTF8.self), kind: runKind))
        runStart = index
    }

    private func starts(with mark: [UInt8], at position: Int) -> Bool {
        guard position + mark.count <= bytes.count else { return false }
        return bytes[position..<(position + mark.count)].elementsEqual(mark)
    }

    private func lineEnd(from position: Int) -> Int {
        bytes[position...].firstIndex(of: Byte.newline) ?? bytes.count
    }

    /// The first byte after `position` that is not a space or tab.
    private func nextMark(after position: Int) -> UInt8? {
        bytes[position...].first { $0 != Byte.space && $0 != Byte.tab }
    }

    private func commentEnd() -> Int? {
        if let block = grammar.blockComment, starts(with: block.open, at: index) {
            var cursor = index + block.open.count
            while cursor < bytes.count {
                if starts(with: block.close, at: cursor) { return cursor + block.close.count }
                cursor += 1
            }
            return bytes.count
        }
        for mark in grammar.lineComments where starts(with: mark, at: index) {
            if grammar.commentNeedsSpace, index > 0, !Byte.isBlank(bytes[index - 1]), bytes[index - 1] != Byte.newline {
                continue
            }
            return lineEnd(from: index)
        }
        return nil
    }

    /// The end of a bare key that starts its line, such as `runs-on` in YAML or `name` in TOML.
    private func keyEnd() -> Int? {
        guard let separator = grammar.keySeparator, isLineStart, Byte.isKey(bytes[index]) else { return nil }
        var cursor = index
        while cursor < bytes.count, Byte.isKey(bytes[cursor]) {
            cursor += 1
        }
        let end = cursor
        while cursor < bytes.count, Byte.isBlank(bytes[cursor]) {
            cursor += 1
        }
        guard cursor < bytes.count, bytes[cursor] == separator else { return nil }
        if separator == Byte.colon {
            // "https://…" has a colon with no space after it; that is a value, not a key.
            let next = cursor + 1
            guard next == bytes.count || Byte.isBlank(bytes[next]) || bytes[next] == Byte.newline else { return nil }
        }
        return end
    }

    private func stringEnd() -> Int? {
        let quote = bytes[index]
        let style: CodeQuote
        switch quote {
        case Byte.doubleQuote: style = .escaped
        case Byte.singleQuote: style = grammar.singleQuote
        case Byte.backtick: style = grammar.backtick
        default: return nil
        }
        switch style {
        case .none:
            return nil
        case .character:
            return characterEnd()
        case .escaped, .literal:
            let escapes = style == .escaped
            if quote == Byte.backtick { return quotedEnd(quote, from: index + 1, escapes: escapes, spansLines: true) }
            if grammar.tripleQuotes, starts(with: [quote, quote, quote], at: index) {
                return tripleEnd(quote, escapes: escapes)
            }
            return quotedEnd(quote, from: index + 1, escapes: escapes, spansLines: false)
        }
    }

    /// The end of a string that opened before `start`: after its closing quote, at the line end, or at the end.
    private func quotedEnd(_ quote: UInt8, from start: Int, escapes: Bool, spansLines: Bool) -> Int {
        var cursor = start
        while cursor < bytes.count {
            let byte = bytes[cursor]
            if byte == quote { return cursor + 1 }
            if byte == Byte.newline && !spansLines { return cursor }
            cursor += escapes && byte == Byte.backslash ? 2 : 1
        }
        return bytes.count
    }

    private func tripleEnd(_ quote: UInt8, escapes: Bool) -> Int {
        var cursor = index + 3
        while cursor < bytes.count {
            if starts(with: [quote, quote, quote], at: cursor) { return cursor + 3 }
            cursor += escapes && bytes[cursor] == Byte.backslash ? 2 : 1
        }
        return bytes.count
    }

    /// The end of a character literal such as `'x'`, `'\n'` or `'\u{1F600}'`, or nil when the quote is not one.
    private func characterEnd() -> Int? {
        var cursor = index + 1
        guard cursor < bytes.count, bytes[cursor] != Byte.singleQuote, bytes[cursor] != Byte.newline else { return nil }
        if bytes[cursor] == Byte.backslash {
            // Skip the backslash and the byte it escapes, then the rest of a longer escape.
            cursor += 2
            let limit = min(bytes.count, cursor + Byte.longestEscapeTail)
            while cursor < limit, bytes[cursor] != Byte.singleQuote, bytes[cursor] != Byte.newline {
                cursor += 1
            }
        } else {
            cursor += Byte.characterLength(bytes[cursor])
        }
        guard cursor < bytes.count, bytes[cursor] == Byte.singleQuote else { return nil }
        return cursor + 1
    }

    private func numberEnd() -> Int {
        let isHex = index + 1 < bytes.count && bytes[index] == Byte.zero && Byte.lowercased(bytes[index + 1]) == Byte.x
        var cursor = index + 1
        while cursor < bytes.count {
            let byte = bytes[cursor]
            let hasDigitNext = cursor + 1 < bytes.count && Byte.isDigit(bytes[cursor + 1])
            if Byte.isASCIIWord(byte) {
                cursor += 1
            } else if byte == Byte.dot, bytes[cursor - 1] != Byte.dot, hasDigitNext {
                cursor += 1
            } else if byte == Byte.plus || byte == Byte.minus, !isHex, Byte.lowercased(bytes[cursor - 1]) == Byte.e,
                      hasDigitNext {
                cursor += 1
            } else {
                break
            }
        }
        return cursor
    }

    private func wordEnd() -> Int {
        var cursor = index + 1
        while cursor < bytes.count, Byte.isWord(bytes[cursor]) || (grammar.dashedWords && bytes[cursor] == Byte.minus) {
            cursor += 1
        }
        return cursor
    }

    private func wordKind(end: Int) -> CodeTokenKind {
        let text = String(decoding: bytes[index..<end], as: UTF8.self)
        let word = grammar.foldsCase ? text.lowercased() : text
        // A member such as `obj.default` or `promise.catch` is a name, not a keyword.
        let isMember = index > 0 && bytes[index - 1] == Byte.dot
        if !isMember, standsAlone(end: end), grammar.keywords.contains(word) { return .keyword }
        if grammar.types.contains(word) { return .type }
        if grammar.capitalizedTypes, Byte.isUppercase(bytes[index]) { return .type }
        return .plain
    }

    /// Shell and YAML words are keywords only between spaces or statement marks, never inside a path or option.
    private func standsAlone(end: Int) -> Bool {
        guard grammar.dashedWords else { return true }
        let opens = index == 0 || Byte.isBreak(bytes[index - 1])
        let closes = end == bytes.count || Byte.isBreak(bytes[end])
        return opens && closes
    }

    /// The end of `@name` or `#name` where the grammar reads it as a keyword.
    private func sigilEnd() -> Int? {
        let byte = bytes[index]
        guard (byte == Byte.at && grammar.attributes) || (byte == Byte.hash && grammar.directives) else { return nil }
        var cursor = index + 1
        guard cursor < bytes.count, Byte.isWordStart(bytes[cursor]) else { return nil }
        while cursor < bytes.count, Byte.isWord(bytes[cursor]) {
            cursor += 1
        }
        return cursor
    }
}

/// The ASCII bytes the lexer tests for.
private enum Byte {
    static let newline = UInt8(ascii: "\n")
    static let space = UInt8(ascii: " ")
    static let tab = UInt8(ascii: "\t")
    static let carriageReturn = UInt8(ascii: "\r")
    static let doubleQuote = UInt8(ascii: "\"")
    static let singleQuote = UInt8(ascii: "'")
    static let backtick = UInt8(ascii: "`")
    static let backslash = UInt8(ascii: "\\")
    static let dot = UInt8(ascii: ".")
    static let plus = UInt8(ascii: "+")
    static let minus = UInt8(ascii: "-")
    static let colon = UInt8(ascii: ":")
    static let at = UInt8(ascii: "@")
    static let hash = UInt8(ascii: "#")
    static let underscore = UInt8(ascii: "_")
    static let slash = UInt8(ascii: "/")
    static let zero = UInt8(ascii: "0")
    static let e = UInt8(ascii: "e")
    static let x = UInt8(ascii: "x")
    /// The bytes an escape may run after its first two, as in `\u{10FFFF}`.
    static let longestEscapeTail = 8
    /// The marks, besides spaces, that end a shell or YAML word.
    private static let breaks = Set(";(){}[]|&,`".utf8)

    static func isDigit(_ byte: UInt8) -> Bool { byte >= UInt8(ascii: "0") && byte <= UInt8(ascii: "9") }
    static func isUppercase(_ byte: UInt8) -> Bool { byte >= UInt8(ascii: "A") && byte <= UInt8(ascii: "Z") }
    static func isLetter(_ byte: UInt8) -> Bool {
        let lower = lowercased(byte)
        return lower >= UInt8(ascii: "a") && lower <= UInt8(ascii: "z")
    }
    /// An ASCII letter in lower case; any other byte may change, so compare the result only with a letter.
    static func lowercased(_ byte: UInt8) -> UInt8 { byte | 0x20 }
    static func isBlank(_ byte: UInt8) -> Bool { byte == space || byte == tab || byte == carriageReturn }
    static func isBreak(_ byte: UInt8) -> Bool { isBlank(byte) || byte == newline || breaks.contains(byte) }
    /// A letter, digit or underscore.
    static func isASCIIWord(_ byte: UInt8) -> Bool { isLetter(byte) || isDigit(byte) || byte == underscore }
    /// A byte that may continue a word. Every byte of a non-ASCII character does.
    static func isWord(_ byte: UInt8) -> Bool { isASCIIWord(byte) || byte >= 0x80 }
    static func isWordStart(_ byte: UInt8) -> Bool { isLetter(byte) || byte == underscore || byte >= 0x80 }
    /// A byte of a bare YAML or TOML key.
    static func isKey(_ byte: UInt8) -> Bool { isWord(byte) || byte == minus || byte == dot || byte == slash }
    /// How many bytes the UTF-8 character that starts with `lead` takes.
    static func characterLength(_ lead: UInt8) -> Int {
        switch lead {
        case 0xF0...: 4
        case 0xE0...: 3
        case 0xC0...: 2
        default: 1
        }
    }
}
