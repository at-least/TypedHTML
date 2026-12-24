import Foundation
import SourceRules
import Synchronization
import Testing

/// Each token's line and kind, with a literal's content or the word or mark.
private func described(_ source: String) -> [String] {
  lex(source).map { "\($0.line) \($0.kind) \($0.literal ?? $0.written)" }
}

@Test func aWordMayHoldLettersBeyondASCII() {
  #expect(described("let café = 1") == ["1 word let", "1 word café", "1 symbol =", "1 word 1"])
}

@Test func aSigilAndTheWordAfterItAreOneWord() {
  #expect(
    described("@MainActor $0 #if") == ["1 word @MainActor", "1 word $0", "1 word #if"])
}

@Test func hashesBeforeAWordAreNoString() {
  #expect(described("##x\ny") == ["1 word #", "1 word #x", "2 word y"])
}

@Test func aRawIdentifierIsOneWord() {
  #expect(
    described("func `two words`() {}\n`class`") == [
      "1 word func", "1 word `two words`", "1 symbol (", "1 symbol )", "1 symbol {", "1 symbol }",
      "2 word `class`",
    ])
}

@Test func anUnpairedBacktickIsASymbolOfItsOwn() {
  #expect(described("let x = `") == ["1 word let", "1 word x", "1 symbol =", "1 symbol `"])
  #expect(
    described("a ` b\nc `") == ["1 word a", "1 symbol `", "1 word b", "2 word c", "2 symbol `"])
}

/// A comment is no token, whatever it holds: a nested block comment ends at its own close, and a line comment right
/// after an operator is not part of it.
@Test(arguments: [
  ("a /* b /* c */ d */ e", ["1 word a", "1 word e"]),
  ("a+// c\nb", ["1 word a", "1 symbol +", "2 word b"]),
  ("a+/* c */b", ["1 word a", "1 symbol +", "1 word b"]),
])
func aCommentIsNoToken(source: String, want: [String]) {
  #expect(described(source) == want)
}

/// A string is one token of what stands between its delimiters, as written: a backtick, an escaped quote, a quote
/// inside a multiline string or a quote and hash fewer than a raw string's closing ones end nothing.
@Test(arguments: [
  ("_ = \"a`b\"\nx", ["1 word _", "1 symbol =", "1 string a`b", "2 word x"]),
  (#"_ = "a\"b" + c"#, ["1 word _", "1 symbol =", #"1 string a\"b"#, "1 symbol +", "1 word c"]),
  (
    "_ = \"\"\"\na \"b\"\n\"\"\"\nx",
    ["1 word _", "1 symbol =", "1 string \na \"b\"\n", "4 word x"]
  ),
  ("_ = ##\"a\"#b\"##\nx", ["1 word _", "1 symbol =", "1 string a\"#b", "2 word x"]),
])
func aStringIsOneTokenOfItsText(source: String, want: [String]) {
  #expect(described(source) == want)
}

/// An interpolation's code follows its string's token, read up to the `)` that closes it.
@Test func anInterpolationsTokensFollowItsString() {
  #expect(
    described(#"_ = "\(f(a)) b" + c"#) == [
      "1 word _", "1 symbol =", #"1 string \(f(a)) b"#, "1 word f", "1 symbol (", "1 word a",
      "1 symbol )", "1 symbol +", "1 word c",
    ])
  let string = lex(#""\(f(a)) b""#)
  #expect(string.map(\.written) == [#""\(f(a)) b""#, "f", "(", "a", ")"])
}

/// A string that nothing closes runs to the end of the source: its `literal` is all that follows the opening delimiter,
/// a quote without the raw string's `#` included.
@Test(arguments: ["\"a b", "#\"a b", "\"\"\"a b", "#\"a b\""])
func aStringNothingClosesRunsToTheEndOfTheSource(source: String) throws {
  let token = try #require(lex(source).first)
  #expect(token.written == source)
  #expect(source.hasSuffix(try #require(token.literal)))
  #expect(token.literal?.hasPrefix("a b") == true)
}

@Test func aMultilineStringIsAtItsOpeningLine() {
  let string = lex("_ = \"\"\"\na\n\"\"\" + b").filter { $0.kind == .string }
  #expect(string.map(\.line) == [1])
}

@Test func aRawLiteralRecordsItsHashCount() {
  let tokens = lex(###"let a = "x"; let b = #"y"#; let c = ##"z"##; let r = #/w/#"###)
  #expect(tokens.filter { $0.kind == .string }.map(\.rawHashes) == [0, 1, 2])
  #expect(tokens.filter { $0.kind == .regex }.map(\.rawHashes) == [1])
  #expect(tokens.filter { $0.kind == .word }.allSatisfy { $0.rawHashes == 0 })
}

@Test func literalSegmentsDecodesEscapesAndSplitsInterpolationsAndLines() throws {
  let normal = try #require(lex(#""x\t\u{200B} \(f("(")) y""#).first { $0.kind == .string })
  #expect(normal.literalSegments().map { "\($0.line):\($0.text)" } == ["1:x\t\u{200B} ", "1: y"])
  let raw = try #require(lex(###"#"a \b \#t \#("c") d"#"###).first { $0.kind == .string })
  #expect(raw.literalSegments().map { "\($0.line):\($0.text)" } == ["1:a \\b \t ", "1: d"])
  let multiline = try #require(
    lex("\"\"\"\n  \\(f(\n  1)) end\n  \"\"\"").first { $0.kind == .string })
  #expect(
    multiline.literalSegments().map { "\($0.line):\($0.text)" } == [
      "1:", "2:  ", "3: end", "4:  ",
    ])
}

