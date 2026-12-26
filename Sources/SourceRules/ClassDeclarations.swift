/// What a string literal standing at a place is, as the type declared for the place says.
enum ClassShape: Hashable, Sendable {
  case other
  /// A `Class`, or a list, a set, an optional, a dictionary's values or a closure's result of it.
  case classes
  /// A tuple's parts, in order.
  case parts([ClassShape])
  /// What a type of this name is, read before it is known which types the sources name so.
  case named(String)

  /// The shape once `names` says what each name stands for.
  func resolved(by names: [String: ClassShape]) -> ClassShape {
    switch self {
    case .other, .classes: self
    case .named(let name): names[name] ?? .other
    case .parts(let parts): .ofParts(parts.map { $0.resolved(by: names) })
    }
  }

  fileprivate static func ofParts(_ parts: [ClassShape]) -> ClassShape {
    if parts.count == 1 { return parts[0] }
    return parts.allSatisfy { $0 == .other } ? .other : .parts(parts)
  }
}

/// How many types may stand one in another where a class's place is read: `[Class]` is of two. A type written by hand is
/// of a few, and one of more is not read, so its place passes as one whose type the sources do not settle: the reader
/// calls itself for each, and each "[" of a source is read as the start of one.
private let deepestType = 16

/// Reads the type that starts at a token, and stops at the first token that is no part of it, or past `deepestType`.
private struct TypeReader {
  let tokens: [Token]
  /// `nil` while the names are gathered: a type then has the shape `.named`.
  let names: [String: ClassShape]?
  private(set) var position: Int
  private(set) var isVariadic = false
  /// What is left of the mark at `position`, as the lexer reads `>?` as one; `nil` where no mark stands there.
  private var rest: Substring?
  /// Of how many types the one now read is a part.
  private var depth = 0
  /// Met one deeper than `deepestType`: the whole type is given up, at the token reached.
  private var isTooDeep = false

  init(tokens: [Token], at position: Int, names: [String: ClassShape]?) {
    self.tokens = tokens
    self.position = position
    self.names = names
    rest = code(.symbol, at: position)?[...]
  }

  private func code(_ kind: Token.Kind, at index: Int) -> String? {
    tokens.indices.contains(index) && tokens[index].kind == kind ? tokens[index].code : nil
  }

  private var word: String? { code(.word, at: position) }

  private mutating func advance(to next: Int? = nil) {
    position = next ?? position + 1
    rest = code(.symbol, at: position)?[...]
  }

  private mutating func take(_ mark: String) -> Bool {
    guard let whole = rest, whole.hasPrefix(mark) else { return false }
    let left = whole.dropFirst(mark.count)
    // Asked for its count, a mark of a source's own length, "????…", would be walked for each "?" taken.
    if left.isEmpty { advance() } else { rest = left }
    return true
  }

  mutating func read() -> ClassShape {
    if depth == deepestType { isTooDeep = true }
    if isTooDeep { return .other }
    depth += 1
    defer { depth -= 1 }
    while let word {
      if let next = endOfAttribute(at: position, in: tokens) {
        advance(to: next)
      } else if typeModifiers.contains(word) {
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
    } else if let word {
      shape = readNamed(word)
    }
    while take("?") || take("!") {}
    if take("...") { isVariadic = true }
    while let word, functionTypeEffects.contains(word) {
      advance()
      if take("(") { _ = readParts() }
    }
    if take("->") { shape = read() }
    // Where it was met in a part of the type, what was read before that part says nothing of the whole.
    return isTooDeep ? .other : shape
  }

  private mutating func readParts() -> ClassShape {
    var parts: [ClassShape] = []
    while !isTooDeep, position < tokens.count, !take(")") {
      let start = position
      while let word, position + 1 < tokens.count,
        tokens[position + 1].kind == .word || tokens[position + 1].code == ":",
        !word.hasPrefix("@"), !typeModifiers.contains(word)
      {
        advance()
      }
      _ = take(":")
      parts.append(read())
      _ = take(",")
      // Not a type after all.
      if position == start { break }
    }
    return .ofParts(parts)
  }

  private mutating func readNamed(_ first: String) -> ClassShape {
    var path = [first]
    var arguments: [ClassShape] = []
    advance()
    while true {
      if take("<") {
        arguments = []
        while !isTooDeep, position < tokens.count, !take(">") {
          let start = position
          arguments.append(read())
          _ = take(",")
          if position == start { break }
        }
      } else if rest == ".", let member = code(.word, at: position + 1) {
        path.append(member)
        advance(to: position + 2)
      } else {
        break
      }
    }
    let name = path[path.count - 1]
    if containerTypes.contains(name) { return arguments.last ?? .other }
    if name == "Class", path.count > 1 {
      return path == ["TypedHTML", "Class"] ? .classes : .other
    }
    let shape = ClassShape.named(unquoted(name))
    return names.map(shape.resolved) ?? shape
  }
}

/// The words between a function type's parameters and its arrow.
let functionTypeEffects: Set<String> = ["async", "throws", "rethrows"]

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
  /// Under which names, `Class` or `TypedHTML.Class`, an extension declares an init.
  private(set) var classesGivenAnInit: Set<String> = []

