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
  public let text: String
  public let line: Int
  /// The `#` count around a `.string` or `.regex` literal; 0 for normal literals and code tokens.
  package let rawHashes: Int
  /// A `.string`'s text between its interpolations, as written, each with the line it starts on; one piece for a
  /// literal with none, none for another token. The lexer reads the interpolations, so no other reader does.
  package let pieces: [LiteralPiece]
  /// The token's UTF-8 offsets in the source, its delimiters included: what a reader quoting the source verbatim
  /// slices (`swiftInits`).
  package let range: Range<Int>
  /// It is the last of a string's interpolation, so the next token, another interpolation's or what follows the
  /// string, continues nothing it is part of.
  let endsInterpolation: Bool

  init(
    kind: Kind, text: String, line: Int, range: Range<Int> = 0..<0, rawHashes: Int = 0,
    pieces: [LiteralPiece] = [], endsInterpolation: Bool = false
  ) {
    self.kind = kind
    self.text = text
    self.line = line
    self.range = range
    self.rawHashes = rawHashes
    self.pieces = pieces
    self.endsInterpolation = endsInterpolation
  }

  fileprivate func endingAnInterpolation() -> Token {
    Token(
      kind: kind, text: text, line: line, range: range, rawHashes: rawHashes, pieces: pieces,
      endsInterpolation: true)
  }

  var isCode: Bool { kind == .word || kind == .symbol }

  /// The word or the mark the token is, and `""` for a string or a regex, whose `text` is what stands between its
  /// delimiters and may be spelled as either: the literals `"{"` and `"if"` have the text of a brace and a keyword. A
  /// rule that asks which mark or keyword stands at a place compares this (`token.code == "{"`), never `text`; one that
  /// reads a literal checks `kind` and reads `text`.
  public var code: String { isCode ? text : "" }
}

package struct LiteralPiece: Equatable, Sendable {
  package let line: Int
  package let text: String
}

public func lex(_ source: String) -> [Token] {
  var lexer = Lexer(bytes: Array(source.utf8))
  lexer.readCode(untilParenthesis: false)
  return lexer.finish()
}

private struct Lexer: ~Copyable {
  let bytes: [UInt8]
  private var position = 0
  private var line = 1
  private var tokens: [Token] = []

  init(bytes: [UInt8]) {
    self.bytes = bytes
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
    if bytes[position] == 0x0A { line += 1 }
    position += 1
  }

  private func text(from start: Int) -> String {
    String(decoding: bytes[start..<position], as: UTF8.self)
  }

  /// The token from `start` to the current position.
  private mutating func append(_ kind: Token.Kind, from start: Int) {
    tokens.append(Token(kind: kind, text: text(from: start), line: line, range: start..<position))
  }

  mutating func readCode(untilParenthesis: Bool) {
    var depth = 0
    while let current = byte() {
      let start = position
      switch current {
      case 0x0A, 0x20, 0x09, 0x0D:
        advance()
      case UInt8(ascii: "/") where byte(1) == UInt8(ascii: "/"):
        while let next = byte(), next != 0x0A { advance() }
      case UInt8(ascii: "/") where byte(1) == UInt8(ascii: "*"):
        skipBlockComment()
      case UInt8(ascii: "\""):
        readString(hashes: 0)
      case UInt8(ascii: "/") where startsExpression && ![0x20, 0x09].contains(byte(1)),
        UInt8(ascii: "#"):
        var hashes = 0
        while byte(hashes) == UInt8(ascii: "#") { hashes += 1 }
        if hashes > 0 && byte(hashes) == UInt8(ascii: "\"") {
          for _ in 0..<hashes { advance() }
          readString(hashes: hashes)
        } else if byte(hashes) == UInt8(ascii: "/"), let close = regexClose(hashes: hashes) {
          readRegex(hashes: hashes, close: close)
        } else if current == UInt8(ascii: "#") {
          readPrefixedWord()
        } else {
          readOperator()
        }
      case UInt8(ascii: "`"):
        advance()
        while let next = byte(), next != UInt8(ascii: "`"), next != 0x0A { advance() }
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
        if untilParenthesis && current == UInt8(ascii: ")") {
          if depth == 0 {
            advance()
            return
          }
          depth -= 1
        }
        if untilParenthesis && current == UInt8(ascii: "(") { depth += 1 }
        advance()
        append(.symbol, from: start)
      }
    }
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
    guard let last = tokens.last else { return true }
    switch last.kind {
    case .string, .regex: return false
    case .word: return keywordsBeforeAnExpression.contains(last.text)
    case .symbol: return ![")", "]", "}"].contains(last.text)
    }
  }

  /// A bare literal holds no unbalanced `)`: `reduce(1, /)` passes the operator.
  private func regexClose(hashes: Int) -> Int? {
    let multiline = hashes > 0 && byte(hashes + 1) == 0x0A
    var index = position + hashes + 1
    var depth = 0
    while index < bytes.count {
      switch bytes[index] {
      case 0x0A where !multiline:
        return nil
      case UInt8(ascii: "\\"):
        if !multiline && index + 1 < bytes.count && bytes[index + 1] == 0x0A { return nil }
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
        kind: .regex, text: String(decoding: bytes[contentStart..<close], as: UTF8.self),
        line: startLine, range: start..<position, rawHashes: hashes))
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

  private mutating func readString(hashes: Int) {
    let startLine = line
    let start = position - hashes
    let multiline = byte(1) == UInt8(ascii: "\"") && byte(2) == UInt8(ascii: "\"")
    let quotes = multiline ? 3 : 1
    for _ in 0..<quotes { advance() }
    let delimiter =
      Array(repeating: UInt8(ascii: "\""), count: quotes)
      + Array(repeating: UInt8(ascii: "#"), count: hashes)
    let escape = [UInt8(ascii: "\\")] + Array(repeating: UInt8(ascii: "#"), count: hashes)
    var inner: [Token] = []
    var pieces: [LiteralPiece] = []
    let contentStart = position
    var contentEnd = bytes.count
    var pieceStart = position
    var pieceLine = line
    while byte() != nil {
      if matches(delimiter) {
        contentEnd = position
        for _ in delimiter { advance() }
        break
      }
      if matches(escape) {
        let escapeStart = position
        for _ in escape { advance() }
        if byte() == UInt8(ascii: "(") {
          pieces.append(
            LiteralPiece(
              line: pieceLine,
              text: String(decoding: bytes[pieceStart..<escapeStart], as: UTF8.self)))
          advance()
          let outer = tokens
          tokens = []
          readCode(untilParenthesis: true)
          if let last = tokens.popLast() { tokens.append(last.endingAnInterpolation()) }
          inner += tokens
          tokens = outer
          pieceStart = position
          pieceLine = line
        } else if byte() != nil {
          advance()
        }
        continue
      }
      advance()
    }
    pieces.append(
      LiteralPiece(
        line: pieceLine,
        text: String(decoding: bytes[min(pieceStart, contentEnd)..<contentEnd], as: UTF8.self)))
    tokens.append(
      Token(
        kind: .string, text: String(decoding: bytes[contentStart..<contentEnd], as: UTF8.self),
        line: startLine, range: start..<position, rawHashes: hashes, pieces: pieces))
    tokens += inner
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
