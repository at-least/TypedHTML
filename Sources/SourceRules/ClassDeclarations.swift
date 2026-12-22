/// What a string literal standing at a place is, as the type declared for the place says.
enum ClassShape: Equatable, Sendable {
  case other
  /// A `Class`, or a list, a set, an optional, a dictionary's values or a closure's result of it.
  case classes
  /// A tuple's parts, in order.
  case parts([ClassShape])
}

/// Reads the type that starts at a token, and stops at the first token that is no part of it.
private struct TypeReader {
  let tokens: [Token]
  let names: [String: ClassShape]
  private(set) var position: Int
  private(set) var isVariadic = false
  /// What is left of the token at `position`: the lexer reads `>?` as one operator.
  private var rest: Substring

  init(tokens: [Token], at position: Int, names: [String: ClassShape]) {
    self.tokens = tokens
    self.position = position
    self.names = names
    rest = tokens.indices.contains(position) ? tokens[position].text[...] : ""
  }

  private var isWord: Bool { position < tokens.count && tokens[position].kind == .word }

  private mutating func advance(to next: Int? = nil) {
    position = next ?? position + 1
    rest = position < tokens.count ? tokens[position].text[...] : ""
  }

  private mutating func take(_ mark: String) -> Bool {
    guard position < tokens.count, tokens[position].kind == .symbol, rest.hasPrefix(mark) else {
      return false
    }
    rest = rest.dropFirst(mark.count)
    if rest.isEmpty { advance() }
    return true
  }

  mutating func read() -> ClassShape {
    while isWord {
      if let next = endOfAttribute(at: position, in: tokens) {
        advance(to: next)
      } else if typeModifiers.contains(String(rest)) {
        advance()
      } else {
        break
      }
    }
    var shape = ClassShape.other
    if take("[") {
      shape = read()
      if take(":") { shape = read() }
      _ = take("]")
    } else if take("(") {
      shape = readParts()
    } else if isWord {
      shape = readNamed()
    }
    while take("?") || take("!") {}
    if take("...") { isVariadic = true }
    while isWord, ["async", "throws", "rethrows"].contains(rest) {
      advance()
      if take("(") { _ = readParts() }
    }
    return take("->") ? read() : shape
  }

  private mutating func readParts() -> ClassShape {
    var parts: [ClassShape] = []
    while position < tokens.count, !take(")") {
      let start = position
      while isWord, position + 1 < tokens.count,
        tokens[position + 1].kind == .word || tokens[position + 1].code == ":",
        !rest.hasPrefix("@"), !typeModifiers.contains(String(rest))
      {
        advance()
      }
      _ = take(":")
      parts.append(read())
      _ = take(",")
      // Not a type after all.
      if position == start { break }
    }
    if parts.count == 1 { return parts[0] }
    return parts.allSatisfy { $0 == .other } ? .other : .parts(parts)
  }

  private mutating func readNamed() -> ClassShape {
    var path = [String(rest)]
    var arguments: [ClassShape] = []
    advance()
    while true {
      if take("<") {
        arguments = []
        while position < tokens.count, !take(">") {
          let start = position
          arguments.append(read())
          _ = take(",")
          if position == start { break }
        }
      } else if rest == ".", position + 1 < tokens.count, tokens[position + 1].kind == .word {
        advance()
        path.append(String(rest))
        advance()
      } else {
        break
      }
    }
    let name = path[path.count - 1]
    if containerTypes.contains(name) { return arguments.last ?? .other }
    if name == "Class", path.count > 1 {
      return path == ["TypedHTML", "Class"] ? .classes : .other
    }
    return names[unquoted(name)] ?? .other
  }
}

private let typeModifiers: Set<String> = [
  "inout", "some", "any", "borrowing", "consuming", "sending", "isolated",
]

/// The types whose value written of literals holds what their last generic argument is.
let containerTypes: Set<String> = [
  "Array", "ArraySlice", "Dictionary", "KeyValuePairs", "Optional", "Set",
]

