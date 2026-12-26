internal import AttributeRules

// Not swift-syntax, which a consuming package would download and build for one check (decision 40).

public struct Token: Equatable, Sendable {
  public enum Kind: Sendable {
    case word
    case symbol
    case string
    case regex
  }

  public let kind: Kind
  /// The token as the source has it, a string's or a regex's delimiters and `#`s included: for a message that quotes
  /// the token, or source put together again. A string's holds its interpolations, whose tokens follow it in what `lex`
  /// gives, so all tokens joined have them twice. Which mark or word stands there is `code`'s to say: a raw string
  /// meets `written.hasPrefix("#")` as `#if` does.
  /// - Complexity: O(n) in the length of a string or a regex, whose text is read from the source at each call; O(1) for
  ///   a word or a mark.
  public var written: String { spelling ?? source.text(range) }
  /// What stands between the delimiters of a string or a regex, exactly as the source writes it; `nil` for a word or a
  /// mark. The delimiters and the `#`s around them are not in it; an escape (`\t`, `\u{41}`), an interpolation and a
  /// multi-line literal's line breaks and indentation stand in it as the source has them. So `"a\tb"` and `#"a\tb"#`
  /// have one `literal` and two values: `literalSegments()` gives a string's text with its escapes decoded. A string
  /// that nothing closes runs to the end of the source.
  /// - Complexity: O(n) in the length of the literal, which is read from the source at each call.
  public var literal: String? { content.map(source.text) }
  public let line: Int
  /// The `#` count around a `.string` or `.regex` literal; 0 for normal literals and code tokens.
  package let rawHashes: Int
  /// A `.string`'s text between its interpolations, as written, each with the line it starts on; one piece for a
  /// literal with none, none for another token. The lexer reads the interpolations, so no other reader does.
  package let pieces: [LiteralPiece]
  /// The token's UTF-8 offsets in the source, its delimiters included: what a reader quoting several tokens with what
  /// stands between them slices (`swiftInits`), and what says whether two touch.
  package let range: Range<Int>
  /// It is the last of a string's interpolation, so the next token, another interpolation's or what follows the
  /// string, continues nothing it is part of.
  let endsInterpolation: Bool

  /// A word's or a mark's text; `nil` for a literal, whose text is read from the source when it is asked for: a string
  /// holds those in its interpolations, so with a text in each token n strings in one another took the square of n.
  private let spelling: String?
  /// What `literal` is of the source; `nil` for a word or a mark.
  private let content: Range<Int>?
  private let source: SourceBytes

  /// A word or a mark.
  fileprivate init(kind: Kind, source: SourceBytes, line: Int, range: Range<Int>) {
    self.kind = kind
    spelling = source.text(range)
    content = nil
    self.source = source
    self.line = line
    self.range = range
    rawHashes = 0
    pieces = []
    endsInterpolation = false
  }

  /// A string or a regex.
  fileprivate init(
    kind: Kind, source: SourceBytes, content: Range<Int>, line: Int, range: Range<Int>,
    rawHashes: Int, pieces: [LiteralPiece] = []
  ) {
    self.kind = kind
    spelling = nil
    self.content = content
    self.source = source
    self.line = line
    self.range = range
    self.rawHashes = rawHashes
    self.pieces = pieces
    endsInterpolation = false
  }

  private init(ending token: Token) {
    kind = token.kind
    spelling = token.spelling
    content = token.content
    source = token.source
    line = token.line
    range = token.range
    rawHashes = token.rawHashes
    pieces = token.pieces
    endsInterpolation = true
  }

  fileprivate func endingAnInterpolation() -> Token { Token(ending: self) }

  /// Two of the same kind and text at the same place of their sources, whatever else those hold.
  public static func == (left: Token, right: Token) -> Bool {
    left.kind == right.kind && left.line == right.line && left.range == right.range
      && left.endsInterpolation == right.endsInterpolation && left.written == right.written
  }

  /// The word or the mark the token is; `nil` for a string or a regex, which may be spelled as either: the literals
  /// `"{"` and `"if"` are no brace and no keyword. A rule that asks which mark, keyword or name stands at a place
  /// compares this: `token.code == "{"`.
  public var code: String? { spelling }

  @available(
    *, unavailable,
    message:
      "write .code for a word or a mark, .literal for a string's or a regex's content, .written for a token quoted in a message"
  )
  public var text: String { fatalError("unavailable") }
}

/// The source the literals of one `lex` are read from, one array for all its tokens.
private struct SourceBytes: Sendable {
  let bytes: [UInt8]

  func text(_ range: Range<Int>) -> String {
    String(decoding: bytes[range], as: UTF8.self)
  }
}

package struct LiteralPiece: Equatable, Sendable {
  package let line: Int
  package let text: String
}

/// The source's words, marks, strings and regexes in its order, its spaces and comments left out. A string is one
/// token, and the tokens of the code in its interpolations follow it, though its `written` and its `literal` hold that
/// code too.
public func lex(_ source: String) -> [Token] {
  var lexer = Lexer(source: SourceBytes(bytes: Array(source.utf8)))
  lexer.read()
  return lexer.finish()
}

