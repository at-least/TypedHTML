/// A public `init` of a Swift source, as a generator that writes code from a library's inits reads it: TypedHTML's
/// `literalParameters` and ciderui's refusal twins (decision 63).
public struct SwiftInit: Equatable, Sendable {
  /// The types it is declared in, outermost first (`["GlobalNav", "Link"]`); an extension's name counts as its type's.
  public let typePath: [String]
  /// The line of its `init`.
  public let line: Int
  /// Its declaration as written, from its first attribute or modifier through its body's closing brace.
  public let declaration: String
  /// It, or a type or extension it is declared in, carries `@available(…, unavailable, …)`.
  public let isUnavailable: Bool
  public let parameters: [SwiftParameter]
}

public struct SwiftParameter: Equatable, Sendable {
  /// The external label, `_` for none.
  public let label: String
  /// The type as written, each gap between its tokens one space or none, as the source has space there or not.
  public let type: String
  /// The default value written as the type is; `nil` for none.
  public let defaultValue: String?
}

/// A public init the reader does not read, with why: a generator refuses it, or leaves it out on purpose.
public struct UnreadInit: Equatable, Sendable {
  public let line: Int
  public let reason: String
}

public struct SwiftInits: Equatable, Sendable {
  public let inits: [SwiftInit]
  public let unread: [UnreadInit]
  /// Each type the source declares (a struct, enum, class, actor or protocol, not an extension), as its dotted path.
  public let typePaths: Set<String>
}

/// Each public init of the source, read by the lexer's tokens, so a string, a raw string, a comment or a closure in a
/// parameter's default is read as Swift reads it. A generic or failable init, or one under or holding `#if`, is
/// unread.
public func swiftInits(in source: String) -> SwiftInits {
  let tokens = withoutInterpolations(lex(source))
  let bytes = Array(source.utf8)
  var scopes: [(names: [String], isUnavailable: Bool)] = []
  var pending: (names: [String], isUnavailable: Bool)?
  var conditionDepth = 0
  var inits: [SwiftInit] = []
  var unread: [UnreadInit] = []
  var typePaths: Set<String> = []
  for (index, token) in tokens.enumerated() {
    guard let code = token.code else { continue }
    switch code {
    case "#if": conditionDepth += 1
    case "#endif": conditionDepth -= 1
    case "{":
      scopes.append(pending ?? (names: [], isUnavailable: false))
      pending = nil
    case "}":
      _ = scopes.popLast()
    case _ where typeKeywords.contains(code):
      guard let names = declaredNames(after: index, in: tokens) else { break }
      pending = (names, Modifiers(before: index, in: tokens).isUnavailable)
      if code != "extension" {
        typePaths.insert((scopes.flatMap(\.names) + names).joined(separator: "."))
      }
    case "init" where !isName(at: index, in: tokens):
      let reading = readInit(
        at: index, in: tokens, bytes: bytes, typePath: scopes.flatMap(\.names),
        inUnavailable: scopes.contains { $0.isUnavailable })
      switch reading {
      case .read(let found) where conditionDepth == 0: inits.append(found)
      case .read: unread.append(UnreadInit(line: token.line, reason: "it is declared under #if"))
      case .unread(let reason): unread.append(UnreadInit(line: token.line, reason: reason))
      case .notPublic: break
      }
    default:
      break
    }
  }
  return SwiftInits(inits: inits, unread: unread, typePaths: typePaths)
}

private enum InitReading {
  case read(SwiftInit)
  case unread(String)
  case notPublic
}

/// The words a `{` or a `:` may follow that are no type's name.
private let wordsBeforeABlock = blockKeywords.union(["in", "return", "default"])

/// The name a type keyword declares, an extension's dotted one as its parts; `nil` where it declares none: a modifier
/// (`class func`), a label (`class tones: [Class]`) or a variable (`{ actor in actor.films }`). A type's name is followed
/// by its `{`, its `:` or its `where`, and is no word that may itself stand before one of these. It may stand on a later
/// line than its keyword, an actor's where `mayDeclareTheNextLinesName` has it so.
func declaredNames(after keyword: Int, in tokens: [Token]) -> [String]? {
  var index = keyword + 1
  guard !isName(at: keyword, in: tokens), index < tokens.count, tokens[index].kind == .word,
    let first = tokens[index].code, !wordsBeforeABlock.contains(first),
    tokens[keyword].code != "actor" || tokens[index].line == tokens[keyword].line
      || mayDeclareTheNextLinesName(actor: keyword, in: tokens)
  else { return nil }
  var names = [first]
  while tokens[keyword].code == "extension", index + 2 < tokens.count,
    tokens[index + 1].code == ".",
    tokens[index + 2].kind == .word, let member = tokens[index + 2].code
  {
    names.append(member)
    index += 2
  }
  let next = afterAngles(from: index + 1, in: tokens)
  return next < tokens.count && ["{", ":", "where"].contains(tokens[next].code) ? names : nil
}