@Test func literalSegmentsHandlesRawStringsAndCommentsInsideInterpolations() throws {
  let raw = try #require(lex(###""\(#"\"#) tail""###).first { $0.kind == .string })
  #expect(raw.literalSegments().map { "\($0.line):\($0.text)" } == ["1:", "1: tail"])
  let commented = try #require(lex(#""\(f(/* ) */ x)) tail""#).first { $0.kind == .string })
  #expect(commented.literalSegments().map { "\($0.line):\($0.text)" } == ["1:", "1: tail"])
}

/// A regex literal's backtick, quote, comment opener or escaped slash is its text: none starts a raw identifier, a
/// string or a comment, or closes the literal.
@Test func aRegexLiteralHidesWhatWouldStartAStringOrAComment() {
  #expect(
    described("let quoted = /a`b/\nlet x = 1") == [
      "1 word let", "1 word quoted", "1 symbol =", "1 regex a`b",
      "2 word let", "2 word x", "2 symbol =", "2 word 1",
    ])
  #expect(
    described(#"_ = #/\/\*"(?s:.*?)\*\//#, /a\/"b/"# + "\nx") == [
      "1 word _", "1 symbol =", #"1 regex \/\*"(?s:.*?)\*\/"#, "1 symbol ,", #"1 regex a\/"b"#,
      "2 word x",
    ])
  #expect(described("_ = ##/a/#b/##") == ["1 word _", "1 symbol =", "1 regex a/#b"])
  #expect(
    described("_ = #/\nab\n/#\nx") == ["1 word _", "1 symbol =", "1 regex \nab\n", "4 word x"])
}

/// Decision 35: a literal spelled as a mark, a keyword, an operator or a name has no `code`, the code no `literal`, and
/// the literal's `written` holds its delimiters, so no comparison of one property takes one for the other.
@Test(arguments: ["{", "if", "==", "name"])
func aLiteralSpelledAsCodeIsNotTakenForIt(spelling: String) throws {
  let code = try #require(lex(spelling).first)
  #expect(code.code == spelling)
  #expect(code.literal == nil)
  #expect(code.written == spelling)
  let literals = [
    ("\"\(spelling)\"", spelling), ("#\"\(spelling)\"#", spelling),
    ("\"\"\"\n\(spelling)\n\"\"\"", "\n\(spelling)\n"), ("/\(spelling)/", spelling),
    ("#/\(spelling)/#", spelling),
  ]
  for (source, content) in literals {
    let tokens = lex(source)
    #expect(tokens.count == 1, "\(source)")
    let token = try #require(tokens.first)
    #expect(token.code == nil, "\(source)")
    #expect(token.literal == content, "\(source)")
    #expect(token.written == source)
  }
}