/// Swift ends a line at "\n", at "\r\n" and at a "\r" alone. Asked of bytes, or of scalars, and never of a `Character`:
/// "\r\n" is one, which is not "\n".
func isLineEnd(_ byte: UInt8) -> Bool { byte == 0x0A || byte == 0x0D }

extension String {
  var holdsALineEnd: Bool { utf8.contains(where: isLineEnd) }
}

private struct Lexer: ~Copyable {
  let source: SourceBytes
  private let bytes: [UInt8]
  private var position = 0
  private var line = 1
  private var tokens: [Token] = []
  /// The strings whose interpolation is being read, the innermost last. A list and no calls in one another, as each
  /// call takes stack and a source may nest them without end (decision 35).
  private var open: [OpenString] = []
  /// Where the tokens of the innermost open interpolation begin, and the parentheses open in it.
  private var interpolationStart = 0
  private var depth = 0

  /// A string read up to one of its interpolations.
  private struct OpenString {
    /// Its token's place, which holds a token in its stead until it ends.
    let token: Int
    let hashes: Int
    let quotes: Int
    let line: Int
    let start: Int
    var pieces: [LiteralPiece] = []
    var pieceStart: Int
    var pieceLine: Int
    /// `interpolationStart` and `depth` of the code it stands in.
    let outerStart: Int
    let outerDepth: Int
  }

  init(source: SourceBytes) {
    self.source = source
    bytes = source.bytes
  }

  consuming func finish() -> [Token] {
    tokens
  }

  private func byte(_ offset: Int = 0) -> UInt8? {
    position + offset < bytes.count ? bytes[position + offset] : nil
  }

  private func isWordByte(_ byte: UInt8) -> Bool {
    isASCIIAlphanumeric(byte) || byte == 0x5F || byte >= 0x80
  }

  private mutating func advance() {
    guard position < bytes.count else { return }
    // The two of a "\r\n" end one line.
    if isLineEnd(bytes[position]), !(bytes[position] == 0x0D && byte(1) == 0x0A) { line += 1 }
    position += 1
  }

  /// The word or the mark from `start` to the current position; for a string, what holds its place until it ends.
  private mutating func append(_ kind: Token.Kind, from start: Int) {
    tokens.append(Token(kind: kind, source: source, line: line, range: start..<position))
  }

  /// Reads the source to its end, the code of each interpolation where its string opens it.
  mutating func read() {
    while let current = byte() {
      let start = position
      switch current {
      case 0x0A, 0x20, 0x09, 0x0D:
        advance()
      case UInt8(ascii: "/") where byte(1) == UInt8(ascii: "/"):
        while let next = byte(), !isLineEnd(next) { advance() }
      case UInt8(ascii: "/") where byte(1) == UInt8(ascii: "*"):
        skipBlockComment()
      case UInt8(ascii: "\""):
        openString(hashes: 0)
      case UInt8(ascii: "/") where startsExpression && ![0x20, 0x09].contains(byte(1)),
        UInt8(ascii: "#"):
        var hashes = 0
        while byte(hashes) == UInt8(ascii: "#") { hashes += 1 }
        if hashes > 0 && byte(hashes) == UInt8(ascii: "\"") {
          for _ in 0..<hashes { advance() }
          openString(hashes: hashes)
        } else if byte(hashes) == UInt8(ascii: "/"), let close = regexClose(hashes: hashes) {
          readRegex(hashes: hashes, close: close)
        } else if current == UInt8(ascii: "#") {
          readPrefixedWord()
        } else {
          readOperator()
        }
      case UInt8(ascii: "`"):
        advance()
        while let next = byte(), next != UInt8(ascii: "`"), !isLineEnd(next) { advance() }
        if byte() == UInt8(ascii: "`") {
          advance()
          append(.word, from: start)
        } else {
          position = start + 1
          append(.symbol, from: start)
        }
      case UInt8(ascii: "@"), UInt8(ascii: "$"):
        readPrefixedWord()
      case _ where isWordByte(current):
        while let next = byte(), isWordByte(next) { advance() }
        append(.word, from: start)
      case _ where operatorBytes.contains(current):
        readOperator()
      default:
        if !open.isEmpty && current == UInt8(ascii: ")") {
          if depth == 0 {
            advance()
            endInterpolation()
            continue
          }
          depth -= 1
        }
        if !open.isEmpty && current == UInt8(ascii: "(") { depth += 1 }
        advance()
        append(.symbol, from: start)
      }
    }
    while !open.isEmpty { endInterpolation() }
  }

  private mutating func readPrefixedWord() {
    let start = position
    advance()
    while let next = byte(), isWordByte(next) { advance() }
    append(.word, from: start)
  }

  private mutating func readOperator() {
    let start = position
    while let next = byte(), operatorBytes.contains(next),
      !(next == UInt8(ascii: "/") && [UInt8(ascii: "/"), UInt8(ascii: "*")].contains(byte(1) ?? 0))
    {
      advance()
    }
    append(.symbol, from: start)
  }

