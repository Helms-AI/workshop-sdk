import SwiftUI
import Testing
import WorkshopTheme
@testable import WorkshopUI

struct CodeHighlighterTests {
    struct Sample: Sendable, CustomTestStringConvertible {
        let language: String
        let code: String
        var testDescription: String { language.isEmpty ? "no language" : language }
    }

    static let samples: [Sample] = [
        Sample(language: "swift", code: """
            @MainActor final class Store<Value: Sendable> {
                /* block
                   comment */
                private var items: [String: Value] = [:] // trailing 🚀
                #if DEBUG
                let text = \"\"\"
                    multi "line" \\(count)
                    \"\"\"
                #endif
                func add(_ value: Value, at index: Int = 0x1F) -> Bool { index >= 1_000 || 2.5e-3 < 1...4 }
            }
            """),
        Sample(language: "ts", code: """
            export const greet = async (name: string): Promise<void> => {
              const tag = `hello ${name}
              again`; // template
              return void console.log('it\\'s', tag, 42n, obj.default);
            };
            """),
        Sample(language: "python", code: """
            @dataclass
            class Tag:
                '''Doc
                string'''
                name: str = "ops/db"  # note
                def depth(self) -> int:
                    return len(self.name.split('/')) if self.name else None
            """),
        Sample(language: "zsh", code: """
            #!/bin/zsh
            for file in *.swift; do
              echo "$# files: $file" # count
              git checkout -b for-review --exit-code && cd export/done
            done
            """),
        Sample(language: "json", code: """
            { "name": "workshop", "private": true, "count": 12, "tags": ["a", null], "ratio": -1.5e3 }
            """),
        Sample(language: "yaml", code: """
            # workflow
            runs-on: macos-15
            on: push
            steps:
              - name: "Build: all" # quoted
                cache: no-cache
                enabled: true
                url: https://example.org/#frag
            """),
        Sample(language: "toml", code: """
            # package
            name = "sdk"
            version = '1.0'
            debug = true
            jobs = 8
            """),
        Sample(language: "sql", code: """
            select id, name from tags where path = 'it''s' and depth >= 2 -- direct
            /* all */ ORDER BY name LIMIT 10;
            """),
        Sample(language: "rust", code: """
            fn first<'a>(items: &'a [String]) -> Option<&'a str> {
                let c = 'x'; let n = '\\n'; // chars
                items.first().map(|s| s.as_str())
            }
            """),
        Sample(language: "go", code: """
            func Sum(values []int) (total int, err error) {
                for _, v := range values { total += v }
                return total, nil // raw: `x`
            }
            """),
        Sample(language: "java", code: """
            @Override public final List<String> names() { return List.of("a", 'b' + ""); }
            """),
        Sample(language: "kotlin", code: "data class Tag(val name: String) { fun depth(): Int = name.count { it == '/' } }"),
        Sample(language: "csharp", code: "#region Tags\npublic sealed record Tag(string Name) { int Depth => 1; }"),
        Sample(language: "c++", code: "#include <vector>\nint main() { std::vector<Tag> tags; return tags.size() > 0 ? 1 : 0; }"),
        Sample(language: "ruby", code: "class Tag\n  def depth = name.count('/') # levels\nend"),
        Sample(language: "", code: "plain text with \"quotes\" and // slashes"),
        Sample(language: "mermaid", code: "graph TD; A-->B;"),
        Sample(language: "swift", code: "let 日本語 = \"café 👩‍💻\" // naïve e\u{301}"),
    ]

    private static func tokens(_ code: String, _ language: String) -> [CodeToken] {
        CodeHighlighter.tokens(in: code, language: language)
    }

    /// The kind of the first token whose text is exactly `text`.
    private static func kind(of text: String, in code: String, _ language: String) -> CodeTokenKind? {
        tokens(code, language).first { $0.text == text }?.kind
    }

    @Test(arguments: samples)
    func tokensJoinBackToTheExactCode(_ sample: Sample) {
        let tokens = Self.tokens(sample.code, sample.language)
        #expect(Array(tokens.map(\.text).joined().utf8) == Array(sample.code.utf8))
        #expect(tokens.allSatisfy { !$0.text.isEmpty })
        #expect(zip(tokens, tokens.dropFirst()).allSatisfy { $0.kind != $1.kind })
    }

    /// Code that stops anywhere, as it does while a reply is cut short, still comes back unchanged.
    @Test(arguments: samples)
    func everyPrefixJoinsBackToItself(_ sample: Sample) {
        for end in sample.code.indices {
            let prefix = String(sample.code[..<end])
            let joined = Self.tokens(prefix, sample.language).map(\.text).joined()
            #expect(Array(joined.utf8) == Array(prefix.utf8))
        }
    }