/// Whether the `actor` at `keyword`, the last word of its line, declares the type that the next line names. As Swift
/// reads it, it does where a statement or a member begins, its attributes and modifiers before it, and is a variable's
/// name within an expression, as in `let lead = actor`. After a `return` it does too: Swift refuses `return actor` with
/// a name and a "{" or a ":" on the next line. Passed over, and read as a variable, is an actor so written right after a
/// `case`'s or a `default`'s ":", which is not told here from the ":" of `on ? star : actor`.
private func mayDeclareTheNextLinesName(actor keyword: Int, in tokens: [Token]) -> Bool {
  // `"\(actor)"`: the next line follows the string.
  if tokens[keyword].endsInterpolation { return false }
  let start = Modifiers(before: keyword, in: tokens).start
  guard start > 0 else { return true }
  if let before = tokens[start - 1].code, ["{", "}", ";", "in", "return"].contains(before),
    !isName(at: start - 1, in: tokens)
  {
    return true
  }
  return tokens[start].line > tokens[start - 1].line
    && !continuesAStatement(at: start - 1, in: tokens)
}

private func readInit(
  at index: Int, in tokens: [Token], bytes: [UInt8], typePath: [String], inUnavailable: Bool
) -> InitReading {
  let modifiers = Modifiers(before: index, in: tokens)
  guard modifiers.isPublic else { return .notPublic }
  guard index + 1 < tokens.count, let next = tokens[index + 1].code else {
    return .unread("it has no parameter list")
  }
  if next.hasPrefix("?") || next.hasPrefix("!") { return .unread("it is failable (init?)") }
  if next.hasPrefix("<") { return .unread("it has generic parameters") }
  guard next == "(", let close = matchingClose(after: index + 1, in: tokens) else {
    return .unread("it has no parameter list")
  }
  guard let open = tokens[(close + 1)...].firstIndex(where: { $0.code == "{" }),
    let end = matchingClose(after: open, in: tokens)
  else { return .unread("it has no body") }
  if tokens[index...end].contains(where: { ["#if", "#endif"].contains($0.code) }) {
    return .unread("it holds #if")
  }
  return .read(
    SwiftInit(
      typePath: typePath, line: tokens[index].line,
      declaration: String(
        decoding: bytes[tokens[modifiers.start].range.lowerBound..<tokens[end].range.upperBound],
        as: UTF8.self),
      isUnavailable: modifiers.isUnavailable || inUnavailable,
      parameters: parameters(tokens[(index + 2)..<close], in: tokens)))
}

private func parameters(_ list: ArraySlice<Token>, in tokens: [Token]) -> [SwiftParameter] {
  var found: [SwiftParameter] = []
  var position = list.startIndex
  while position < list.endIndex {
    var names: [String] = []
    position = afterAttributes(from: position, in: tokens)
    while position < list.endIndex, tokens[position].code != ":" {
      if tokens[position].kind == .word, let name = tokens[position].code { names.append(name) }
      position += 1
    }
    position += 1
    let typeStart = position
    var depth = 0
    while position < list.endIndex {
      let token = tokens[position]
      if depth == 0 && [",", "="].contains(token.code) { break }
      depth += nesting(token, countingAngles: true)
      position += 1
    }
    let type = written(tokens[typeStart..<position])
    var defaultValue: String?
    if position < list.endIndex, tokens[position].code == "=" {
      position += 1
      let valueStart = position
      depth = 0
      while position < list.endIndex {
        let token = tokens[position]
        if depth == 0 && token.code == "," { break }
        depth += nesting(token, countingAngles: false)
        position += 1
      }
      defaultValue = written(tokens[valueStart..<position])
    }
    found.append(SwiftParameter(label: names.first ?? "_", type: type, defaultValue: defaultValue))
    position += 1
  }
  return found
}

/// A type's `<` and `>` nest too, but not a default's comparison.
func nesting(_ token: Token, countingAngles: Bool) -> Int {
  guard token.kind == .symbol else { return 0 }
  if ["(", "[", "{"].contains(token.code) { return 1 }
  if [")", "]", "}"].contains(token.code) { return -1 }
  return countingAngles ? angles(token) : 0
}

/// The `<`s of a mark less its `>`s, as the lexer joins several into one (`>>`, `>?`); 0 for what is no mark, and for a
/// function type's arrow, which closes no list.
func angles(_ token: Token) -> Int {
  guard token.kind == .symbol, let mark = token.code, mark != "->" else { return 0 }
  return mark.count { $0 == "<" } - mark.count { $0 == ">" }
}

/// The tokens as the source writes them, a gap holding space or a comment one space.
func written(_ slice: ArraySlice<Token>) -> String {
  var out = ""
  var end: Int?
  for token in slice {
    if let end, end < token.range.lowerBound { out += " " }
    out += token.written
    end = token.range.upperBound
  }
  return out
}

/// The bracket the token at `index` stands in; `nil` where it stands in none.
func enclosingOpen(of index: Int, in tokens: [Token]) -> Int? {
  var depth = 0
  for position in stride(from: index - 1, through: 0, by: -1) {
    depth += nesting(tokens[position], countingAngles: false)
    if depth > 0 { return position }
  }
  return nil
}

func matchingClose(after open: Int, in tokens: [Token]) -> Int? {
  var depth = 0
  for index in open..<tokens.count where tokens[index].code != nil {
    depth += nesting(tokens[index], countingAngles: false)
    if depth == 0 { return index }
  }
  return nil
}

func matchingOpen(before close: Int, in tokens: [Token]) -> Int? {
  var depth = 0
  for index in stride(from: close, through: 0, by: -1) where tokens[index].code != nil {
    depth -= nesting(tokens[index], countingAngles: false)
    if depth == 0 { return index }
  }
  return nil
}