  private var startsExpression: Bool {
    guard tokens.count > interpolationStart, let last = tokens.last else { return true }
    // What an interpolation ends with stands in the string before this place, which is a value.
    guard !last.endsInterpolation, let code = last.code else { return false }
    return last.kind == .word
      ? keywordsBeforeAnExpression.contains(code) : ![")", "]", "}"].contains(code)
  }

  /// A bare literal holds no unbalanced `)`: `reduce(1, /)` passes the operator.
  private func regexClose(hashes: Int) -> Int? {
    let multiline = hashes > 0 && byte(hashes + 1).map(isLineEnd) == true
    var index = position + hashes + 1
    var depth = 0
    while index < bytes.count {
      switch bytes[index] {
      case 0x0A where !multiline, 0x0D where !multiline:
        return nil
      case UInt8(ascii: "\\"):
        if !multiline && index + 1 < bytes.count && isLineEnd(bytes[index + 1]) { return nil }
        index += 2
      case UInt8(ascii: "("):
        depth += 1
        index += 1
      case UInt8(ascii: ")"):
        depth -= 1
        if hashes == 0 && depth < 0 { return nil }
        index += 1
      case UInt8(ascii: "/")
      where (0..<hashes).allSatisfy {
        index + 1 + $0 < bytes.count && bytes[index + 1 + $0] == UInt8(ascii: "#")
      }:
        return index
      default:
        index += 1
      }
    }
    return nil
  }

  private mutating func readRegex(hashes: Int, close: Int) {
    let startLine = line
    let start = position
    let contentStart = position + hashes + 1
    while position < close + 1 + hashes { advance() }
    tokens.append(
      Token(
        kind: .regex, source: source, content: contentStart..<close, line: startLine,
        range: start..<position, rawHashes: hashes))
  }

  private mutating func skipBlockComment() {
    var depth = 0
    while byte() != nil {
      if byte() == UInt8(ascii: "/") && byte(1) == UInt8(ascii: "*") {
        depth += 1
        advance()
      } else if byte() == UInt8(ascii: "*") && byte(1) == UInt8(ascii: "/") {
        depth -= 1
        advance()
        if depth == 0 {
          advance()
          return
        }
      }
      advance()
    }
  }

  /// Reads the string whose quote is at the current position to its end or its first interpolation.
  private mutating func openString(hashes: Int) {
    let isMultiline = byte(1) == UInt8(ascii: "\"") && byte(2) == UInt8(ascii: "\"")
    let start = position - hashes
    let quotes = isMultiline ? 3 : 1
    for _ in 0..<quotes { advance() }
    var string = OpenString(
      token: tokens.count, hashes: hashes, quotes: quotes, line: line, start: start,
      pieceStart: position, pieceLine: line, outerStart: interpolationStart, outerDepth: depth)
    append(.string, from: start)
    readText(of: &string)
  }

  /// Goes on with the innermost open string after an interpolation, at the `)` that closes it or the source's end.
  private mutating func endInterpolation() {
    guard var string = open.popLast() else { return }
    if tokens.count > interpolationStart, let last = tokens.popLast() {
      tokens.append(last.endingAnInterpolation())
    }
    interpolationStart = string.outerStart
    depth = string.outerDepth
    string.pieceStart = position
    string.pieceLine = line
    readText(of: &string)
  }

  /// Reads a string's text to the interpolation it opens next, where the code of that is read before the rest, or to
  /// its end, where its token takes its place before those of its interpolations.
  private mutating func readText(of string: inout OpenString) {
    let delimiter =
      Array(repeating: UInt8(ascii: "\""), count: string.quotes)
      + Array(repeating: UInt8(ascii: "#"), count: string.hashes)
    let escape = [UInt8(ascii: "\\")] + Array(repeating: UInt8(ascii: "#"), count: string.hashes)
    var end = bytes.count
    while byte() != nil {
      if matches(delimiter) {
        end = position
        for _ in delimiter { advance() }
        break
      }
      guard matches(escape) else {
        advance()
        continue
      }
      let escapeStart = position
      for _ in escape { advance() }
      if byte() == UInt8(ascii: "(") {
        string.pieces.append(piece(of: string, to: escapeStart))
        advance()
        open.append(string)
        interpolationStart = tokens.count
        depth = 0
        return
      }
      advance()
    }
    string.pieces.append(piece(of: string, to: end))
    tokens[string.token] = Token(
      kind: .string, source: source,
      content: (string.start + string.hashes + string.quotes)..<end, line: string.line,
      range: string.start..<position, rawHashes: string.hashes, pieces: string.pieces)
  }

  private func piece(of string: OpenString, to end: Int) -> LiteralPiece {
    LiteralPiece(line: string.pieceLine, text: source.text(string.pieceStart..<end))
  }

  private func matches(_ sequence: [UInt8]) -> Bool {
    sequence.indices.allSatisfy { byte($0) == sequence[$0] }
  }
}

let keywordsBeforeAnExpression: Set<String> = [
  "return", "case", "in", "where", "if", "guard", "while", "else", "switch", "try", "await",
  "throw", "yield",
]

private let operatorBytes: Set<UInt8> = Set("=-+*/%<>!&|^~?.".utf8)
