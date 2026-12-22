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
  for (index, token) in tokens.enumerated() where token.isCode {
    switch token.text {
    case "#if": conditionDepth += 1
    case "#endif": conditionDepth -= 1
    case "{":
      scopes.append(pending ?? (names: [], isUnavailable: false))
      pending = nil
    case "}":
      _ = scopes.popLast()
    case _ where typeKeywords.contains(token.text):
      guard let names = declaredNames(after: index, in: tokens) else { break }
      pending = (names, declarationHead(at: index, in: tokens).isUnavailable)
      if token.text != "extension" {
        typePaths.insert((scopes.flatMap(\.names) + names).joined(separator: "."))
      }
    case "init" where index > 0 && tokens[index - 1].text != ".":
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

/// The name a type keyword declares, an extension's dotted one as its parts; `nil` where the keyword is a modifier
/// (`class func`).
func declaredNames(after keyword: Int, in tokens: [Token]) -> [String]? {
  var index = keyword + 1
  guard index < tokens.count, tokens[index].kind == .word,
    !["func", "var", "let", "subscript", "init", "deinit", "typealias", "case", "static", "final"]
      .contains(tokens[index].text)
  else { return nil }
  var names = [tokens[index].text]
  while tokens[keyword].text == "extension", index + 2 < tokens.count,
    tokens[index + 1].text == ".",
    tokens[index + 2].kind == .word
  {
    names.append(tokens[index + 2].text)
    index += 2
  }
  return names
}

/// What stands before the keyword at `index` and is its declaration's: its attributes and modifiers.
struct DeclarationHead {
  /// The index of the first of them, the keyword's own with none.
  let start: Int
  let isPublic: Bool
  let isUnavailable: Bool
}

func declarationHead(at index: Int, in tokens: [Token]) -> DeclarationHead {
  var start = index
  var position = index - 1
  var isPublic = false
  var isUnavailable = false
  while position >= 0 {
    let text = tokens[position].text
    if declarationModifiers.contains(text) || text.hasPrefix("@") {
      isPublic = isPublic || ["public", "open"].contains(text)
      start = position
      position -= 1
    } else if text == ")", let open = matchingOpen(before: position, in: tokens), open > 0,
      tokens[open - 1].text.hasPrefix("@")
    {
      isUnavailable =
        isUnavailable || tokens[open...position].contains { $0.text == "unavailable" }
      start = open - 1
      position = open - 2
    } else {
      break
    }
  }
  return DeclarationHead(start: start, isPublic: isPublic, isUnavailable: isUnavailable)
}

private func readInit(
  at index: Int, in tokens: [Token], bytes: [UInt8], typePath: [String], inUnavailable: Bool
) -> InitReading {
  let head = declarationHead(at: index, in: tokens)
  guard head.isPublic else { return .notPublic }
  guard index + 1 < tokens.count else { return .unread("it has no parameter list") }
  let next = tokens[index + 1].text
  if next.hasPrefix("?") || next.hasPrefix("!") { return .unread("it is failable (init?)") }
  if next.hasPrefix("<") { return .unread("it has generic parameters") }
  guard next == "(", let close = matchingClose(after: index + 1, in: tokens) else {
    return .unread("it has no parameter list")
  }
  guard let open = tokens[(close + 1)...].firstIndex(where: { $0.text == "{" }),
    let end = matchingClose(after: open, in: tokens)
  else { return .unread("it has no body") }
  if tokens[index...end].contains(where: { ["#if", "#endif"].contains($0.text) }) {
    return .unread("it holds #if")
  }
  return .read(
    SwiftInit(
      typePath: typePath, line: tokens[index].line,
      declaration: String(
        decoding: bytes[tokens[head.start].range.lowerBound..<tokens[end].range.upperBound],
        as: UTF8.self),
      isUnavailable: head.isUnavailable || inUnavailable,
      parameters: parameters(tokens[(index + 2)..<close], in: tokens, bytes: bytes)))
}

private let declarationModifiers: Set<String> = [
  "public", "open", "package", "internal", "fileprivate", "private", "convenience", "required",
  "override", "nonisolated", "final", "indirect",
]

private func parameters(_ list: ArraySlice<Token>, in tokens: [Token], bytes: [UInt8])
  -> [SwiftParameter]
{
  var found: [SwiftParameter] = []
  var position = list.startIndex
  while position < list.endIndex {
    var names: [String] = []
    while position < list.endIndex, tokens[position].text != ":" {
      if tokens[position].kind == .word { names.append(tokens[position].text) }
      position += 1
    }
    position += 1
    let typeStart = position
    var depth = 0
    while position < list.endIndex {
      let token = tokens[position]
      if depth == 0 && [",", "="].contains(token.text) { break }
      depth += nesting(token, countingAngles: true)
      position += 1
    }
    let type = written(tokens[typeStart..<position], bytes: bytes)
    var defaultValue: String?
    if position < list.endIndex, tokens[position].text == "=" {
      position += 1
      let valueStart = position
      depth = 0
      while position < list.endIndex {
        let token = tokens[position]
        if depth == 0 && token.text == "," { break }
        depth += nesting(token, countingAngles: false)
        position += 1
      }
      defaultValue = written(tokens[valueStart..<position], bytes: bytes)
    }
    found.append(SwiftParameter(label: names.first ?? "_", type: type, defaultValue: defaultValue))
    position += 1
  }
  return found
}

/// A type's `<` and `>` nest too, but not an arrow's, nor a default's comparison.
private func nesting(_ token: Token, countingAngles: Bool) -> Int {
  guard token.kind == .symbol else { return 0 }
  if ["(", "[", "{"].contains(token.text) { return 1 }
  if [")", "]", "}"].contains(token.text) { return -1 }
  guard countingAngles, token.text != "->" else { return 0 }
  return token.text.filter { $0 == "<" }.count - token.text.filter { $0 == ">" }.count
}

/// The tokens as the source writes them, a gap holding space or a comment one space.
private func written(_ slice: ArraySlice<Token>, bytes: [UInt8]) -> String {
  var out = ""
  var end: Int?
  for token in slice {
    if let end, end < token.range.lowerBound { out += " " }
    out += String(decoding: bytes[token.range], as: UTF8.self)
    end = token.range.upperBound
  }
  return out
}

func matchingClose(after open: Int, in tokens: [Token]) -> Int? {
  var depth = 0
  for index in open..<tokens.count where tokens[index].isCode {
    depth += nesting(tokens[index], countingAngles: false)
    if depth == 0 { return index }
  }
  return nil
}

func matchingOpen(before close: Int, in tokens: [Token]) -> Int? {
  var depth = 0
  for index in stride(from: close, through: 0, by: -1) where tokens[index].isCode {
    depth -= nesting(tokens[index], countingAngles: false)
    if depth == 0 { return index }
  }
  return nil
}