/// Decision 35: `literal` is as the source has it, delimiters left out, and `written` with them; the value is
/// `literalSegments()`'s.
@Test(arguments: [
  (#""a\tb\u{41}""#, #"a\tb\u{41}"#),
  (##"#"a\tb\u{41}"#"##, #"a\tb\u{41}"#),
  ("\"\"\"\n    a\\t\n      \\(b)\n    \"\"\"", "\n    a\\t\n      \\(b)\n    "),
  (#""cui-\(name) \(f("x"))""#, #"cui-\(name) \(f("x"))"#),
  (#"/a\/\tb/"#, #"a\/\tb"#),
  (##"#/a\/\tb/#"##, #"a\/\tb"#),
])
func aLiteralIsReadAsTheSourceWritesIt(source: String, content: String) throws {
  let token = try #require(lex(source).first)
  #expect(token.literal == content)
  #expect(token.written == source)
}

@Test func oneLiteralOfAStringAndOfARawOneHasTwoValues() throws {
  let normal = try #require(lex(#""a\tb""#).first)
  let raw = try #require(lex(##"#"a\tb"#"##).first)
  #expect(normal.literal == #"a\tb"#)
  #expect(raw.literal == #"a\tb"#)
  #expect(normal.literalSegments().map(\.text) == ["a\tb"])
  #expect(raw.literalSegments().map(\.text) == [#"a\tb"#])
}

@Test func aSlashAfterAValueDivides() {
  #expect(
    described("a / b / c") == ["1 word a", "1 symbol /", "1 word b", "1 symbol /", "1 word c"])
  #expect(described("a/b/c") == ["1 word a", "1 symbol /", "1 word b", "1 symbol /", "1 word c"])
  #expect(
    described("(a)/2/3") == [
      "1 symbol (", "1 word a", "1 symbol )", "1 symbol /", "1 word 2", "1 symbol /", "1 word 3",
    ])
  #expect(described("x[0]/2/3").filter { $0.contains("regex") } == [])
  #expect(described("f {}/2/3").filter { $0.contains("regex") } == [])
  #expect(described("\"s\"/2/3").filter { $0.contains("regex") } == [])
  // What the string's interpolation ends with is no operator before the slash.
  #expect(described("\"\\(x!)\"/2/3").filter { $0.contains("regex") } == [])
}

@Test func aSlashBeginningAnOperandOpensARegex() {
  #expect(described("/a/") == ["1 regex a"])
  #expect(described("return /a/") == ["1 word return", "1 regex a"])
  #expect(described("[/a/]") == ["1 symbol [", "1 regex a", "1 symbol ]"])
}

/// Swift reads a bare `/` before a space or an unbalanced `)` as an operator, the second passed as a function.
@Test func aSlashBeforeASpaceOrAnUnbalancedParenthesisIsAnOperator() {
  #expect(
    described("_ = / a/") == ["1 word _", "1 symbol =", "1 symbol /", "1 word a", "1 symbol /"])
  #expect(
    described("x.reduce(1, /) // product") == [
      "1 word x", "1 symbol .", "1 word reduce", "1 symbol (", "1 word 1", "1 symbol ,",
      "1 symbol /",
      "1 symbol )",
    ])
}

@Test func aSlashWithNoClosingSlashOnItsLineIsAnOperator() {
  #expect(described("_ = /a\\\nb/").filter { $0.contains("regex") } == [])
  #expect(
    described("_ = /a\nb/") == [
      "1 word _", "1 symbol =", "1 symbol /", "1 word a", "2 word b", "2 symbol /",
    ])
  #expect(described("_ = [\n/\nb/]").filter { $0.contains("regex") } == [])
  #expect(described("_ = #/a") == ["1 word _", "1 symbol =", "1 word #", "1 symbol /", "1 word a"])
  #expect(
    described("_ = /a\\") == ["1 word _", "1 symbol =", "1 symbol /", "1 word a", "1 symbol \\"])
}