/// Where one file declares a place's type: its functions', inits' and enum cases' parameters, its types' stored
/// properties, and the tokens after which an expression of a declared type stands.
struct ClassDeclarations {
  struct Parameter {
    /// An init's is by its type, `Badge#tone`, a function's by its name, `sized#width`, and a method's or an enum
    /// case's by both, `Accent.tinted#tone`; for one with no label, its place among those: `sized#0`.
    let key: String
    let shape: ClassShape
    let isVariadic: Bool
  }

  private(set) var parameters: [Parameter] = []
  /// Each property a struct's memberwise init may take, those of its values that are stored, as a parameter of it.
  private(set) var properties: [Parameter] = []
  /// By a token's index: the `=` before a value, the `{` of a body, the `in` of a closure, the bracket or the literal
  /// before an `as`, the `(` of a list type's init.
  private(set) var shapes: [Int: ClassShape] = [:]

  private let tokens: [Token]
  private let names: [String: ClassShape]
  /// Each declaration of a variable, a property or a parameter, by its name, with the body it is of.
  private var variables: [String: [(body: Range<Int>, shape: ClassShape)]] = [:]
  private var scopes: [Scope] = []
  /// Each `if`'s, `while`'s, `for`'s and `catch`'s head, from its keyword to its `{`, with the `}` of its block. What a
  /// `guard` binds is known in the body around it, so its head is none of these.
  private var heads: [(tokens: Range<Int>, close: Int)] = []
  private var types: [(name: String, body: Range<Int>)] = []

  private struct Scope {
    /// The keyword and the name of the type whose body it is; none for a function's, a closure's or a block's.
    var keyword = ""
    var type: String?
    var body = 0..<Int.max
  }

  init(_ tokens: [Token], names: [String: ClassShape]) {
    self.tokens = tokens
    self.names = names
    var pending: Scope?
    for (index, token) in tokens.enumerated() where token.isCode {
      switch token.code {
      case let word where !containerTypes.contains(word) && isName(at: index, in: tokens): break
      case "{":
        var scope = pending ?? Scope()
        scope.body = index..<(matchingClose(after: index, in: tokens) ?? tokens.count)
        scopes.append(scope)
        if let type = scope.type { types.append((type, scope.body)) }
        pending = nil
      case "}": _ = scopes.popLast()
      case _ where typeKeywords.contains(token.code):
        guard let type = declaredNames(after: index, in: tokens)?.last.map(unquoted) else { break }
        pending = Scope(keyword: token.code, type: type)
      case "func":
        guard index + 1 < tokens.count else { break }
        let name = tokens[index + 1].text
        readParameters(of: member(name), after: index + 1)
      case "init":
        guard let type = scopes.last?.type else { break }
        readParameters(of: type, after: index)
      case "case" where scopes.last?.keyword == "enum": readCases(after: index)
      case "let", "var": readVariable(at: index)
      case "if", "while", "for", "catch": readHead(at: index)
      case "->": readResult(after: index)
      case "in": readNames(before: index)
      case "as": readCast(at: index)
      case "[": readListInit(at: index)
      case _ where containerTypes.contains(token.code): readListInit(at: index)
      default: break
      }
    }
  }

  /// The types a token stands in the bodies of, the innermost first.
  func types(around index: Int) -> [String] {
    types.reversed().filter { $0.body.contains(index) }.map(\.name)
  }

  private func member(_ name: String) -> String {
    scopes.last?.type.map { "\($0).\(unquoted(name))" } ?? unquoted(name)
  }

  private func text(_ index: Int) -> String {
    tokens.indices.contains(index) ? tokens[index].code : ""
  }

  private func type(at index: Int) -> (shape: ClassShape, end: Int, isVariadic: Bool) {
    var reader = TypeReader(tokens: tokens, at: index, names: names)
    var shape = reader.read()
    // `static let card: Self` of an extension of Class.
    if text(index) == "Self", scopes.last?.type == "Class" { shape = names["Class"] ?? .other }
    return (shape, reader.position, reader.isVariadic)
  }

  /// The shape of the variable a name stands for at a token, by the innermost body that declares it; `.other` where
  /// that body declares it two ways, `nil` where none declares it.
  func variable(_ name: String, at index: Int) -> ClassShape? {
    let around = (variables[unquoted(name)] ?? []).filter { $0.body.contains(index) }
    guard let inner = around.map(\.body.lowerBound).max() else { return nil }
    let shapes = around.filter { $0.body.lowerBound == inner }.map(\.shape)
    return shapes.allSatisfy { $0 == shapes[0] } ? shapes[0] : .other
  }