    @Test func coloursSwiftKeywordsTypesNumbersAndComments() {
        #expect(Self.tokens("let count: Int = 42 // answer", "swift") == [
            CodeToken(text: "let", kind: .keyword), CodeToken(text: " count: ", kind: .plain),
            CodeToken(text: "Int", kind: .type), CodeToken(text: " = ", kind: .plain),
            CodeToken(text: "42", kind: .number), CodeToken(text: " ", kind: .plain),
            CodeToken(text: "// answer", kind: .comment),
        ])
    }

    @Test func emptyCodeHasNoTokensAndUnknownLanguagesStayPlain() {
        #expect(Self.tokens("", "swift").isEmpty)
        #expect(Self.tokens("let a = 1", "") == [CodeToken(text: "let a = 1", kind: .plain)])
        #expect(Self.tokens("let a = 1", "mermaid") == [CodeToken(text: "let a = 1", kind: .plain)])
        #expect(CodeGrammar.named("") == nil)
        #expect(CodeGrammar.named("   ") == nil)
    }

    @Test func codeOverTheLimitStaysPlain() {
        let line = "let a = 1\n"
        let fits = String(repeating: line, count: CodeHighlighter.byteLimit / line.utf8.count)
        #expect(Self.tokens(fits, "swift").count > 1)
        let over = fits + line
        #expect(Self.tokens(over, "swift") == [CodeToken(text: over, kind: .plain)])
    }

    @Test(arguments: [
        "swift", "Swift", "js", "javascript", "jsx", "mjs", "ts", "TypeScript", "tsx", "py", "python3", "sh", "bash",
        "zsh", "shell", "json", "jsonc", "yaml", "yml", "toml", "ini", "env", "go", "golang", "rust", "rs", "c", "cpp",
        "c++", "objc", "objective-c", "java", "kotlin", "kt", "cs", "csharp", "c#", "rb", "ruby", "sql", "postgresql",
    ])
    func resolvesLanguageNamesAndAliases(_ name: String) {
        #expect(CodeGrammar.named(name) != nil)
    }

    @Test func readsTheLanguageFromTheStartOfTheFenceInfo() {
        #expect(CodeGrammar.named("swift title=\"Tags.swift\"") == CodeGrammar.named("swift"))
        #expect(CodeGrammar.named("js{1,3}") == CodeGrammar.named("javascript"))
        #expect(CodeGrammar.named("ts:src/tags.ts") == CodeGrammar.named("typescript"))
        #expect(CodeGrammar.named("  YAML  ") == CodeGrammar.named("yml"))
        #expect(CodeGrammar.named("console") == nil)
        #expect(CodeGrammar.named("{1,3}") == nil)
    }

    @Test func stringsEndAtTheirQuoteOrTheEndOfTheLine() {
        #expect(Self.kind(of: "\"a \\\" b\"", in: "let s = \"a \\\" b\" + t", "swift") == .string)
        let open = Self.tokens("let s = \"abc\nlet t = 1", "swift")
        #expect(open.first { $0.kind == .string }?.text == "\"abc")
        #expect(open.filter { $0.text == "let" && $0.kind == .keyword }.count == 2)
        #expect(Self.kind(of: "\"\"\"\nmulti \"line\"\n\"\"\"", in: "let s = \"\"\"\nmulti \"line\"\n\"\"\"\nlet t = 1", "swift")
            == .string)
        #expect(Self.kind(of: "'''a\nb'''", in: "x = '''a\nb'''\ny = 1", "python") == .string)
        #expect(Self.kind(of: "`a\n${b}`", in: "const s = `a\n${b}`;", "ts") == .string)
        // Swift has no single-quoted literals, so an apostrophe never opens one.
        #expect(Self.tokens("let a = b' + c'", "swift").allSatisfy { $0.kind != .string })
    }

    @Test func singleQuotesAreCharactersOnlyWhereTheLanguageHasThem() {
        let rust = "fn f<'a>(x: &'a str) -> char { 'x' }"
        #expect(Self.tokens(rust, "rust").filter { $0.kind == .string }.map(\.text) == ["'x'"])
        #expect(Self.kind(of: "'\\n'", in: "char c = '\\n';", "c") == .string)
        #expect(Self.kind(of: "'\\u{1F600}'", in: "let c = '\\u{1F600}';", "rust") == .string)
        #expect(Self.kind(of: "'é'", in: "char c = 'é';", "java") == .string)
        #expect(Self.tokens("a ' b", "go").allSatisfy { $0.kind != .string })
        #expect(Self.tokens("x = '", "c").allSatisfy { $0.kind != .string })
        #expect(Self.tokens("x = '\\", "c").allSatisfy { $0.kind != .string })
        #expect(Self.tokens("x = 'ab'", "c").allSatisfy { $0.kind != .string })
        #expect(Self.kind(of: "'single'", in: "print('single')", "python") == .string)
        // Shell, YAML and TOML single quotes are literal: a backslash does not escape the closing quote.
        #expect(Self.kind(of: "'C:\\'", in: "echo 'C:\\' next", "sh") == .string)
        #expect(Self.kind(of: "'it\\'s'", in: "say('it\\'s')", "js") == .string)
    }

    @Test func commentsRunToTheLineEndOrTheirCloser() {
        #expect(Self.kind(of: "/* a\n b */", in: "x /* a\n b */ y", "swift") == .comment)
        #expect(Self.kind(of: "/* open", in: "x /* open", "c") == .comment)
        #expect(Self.kind(of: "# note", in: "x = 1 # note\ny = 2", "python") == .comment)
        #expect(Self.kind(of: "-- direct", in: "select 1 -- direct", "sql") == .comment)
        #expect(Self.kind(of: "// \"not a string\"", in: "a // \"not a string\"", "ts") == .comment)
        // A string keeps a comment marker; a comment keeps a quote.
        #expect(Self.tokens("let url = \"https://example.org\"", "swift").allSatisfy { $0.kind != .comment })
        #expect(Self.tokens("// don't", "js").map(\.kind) == [.comment])
    }

    @Test func shellAndYAMLCommentsNeedSpaceBeforeTheirMarker() {
        let shell = Self.tokens("echo $# ${#items} a#b # real", "sh")
        #expect(shell.filter { $0.kind == .comment }.map(\.text) == ["# real"])
        #expect(Self.tokens("#!/bin/zsh", "zsh").map(\.kind) == [.comment])
        let yaml = Self.tokens("url: https://example.org/#frag # real", "yaml")
        #expect(yaml.filter { $0.kind == .comment }.map(\.text) == ["# real"])
    }

    @Test func numbersCoverTheCommonForms() {
        for literal in ["0", "42", "1_000", "0xFF", "3.14", "1e10", "2.5e-3", "1.2.3", "42n"] {
            #expect(Self.tokens("x = \(literal);", "ts").first { $0.kind == .number }?.text == literal)
        }
        #expect(Self.tokens("1...5", "swift").filter { $0.kind == .number }.map(\.text) == ["1", "5"])
        #expect(Self.tokens("x.0 + 1.max", "swift").filter { $0.kind == .number }.map(\.text) == ["0", "1"])
        #expect(Self.tokens("0xE+1", "c").filter { $0.kind == .number }.map(\.text) == ["0xE", "1"])
        #expect(Self.tokens("1e+", "c").filter { $0.kind == .number }.map(\.text) == ["1e"])
        #expect(Self.tokens("item1 = v2", "swift").allSatisfy { $0.kind != .number })
    }

    @Test func wordsAreKeywordsOnlyWhenTheyStandAlone() {
        #expect(Self.kind(of: "default", in: "obj.default", "js") == nil)
        #expect(Self.tokens("promise.catch(x).finally(y)", "js").allSatisfy { $0.kind != .keyword })
        #expect(Self.tokens("letter = classes", "swift").allSatisfy { $0.kind != .keyword })
        #expect(Self.kind(of: "Bar", in: "Foo.Bar", "swift") == .type)
        #expect(Self.kind(of: "Self", in: "static var shared: Self", "swift") == .keyword)
        #expect(Self.kind(of: "@MainActor", in: "@MainActor func run() {}", "swift") == .keyword)
        #expect(Self.kind(of: "#if", in: "#if DEBUG", "swift") == .keyword)
        #expect(Self.kind(of: "#include", in: "#include <stdio.h>", "c") == .keyword)
        #expect(Self.kind(of: "@dataclass", in: "@dataclass\nclass A: pass", "python") == .keyword)
        // A sigil with nothing to name stays plain, and Rust attributes are not directives.
        #expect(Self.tokens("a @ b # c", "swift").allSatisfy { $0.kind == .plain })
        #expect(Self.tokens("#[derive(Debug)]", "rust").first?.kind == .plain)
    }

    @Test func shellWordsWithDashesPathsAndOptionsAreNotKeywords() {
        let code = "git checkout -b for-review --exit --mode=local && cd export/done ~/.local/bin"
        #expect(Self.tokens(code, "bash").allSatisfy { $0.kind != .keyword })
        let loop = Self.tokens("for f in *; do echo $f; done", "sh")
        #expect(loop.filter { $0.kind == .keyword }.map(\.text) == ["for", "in", "do", "done"])
        #expect(Self.kind(of: "then", in: "if [ -f x ]; then\n  exit 1\nfi", "sh") == .keyword)
        #expect(Self.kind(of: "fi", in: "if [ -f x ]; then\n  exit 1\nfi", "sh") == .keyword)
    }

    @Test func jsonKeysAreTypesAndValuesKeepTheirOwnKinds() {
        let code = "{ \"name\": \"sdk\", \"n\" : 1, \"ok\": true, \"list\": [\"x\"] }"
        let tokens = Self.tokens(code, "json")
        #expect(tokens.filter { $0.kind == .type }.map(\.text) == ["\"name\"", "\"n\"", "\"ok\"", "\"list\""])
        #expect(tokens.filter { $0.kind == .string }.map(\.text) == ["\"sdk\"", "\"x\""])
        #expect(tokens.filter { $0.kind == .number }.map(\.text) == ["1"])
        #expect(tokens.filter { $0.kind == .keyword }.map(\.text) == ["true"])
        #expect(Self.kind(of: "// note", in: "{} // note", "jsonc") == .comment)
    }

    @Test func yamlAndTOMLKeysAreTypes() {
        let yaml = Self.tokens("runs-on: macos-15\n  - name: \"Build: all\"\n    cache: no-cache\n    ok: true\nplain", "yaml")
        #expect(yaml.filter { $0.kind == .type }.map(\.text) == ["runs-on", "name", "cache", "ok"])
        #expect(yaml.filter { $0.kind == .keyword }.map(\.text) == ["true"])
        #expect(yaml.filter { $0.kind == .string }.map(\.text) == ["\"Build: all\""])
        #expect(Self.kind(of: "\"quoted key\"", in: "\"quoted key\": 1", "yaml") == .type)
        // A colon with no space after it is part of a plain value, not the end of a key.
        #expect(Self.tokens("https://example.org", "yaml").allSatisfy { $0.kind != .type })
        let toml = Self.tokens("name = \"sdk\"\ndebug=true\njobs = 8\nnot a key", "toml")
        #expect(toml.filter { $0.kind == .type }.map(\.text) == ["name", "debug", "jobs"])
        #expect(toml.filter { $0.kind == .keyword }.map(\.text) == ["true"])
    }

    @Test func sqlKeywordsIgnoreCase() {
        let tokens = Self.tokens("SELECT id From tags where a = 'x'", "sql")
        #expect(tokens.filter { $0.kind == .keyword }.map(\.text) == ["SELECT", "From", "where"])
        #expect(Self.kind(of: "'it''s'", in: "select 'it''s'", "sql") == .string)
        #expect(Self.kind(of: "VARCHAR", in: "name VARCHAR(64)", "sql") == .type)
    }

    @Test func builtInTypesAreTypes() {
        #expect(Self.kind(of: "string", in: "let a: string = b", "ts") == .type)
        #expect(Self.kind(of: "error", in: "func f() error { return nil }", "go") == .type)
        #expect(Self.kind(of: "usize", in: "let n: usize = 0;", "rust") == .type)
        #expect(Self.kind(of: "Println", in: "fmt.Println(x)", "go") == nil)
    }

    @Test(arguments: ThemeTokens.all.map(\.id))
    func everyKindReadsClearlyOnTheCodeGround(themeID: String) throws {
        let theme = try #require(ThemeTokens.named(themeID))
        var seen: [ThemeColor] = []
        for kind in CodeTokenKind.allCases {
            let color = kind.color(in: theme)
            #expect(Self.contrast(color, theme.colors.bg000) >= 4.5, "\(kind) in \(theme.name)")
            #expect(!seen.contains(color), "\(kind) repeats a colour in \(theme.name)")
            seen.append(color)
        }
    }

    @Test func attributedTextKeepsTheCodeAndColoursEachKind() {
        let theme = ThemeTokens.ink
        let code = "let n = 42 // é"
        let attributed = CodeHighlighter.attributed(Self.tokens(code, "swift"), theme: theme)
        #expect(String(attributed.characters) == code)
        let colors = attributed.runs.map(\.foregroundColor)
        #expect(colors == [
            theme.color(\.info), theme.color(\.text100), theme.color(\.warning), theme.color(\.text100),
            theme.color(\.text300),
        ])
        #expect(CodeHighlighter.attributed([], theme: theme).characters.isEmpty)
    }

    /// WCAG 2 contrast ratio between two opaque colours.
    private static func contrast(_ first: ThemeColor, _ second: ThemeColor) -> Double {
        let lighter = max(luminance(first), luminance(second))
        let darker = min(luminance(first), luminance(second))
        return (lighter + 0.05) / (darker + 0.05)
    }

    private static func luminance(_ color: ThemeColor) -> Double {
        func linear(_ channel: Double) -> Double {
            channel <= 0.04045 ? channel / 12.92 : pow((channel + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linear(color.red) + 0.7152 * linear(color.green) + 0.0722 * linear(color.blue)
    }
}