/// Every prefix of real files, each cut anywhere (in a string, a comment, an escape, a UTF-8 sequence), lexes
/// without trapping: a malformed source is read as far as it goes.
@Test(arguments: [
  "Sources/SourceRules/Lexer.swift",
  "Sources/SourceRules/Declarations.swift",
  "Tests/SourceRulesTests/LexerTests.swift",
  "Tests/AcceptanceTests/RenderTests.swift",
  "Tests/testdata/PluginFixture/Sources/Site/Page.swift",
])
func everyPrefixOfARealFileLexes(file: String) throws {
  let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
    .deletingLastPathComponent().deletingLastPathComponent()
  let bytes = Array(try Data(contentsOf: root.appending(path: file)))
  for end in 0...bytes.count {
    _ = lex(String(decoding: bytes[..<end], as: UTF8.self))
  }
}

/// A source with a line's end of each kind Swift reads: after a comment, in a literal of several lines, after a `\` that
/// carries its line on, in an interpolation, a regex and a raw one, and after a backtick that nothing pairs.
private let sourceOfManyLines =
  "// \"a\nlet a = 1 // b\nlet b = \"\"\"\n  one \\\n  two \\(c(\n  1)) end\n  \"\"\"\nlet c = #/\n  x\n/#\n`\nlet d = /a\nb/\nlet e = #\"x\"#\n"

/// Swift ends a line at `\r\n` and at a `\r` alone as at `\n`: a source saved with either has the same tokens, at the
/// same lines, and its literals the same text.
@Test(arguments: ["\r\n", "\r"])
func aLineEndsAtACarriageReturnToo(end: String) {
  func read(_ source: String) -> [String] {
    lex(source).map { token in
      let segments = token.literalSegments().map { "\($0.line):\($0.text)" }
      let written = token.written.replacingOccurrences(of: end, with: "\n")
      return "\(token.line) \(token.kind) \(written) \(segments)"
    }
  }
  let ended = sourceOfManyLines.replacingOccurrences(of: "\n", with: end)
  #expect(read(ended) == read(sourceOfManyLines))
}

/// What `work` gives on a thread of 512 KB, the stack of a Mac's secondary threads.
func onASmallStack<Value: Sendable>(_ work: @escaping @Sendable () -> [Value]) -> [Value] {
  let result = Mutex<[Value]>([])
  let done = DispatchSemaphore(value: 0)
  let thread = Thread {
    let values = work()
    result.withLock { $0 = values }
    done.signal()
  }
  thread.stackSize = 512 * 1024
  thread.start()
  done.wait()
  return result.withLock { $0 }
}

private let nested = 100_000

/// A string in an interpolation of a string, and so on, takes no stack for each: an interpolation nothing closes, and
/// one closed after all the rest.
@Test func stringsInOneAnotherTakeNoStack() throws {
  let unclosed = onASmallStack { lex(String(repeating: "\"\\(", count: nested)) }
  #expect(unclosed.count == nested)
  #expect(unclosed.allSatisfy { $0.kind == .string })
  let source =
    String(repeating: "\"\\(", count: nested) + "x" + String(repeating: ")\"", count: nested)
  let closed = onASmallStack { lex(source + " y") }
  #expect(closed.count == nested + 2)
  #expect(closed.first?.written == source)
  #expect(closed[nested - 1].written == "\"\\(x)\"")
  #expect(closed.suffix(2).map(\.written) == ["x", "y"])
}

/// Each of those strings holds the ones in it, so a text kept for each takes the square of their number.
@Test func stringsInOneAnotherAreReadInATimeThatGrowsAsTheyDo() {
  let growth = Growth(
    from: 3_000,
    of: { String(repeating: "\"\\(", count: $0) + "x" + String(repeating: ")\"", count: $0) },
    walk: { #expect(lex($0).count > 3_000) })
  #expect(growth.isLinear, "\(growth)")
}