  private mutating func name(_ variable: String, _ shape: ClassShape, in body: Range<Int>) {
    variables[unquoted(variable), default: []].append((body, shape))
  }

  private mutating func readHead(at keyword: Int) {
    if endsARepeat(at: keyword, in: tokens) { return }
    var position = keyword + 1
    while position < tokens.count, ![")", "]", "}", ";"].contains(text(position)) {
      let isBracket = ["(", "[", "{"].contains(text(position))
      let close = isBracket ? matchingClose(after: position, in: tokens) ?? tokens.count : position
      if text(position) == "{" {
        heads.append((keyword..<position, close))
        return
      }
      position = close + 1
    }
  }

  /// Where a name declared at `index` is known: from there to the end of the block whose head binds it, or of the body
  /// it stands in; a property's and a file's own in the whole of that body.
  private func reach(ofNameAt index: Int) -> Range<Int> {
    let body = scopes.last?.body ?? 0..<Int.max
    if let head = heads.last(where: { $0.tokens.contains(index) }),
      scopes.isEmpty || head.tokens.lowerBound > body.lowerBound
    {
      return index..<head.close
    }
    return scopes.isEmpty || scopes.last?.type != nil ? body : index..<body.upperBound
  }

  private mutating func readParameters(of callee: String, after index: Int) {
    guard
      let open = tokens[index...].firstIndex(where: { ["(", "{"].contains($0.code) }),
      tokens[open].code == "(", let close = matchingClose(after: open, in: tokens)
    else { return }
    let after = (close..<tokens.count).first {
      ["{", "}"].contains(text($0))
        || declarationStarts.contains(text($0)) && !isName(at: $0, in: tokens)
    }
    let body = after.flatMap { start in
      text(start) == "{" ? matchingClose(after: start, in: tokens).map { start..<$0 } : nil
    }
    var position = open + 1
    var unlabelled = 0
    while position < close {
      position = afterAttributes(from: position, in: tokens)
      var label = "_"
      if text(position + 1) == ":" {
        label = text(position)
        position += 2
      } else if text(position + 2) == ":" {
        label = text(position)
        position += 3
      }
      let variable = text(position - 2)
      let (shape, end, isVariadic) = type(at: position)
      if text(position - 1) == ":", let body { name(variable, shape, in: body) }
      let place = label == "_" ? String(unlabelled) : unquoted(label)
      unlabelled += label == "_" ? 1 : 0
      parameters.append(
        Parameter(key: "\(callee)#\(place)", shape: shape, isVariadic: isVariadic))
      if text(end) == "=" { shapes[end] = shape }
      position = max(end, position)
      while position < close, text(position) != "," || tokens[position].kind != .symbol {
        position =
          ["(", "[", "{"].contains(text(position))
          ? (matchingClose(after: position, in: tokens) ?? close) + 1 : position + 1
      }
      position += 1
    }
  }

  private mutating func readCases(after keyword: Int) {
    var position = keyword + 1
    while position < tokens.count, tokens[position].kind == .word {
      let name = text(position)
      position += 1
      if text(position) == "(", let close = matchingClose(after: position, in: tokens) {
        readParameters(of: member(name), after: position)
        position = close + 1
      }
      if text(position) == "=" { position += 2 }
      guard text(position) == "," else { return }
      position += 1
    }
  }

  private mutating func readVariable(at keyword: Int) {
    let reach = reach(ofNameAt: keyword)
    var colon = keyword + 2
    if text(keyword + 1) == "(" {
      guard let close = matchingClose(after: keyword + 1, in: tokens) else { return }
      colon = close + 1
      for index in (keyword + 2)..<close where tokens[index].kind == .word {
        name(text(index), .other, in: reach)
      }
    }
    guard text(colon) == ":" else {
      // A variable whose type is not written hides one around it of its name.
      name(text(keyword + 1), .other, in: reach)
      return
    }
    let (shape, end, _) = type(at: colon + 1)
    let next = text(end)
    if ["=", "{"].contains(next) { shapes[end] = shape }
    name(text(keyword + 1), shape, in: reach)
    // One with a body is computed; an extension's, an enum's, a class's or a static one is no struct's own value.
    guard let scope = scopes.last, scope.keyword == "struct", let type = scope.type, next != "{",
      !Modifiers(before: keyword, in: tokens).isStatic
    else { return }
    properties.append(
      Parameter(key: "\(type)#\(unquoted(text(keyword + 1)))", shape: shape, isVariadic: false))
  }