  private let tokens: [Token]
  private let names: [String: ClassShape]?
  /// Each declaration of a variable, a property or a parameter, by its name, with the body it is of.
  private var variables: [String: [(body: Range<Int>, shape: ClassShape)]] = [:]
  /// The bodies that hold the token now read.
  private var scopes: [Scope] = []
  /// Each `if`'s, `while`'s, `for`'s and `catch`'s head, from its keyword to its `{`, with the `}` of its block. What a
  /// `guard` binds is known in the body around it, so its head is none of these.
  private var heads: [(tokens: Range<Int>, close: Int)] = []
  private var types: [(name: String, body: Range<Int>)] = []

  private struct Scope {
    /// The keyword and the name of the type whose body it is; none for a function's, a closure's or a block's.
    var keyword = ""
    var type: String?
    /// `Class` or `TypedHTML.Class`, where it is the body of an extension of that.
    var extendedClass: String?
    var body = 0..<Int.max
  }

  /// With no `names`, each shape is by the names of its types, to be resolved once those of every file are known.
  init(_ tokens: [Token], names: [String: ClassShape]?) {
    self.tokens = tokens
    self.names = names
    var pending: Scope?
    for (index, token) in tokens.enumerated() {
      guard let code = token.code else { continue }
      // By where each body ends and not by the next "}", which a bracket of another kind may have stood in for: so a
      // token's innermost scope holds it.
      while let scope = scopes.last, scope.body.upperBound <= index { scopes.removeLast() }
      switch code {
      case let word where !containerTypes.contains(word) && isName(at: index, in: tokens): break
      case "{":
        var scope = pending ?? Scope()
        scope.body = index..<(matchingClose(after: index, in: tokens) ?? tokens.count)
        scopes.append(scope)
        if let type = scope.type { types.append((type, scope.body)) }
        pending = nil
      case _ where typeKeywords.contains(code):
        guard let path = declaredNames(after: index, in: tokens)?.map(unquoted),
          let type = path.last
        else { break }
        let written = path.joined(separator: ".")
        let isClass = code == "extension" && ["TypedHTML.Class", "Class"].contains(written)
        pending = Scope(keyword: code, type: type, extendedClass: isClass ? written : nil)
      case "func":
        guard let name = self.code(index + 1) else { break }
        readParameters(of: member(name), after: index + 1)
      case "init":
        guard let scope = scopes.last, let type = scope.type else { break }
        if let extended = scope.extendedClass { classesGivenAnInit.insert(extended) }
        readParameters(of: type, after: index)
      case "case" where scopes.last?.keyword == "enum": readCases(after: index)
      case "let", "var": readVariable(at: index)
      case "if", "while", "for", "catch": readHead(at: index)
      case "->": readResult(after: index)
      case "in": readNames(before: index)
      case "as": readCast(at: index)
      case "[": readListInit(at: index)
      case _ where containerTypes.contains(code): readListInit(at: index)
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

  private func code(_ index: Int) -> String? {
    tokens.indices.contains(index) ? tokens[index].code : nil
  }

  private func type(at index: Int) -> (shape: ClassShape, end: Int, isVariadic: Bool) {
    var reader = TypeReader(tokens: tokens, at: index, names: names)
    var shape = reader.read()
    // `static let card: Self` of an extension of Class.
    if code(index) == "Self", scopes.last?.type == "Class" {
      shape = names.map(ClassShape.named("Class").resolved) ?? .named("Class")
    }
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

  /// Records the word or the mark at `index` as a variable's name; nothing where a literal or no token stands there.
  private mutating func name(at index: Int, _ shape: ClassShape, in body: Range<Int>) {
    guard let variable = code(index) else { return }
    variables[unquoted(variable), default: []].append((body, shape))
  }

  private mutating func readHead(at keyword: Int) {
    if endsARepeat(at: keyword, in: tokens) { return }
    var position = keyword + 1
    while position < tokens.count, ![")", "]", "}", ";"].contains(code(position)) {
      let isBracket = ["(", "[", "{"].contains(code(position))
      let close = isBracket ? matchingClose(after: position, in: tokens) ?? tokens.count : position
      if code(position) == "{" {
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
      ["{", "}"].contains(code($0))
        || startsADeclaration(at: $0, in: tokens)
    }
    let body = after.flatMap { start in
      code(start) == "{" ? matchingClose(after: start, in: tokens).map { start..<$0 } : nil
    }
    var position = open + 1
    var unlabelled = 0
    while position < close {
      position = afterAttributes(from: position, in: tokens)
      var label = "_"
      if code(position + 1) == ":", let name = code(position) {
        label = name
        position += 2
      } else if code(position + 2) == ":", let name = code(position) {
        label = name
        position += 3
      }
      let (shape, end, isVariadic) = type(at: position)
      if code(position - 1) == ":", let body { name(at: position - 2, shape, in: body) }
      let place = label == "_" ? String(unlabelled) : unquoted(label)
      unlabelled += label == "_" ? 1 : 0
      parameters.append(
        Parameter(key: "\(callee)#\(place)", shape: shape, isVariadic: isVariadic))
      if code(end) == "=" { shapes[end] = shape }
      position = max(end, position)
      while position < close, code(position) != "," {
        position =
          ["(", "[", "{"].contains(code(position))
          ? (matchingClose(after: position, in: tokens) ?? close) + 1 : position + 1
      }
      position += 1
    }
  }

  private mutating func readCases(after keyword: Int) {
    var position = keyword + 1
    while position < tokens.count, tokens[position].kind == .word, let name = code(position) {
      position += 1
      if code(position) == "(", let close = matchingClose(after: position, in: tokens) {
        readParameters(of: member(name), after: position)
        position = close + 1
      }
      if code(position) == "=" { position += 2 }
      guard code(position) == "," else { return }
      position += 1
    }
  }

  private mutating func readVariable(at keyword: Int) {
    let reach = reach(ofNameAt: keyword)
    var colon = keyword + 2
    if code(keyword + 1) == "(" {
      guard let close = matchingClose(after: keyword + 1, in: tokens) else { return }
      colon = close + 1
      for index in (keyword + 2)..<close where tokens[index].kind == .word {
        name(at: index, .other, in: reach)
      }
    }
    guard code(colon) == ":" else {
      // A variable whose type is not written hides one around it of its name.
      name(at: keyword + 1, .other, in: reach)
      return
    }
    let (shape, end, _) = type(at: colon + 1)
    let next = code(end)
    if ["=", "{"].contains(next) { shapes[end] = shape }
    name(at: keyword + 1, shape, in: reach)
    // One with a body is computed; an extension's, an enum's, a class's or a static one is no struct's own value.
    guard let scope = scopes.last, scope.keyword == "struct", let type = scope.type, next != "{",
      !Modifiers(before: keyword, in: tokens).isStatic, let property = code(keyword + 1)
    else { return }
    properties.append(
      Parameter(key: "\(type)#\(unquoted(property))", shape: shape, isVariadic: false))
  }

  /// What a closure's parameters and a `for`'s pattern name hides a variable around it of that name.
  private mutating func readNames(before keyword: Int) {
    let reach = reach(ofNameAt: keyword)
    var index = keyword - 1
    while index >= 0, !["{", "for", ";"].contains(code(index)) {
      if tokens[index].kind == .word {
        name(at: index, code(index + 1) == ":" ? type(at: index + 2).shape : .other, in: reach)
      }
      index -= 1
    }
  }

  private mutating func readResult(after arrow: Int) {
    var (shape, end, _) = type(at: arrow + 1)
    if code(end) == "where" {
      end = tokens[end...].firstIndex { $0.code == "{" } ?? end
    }
    if ["{", "in"].contains(code(end)) { shapes[end] = shape }
  }

  private mutating func readCast(at keyword: Int) {
    let start = ["?", "!"].contains(code(keyword + 1)) ? keyword + 2 : keyword + 1
    let shape = type(at: start).shape
    guard shape != .other, keyword > 0 else { return }
    if tokens[keyword - 1].kind == .string {
      shapes[keyword - 1] = shape
    } else if ["]", ")"].contains(code(keyword - 1)),
      let open = matchingOpen(before: keyword - 1, in: tokens), !follows(open, in: tokens)
    {
      shapes[open] = shape
    }
  }

  /// `[Class](…)` and `Set<Class>(…)`.
  private mutating func readListInit(at index: Int) {
    let (shape, end, _) = type(at: index)
    if shape != .other, code(end) == "(", follows(end, in: tokens) { shapes[end] = shape }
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
  guard let previous = tokens[open - 1].code else { return false }
  return tokens[open - 1].kind == .word || [")", "]", "}"].contains(previous)
    || previous.hasSuffix(">") || previous.hasSuffix("?")
}

/// The type names a file gives another type, each with that type's names, a member's after its owner's, and where it
/// starts.
func typealiases(in tokens: [Token]) -> [(name: String, path: [String], start: Int)] {
  tokens.indices.compactMap { index in
    guard tokens[index].code == "typealias", index + 3 < tokens.count,
      let name = tokens[index + 1].code, tokens[index + 2].code == "=",
      let first = tokens[index + 3].code
    else { return nil }
    var last = index + 3
    var path = [unquoted(first)]
    while last + 2 < tokens.count, tokens[last + 1].code == ".", tokens[last + 2].kind == .word,
      let member = tokens[last + 2].code
    {
      last += 2
      path.append(unquoted(member))
    }
    return (unquoted(name), path, index + 3)
  }
}

/// The shape of the type that starts at `start`, by the names of its types.
func classShape(at start: Int, in tokens: [Token]) -> ClassShape {
  var reader = TypeReader(tokens: tokens, at: start, names: nil)
  return reader.read()
}