  /// What a closure's parameters and a `for`'s pattern name hides a variable around it of that name.
  private mutating func readNames(before keyword: Int) {
    let reach = reach(ofNameAt: keyword)
    var index = keyword - 1
    while index >= 0, !["{", "for", ";"].contains(text(index)) {
      if tokens[index].kind == .word {
        name(text(index), text(index + 1) == ":" ? type(at: index + 2).shape : .other, in: reach)
      }
      index -= 1
    }
  }

  private mutating func readResult(after arrow: Int) {
    var (shape, end, _) = type(at: arrow + 1)
    if text(end) == "where" {
      end = tokens[end...].firstIndex { $0.code == "{" } ?? end
    }
    if ["{", "in"].contains(text(end)) { shapes[end] = shape }
  }

  private mutating func readCast(at keyword: Int) {
    let start = ["?", "!"].contains(text(keyword + 1)) ? keyword + 2 : keyword + 1
    let shape = type(at: start).shape
    guard shape != .other, keyword > 0 else { return }
    if tokens[keyword - 1].kind == .string {
      shapes[keyword - 1] = shape
    } else if ["]", ")"].contains(text(keyword - 1)),
      let open = matchingOpen(before: keyword - 1, in: tokens), !follows(open, in: tokens)
    {
      shapes[open] = shape
    }
  }

  /// `[Class](…)` and `Set<Class>(…)`.
  private mutating func readListInit(at index: Int) {
    let (shape, end, _) = type(at: index)
    if shape != .other, text(end) == "(", follows(end, in: tokens) { shapes[end] = shape }
  }
}

/// A name without the backticks a declaration spelled as a keyword is written in: `` let `class`: String `` is what
/// `class:` gives.
func unquoted(_ name: String) -> String {
  name.count > 2 && name.hasPrefix("`") && name.hasSuffix("`")
    ? String(name.dropFirst().dropLast()) : name
}

/// Whether the `while` at `index` is a `repeat`'s, whose condition opens no block.
func endsARepeat(at index: Int, in tokens: [Token]) -> Bool {
  guard index > 0, tokens[index].code == "while", tokens[index - 1].code == "}",
    let open = matchingOpen(before: index - 1, in: tokens), open > 0
  else { return false }
  return tokens[open - 1].code == "repeat"
}

/// Whether the bracket at `open` stands right after an expression, so that it calls it or subscripts it.
func follows(_ open: Int, in tokens: [Token]) -> Bool {
  guard open > 0, tokens[open - 1].range.upperBound == tokens[open].range.lowerBound else {
    return false
  }
  let previous = tokens[open - 1]
  return previous.kind == .word || [")", "]", "}"].contains(previous.code)
    || previous.code.hasSuffix(">") || previous.code.hasSuffix("?")
}

/// The type names a file gives another type, each with that type's names, a member's after its owner's, and where it
/// starts.
func typealiases(in tokens: [Token]) -> [(name: String, path: [String], start: Int)] {
  tokens.indices.compactMap { index in
    guard tokens[index].kind == .word, tokens[index].code == "typealias", index + 3 < tokens.count,
      tokens[index + 2].code == "="
    else { return nil }
    var last = index + 3
    var path = [unquoted(tokens[last].text)]
    while last + 2 < tokens.count, tokens[last + 1].code == ".", tokens[last + 2].kind == .word {
      last += 2
      path.append(unquoted(tokens[last].text))
    }
    return (unquoted(tokens[index + 1].text), path, index + 3)
  }
}

/// The shape of the type that starts at `start`.
func classShape(at start: Int, in tokens: [Token], names: [String: ClassShape]) -> ClassShape {
  var reader = TypeReader(tokens: tokens, at: start, names: names)
  return reader.read()
}
