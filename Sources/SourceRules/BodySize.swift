/// Measured in decision 40.
package let bodyElementLimit = 100

struct BodySize {
  let name: String
  let line: Int
  let elements: Int
}

struct ElementCall {
  let name: String
  let line: Int
  let body: Int
  let parent: Int?
  let container: Int?
  let isInChildren: Bool
  let firstToken: Int
}

package func partDeclarations(in tokens: [Token]) -> [(name: String, line: Int)] {
  declarations(in: tokens).filter { declaration in
    declaration.keyword != "protocol"
      && declaration.inherited.contains {
        typedHTMLName($0, declared: []).map(partProtocolNames.contains) ?? false
      }
  }.map { ($0.callName, $0.line) }
}

private func scan(_ tokens: [Token], builders: Set<String>) -> (
  sizes: [BodySize], calls: [ElementCall], callEnds: [Int: Int]
) {
  var counter = BodyCounter(tokens: tokens, builders: builders)
  counter.countElements()
  return counter.finish()
}

struct Finding: Equatable {
  let line: Int
  let text: String
}

func bodyRuleFindings(_ tokens: [Token], builders: Set<String>, example: String?) -> (
  sizes: [BodySize], findings: [Finding]
) {
  let limit = bodyElementLimit
  let scanned = scan(tokens, builders: builders)
  let tree = CallTree(calls: scanned.calls)
  var found: [Finding] = []
  for (body, size) in scanned.sizes.enumerated() where size.elements > limit {
    let over =
      "\(size.name) builds \(size.elements) elements in one body (limit \(limit))"
    guard let cut = tree.cut(body: body, elements: size.elements, limit: limit) else {
      found.append(
        Finding(
          line: size.line,
          text: over + ": split it into parts, each its own function" + see(example)))
      continue
    }
    let call = scanned.calls[cut]
    let literal = nameLiteral(tokens[call.firstToken..<(scanned.callEnds[cut] ?? tokens.count)])
    let described = literal.map { ", \($0.attribute) \"\($0.value)\"" } ?? ""
    let suggested =
      literal.flatMap { partName($0.value, taken: builders) }.map { ", e.g. \($0)" } ?? ""
    found.append(
      Finding(
        line: size.line,
        text: over
          + ": move the \(call.name) at line \(call.line) (\(tree.subtreeSize(cut)) elements\(described)) into a part\(suggested)"
          + see(example)))
  }
  for run in tree.repeatedShapes() {
    let first = tree.calls[run[0]]
    let last = tree.calls[run[run.count - 1]]
    let lines = first.line == last.line ? "line \(first.line)" : "lines \(first.line)–\(last.line)"
    found.append(
      Finding(
        line: first.line,
        text:
          "\(run.count) siblings at \(lines) have one shape (\(tree.shapeText(run[0]))): write one part and map an array of their values"
          + see(example)))
  }
  return (scanned.sizes, found)
}

/// Two elements at least: a list of single elements (cells, items of text) differs in its text alone, and a part for
/// one element adds a name and no structure.
package let repeatedShapeMinimum = (siblings: 3, elements: 2)

private func see(_ example: String?) -> String {
  example.map { " (see \($0))" } ?? ""
}

/// `class:` before `id:`: a class names a kind, as a part does, and an id one instance.
private func nameLiteral(_ tokens: ArraySlice<Token>) -> (attribute: String, value: String)? {
  for attribute in ["class", "id"] {
    for index in tokens.indices.dropLast(2)
    where tokens[index].kind == .word && tokens[index].code == attribute
      && tokens[index + 1].code == ":"
    {
      var place = index + 2
      if tokens[place].code == "[", place + 1 < tokens.endIndex { place += 1 }
      if tokens[place].kind == .string, let value = tokens[place].literal, !value.isEmpty,
        !value.utf8.contains(UInt8(ascii: "\\"))
      {
        return (attribute, value)
      }
    }
  }
  return nil
}

/// `Part` is added to a name already taken ("header" is HeaderPart): a part named for an element or another part
/// would hide it.
private func partName(_ literal: String, taken: Set<String>) -> String? {
  let words = literal.split(whereSeparator: { !($0.isLetter || $0.isNumber) })
  guard let first = words.first?.first, first.isLetter else { return nil }
  let name = words.map { $0.prefix(1).uppercased() + $0.dropFirst() }.joined()
  return taken.contains(name) ? name + "Part" : name
}

struct CallTree {
  let calls: [ElementCall]
  private let children: [[Int]]
  private let subtreeSizes: [Int]
  /// Two calls have one shape where their numbers here are one: the names of the elements, and how they hold each other.
  private let shapes: [Int]

  init(calls: [ElementCall]) {
    self.calls = calls
    var children = Array(repeating: [Int](), count: calls.count)
    for (index, call) in calls.enumerated() {
      if let parent = call.parent { children[parent].append(index) }
    }
    var sizes = Array(repeating: 1, count: calls.count)
    var shapes = Array(repeating: 0, count: calls.count)
    var numbers: [Shape: Int] = [:]
    for index in calls.indices.reversed() {
      // Its children come after it, so theirs are numbered by now.
      let shape = Shape(name: calls[index].name, children: children[index].map { shapes[$0] })
      shapes[index] = numbers[shape] ?? numbers.count
      numbers[shape] = shapes[index]
      guard let parent = calls[index].parent else { continue }
      if parent >= index {
        fatalError("a parent call is recorded before its children: the reverse pass needs it")
      }
      sizes[parent] += sizes[index]
    }
    self.children = children
    self.subtreeSizes = sizes
    self.shapes = shapes
  }

  private struct Shape: Hashable {
    let name: String
    let children: [Int]
  }

  func subtreeSize(_ call: Int) -> Int {
    subtreeSizes[call]
  }

  private func depth(_ call: Int) -> Int {
    var depth = 0
    var current = calls[call].parent
    while let parent = current {
      depth += 1
      current = calls[parent].parent
    }
    return depth
  }

  /// Only an element of a `children:` list: a typed field (`items: [Li]`, `summary:`) takes no part. A single element
  /// is no cut: its part's call counts as much.
  func cut(body: Int, elements: Int, limit: Int) -> Int? {
    let candidates = calls.indices.filter {
      calls[$0].body == body && calls[$0].isInChildren && (2...limit).contains(subtreeSizes[$0])
    }
    let enough = candidates.filter { elements - subtreeSizes[$0] + 1 <= limit }
    if !enough.isEmpty {
      return enough.min { (depth($0), subtreeSizes[$0], $0) < (depth($1), subtreeSizes[$1], $1) }
    }
    return candidates.min { (-subtreeSizes[$0], $0) < (-subtreeSizes[$1], $1) }
  }

  /// The shape as a refusal writes it, `Li(Span, A)`. Written for a refusal alone, and with the calls that wait in a list
  /// of its own: they may nest as deep as a source does.
  func shapeText(_ call: Int) -> String {
    enum Piece {
      case call(Int)
      case text(String)
    }
    var written = ""
    var waiting = [Piece.call(call)]
    while let piece = waiting.popLast() {
      switch piece {
      case .text(let text): written += text
      case .call(let call):
        written += calls[call].name
        let inner = children[call]
        if inner.isEmpty { continue }
        written += "("
        waiting.append(.text(")"))
        for (place, child) in inner.enumerated().reversed() {
          waiting.append(.call(child))
          if place > 0 { waiting.append(.text(", ")) }
        }
      }
    }
    return written
  }

  func repeatedShapes() -> [[Int]] {
    var groups: [String: [Int]] = [:]
    var order: [String] = []
    for (index, call) in calls.enumerated() {
      guard let container = call.container else { continue }
      let key = "\(call.body) \(container)"
      if groups[key] == nil { order.append(key) }
      groups[key, default: []].append(index)
    }
    var runs: [[Int]] = []
    for key in order {
      var alike: [[Int]] = []
      for index in groups[key] ?? [] {
        if let last = alike.last?.last, shapes[last] == shapes[index] {
          alike[alike.count - 1].append(index)
        } else {
          alike.append([index])
        }
      }
      runs += alike.filter {
        $0.count >= repeatedShapeMinimum.siblings
          && subtreeSizes[$0[0]] >= repeatedShapeMinimum.elements
      }
    }
    return runs.sorted { calls[$0[0]].firstToken < calls[$1[0]].firstToken }
  }
}

private let accessors: Set<String> = ["get", "set", "willSet", "didSet", "_read", "_modify"]

private let patternBefore: Set<String> = ["if", "guard", "while", "case", ",", "catch", "(", "for"]

private struct BodyCounter: ~Copyable {
  enum Frame {
    /// `header` is what waited for its `{` around a closure in it: the `if` of `if rows.contains(where: { … }) {`.
    case body(index: Int, header: Pending? = nil)
    case block
  }

  struct Pending {
    let body: (name: String, line: Int)?
    let depth: Int
    let isProperty: Bool
    let line: Int
  }

  struct Bracket {
    let id: Int
    let call: Int?
    let label: String?
  }

  let tokens: [Token]
  let builders: Set<String>
  private var bodies: [BodySize] = []
  private var calls: [ElementCall] = []
  private var callEnds: [Int: Int] = [:]
  private var brackets: [Bracket] = []
  private var openedBrackets = 0
  private var calledNext: Int?
  private var counts: [Int] = []
  private var frames: [Frame] = []
  private var pending: Pending?
  private var depth = 0
  private var initializer: (index: Int, frames: Int)?

  init(tokens: [Token], builders: Set<String>) {
    self.tokens = tokens
    self.builders = builders
  }

  consuming func finish() -> (sizes: [BodySize], calls: [ElementCall], callEnds: [Int: Int]) {
    (
      zip(bodies, counts).map { BodySize(name: $0.name, line: $0.line, elements: $1) }, calls,
      callEnds
    )
  }

  private mutating func open(_ token: Token, at index: Int) {
    let label =
      token.code == "[" && index >= 2 && tokens[index - 1].code == ":"
      ? tokens[index - 2].code : nil
    brackets.append(Bracket(id: openedBrackets, call: calledNext, label: label))
    openedBrackets += 1
    calledNext = nil
  }

  private mutating func close(at index: Int) {
    guard let bracket = brackets.popLast() else { return }
    if let call = bracket.call { callEnds[call] = index }
  }

  private mutating func recordCall(_ name: String, at index: Int, body: Int) {
    let enclosing = brackets.last(where: { $0.call != nil })?.call
    let parent = enclosing.flatMap { calls[$0].body == body ? $0 : nil }
    let top = brackets.last
    let isInChildren =
      top?.label == "children" && brackets.count >= 2 && parent != nil
      && brackets[brackets.count - 2].call == parent
    calls.append(
      ElementCall(
        name: name, line: tokens[index].line, body: body, parent: parent, container: top?.id,
        isInChildren: isInChildren, firstToken: index))
    calledNext = calls.count - 1
  }

  private var currentBody: Int? {
    for frame in frames.reversed() {
      if case .body(let index, _) = frame { return index }
    }
    return initializer?.index
  }

  private func tuplePattern(at start: Int) -> (name: String, endLine: Int) {
    var name = ""
    var open = 0
    for token in tokens[start...] {
      guard let code = token.code else { continue }
      switch code {
      case "(": open += 1
      case ")": open -= 1
      default: break
      }
      name += [",", ":"].contains(code) ? code + " " : code
      if open == 0 { return (name, token.line) }
    }
    return (name, tokens[start].line)
  }

  private mutating func recordBody(_ name: String, line: Int) -> Int {
    bodies.append(BodySize(name: name, line: line, elements: 0))
    counts.append(0)
    return bodies.count - 1
  }

  mutating func countElements() {
    for (index, token) in tokens.enumerated() {
      guard let code = token.code else { continue }
      let previous = index > 0 ? tokens[index - 1].code : nil
      let isPattern = previous.map(patternBefore.contains) ?? false
      let next = index + 1 < tokens.count ? tokens[index + 1] : nil
      if let property = pending, property.isProperty, token.line > property.line {
        pending = nil
      }
      let isName = isName(at: index, in: tokens)
      if initializer != nil, initializer?.frames == frames.count,
        startsADeclaration(at: index, in: tokens)
      {
        initializer = nil
      }
      switch code {
      case _ where isName && !builders.contains(code):
        break
      case "(", "[":
        depth += 1
        open(token, at: index)
      case ")", "]":
        depth -= 1
        close(at: index)
      case "{":
        if let opener = pending, opener.depth == depth {
          if let body = opener.body {
            frames.append(.body(index: recordBody(body.name, line: body.line)))
          } else {
            frames.append(.block)
          }
        } else {
          let around = currentBody.map { bodies[$0].name } ?? "the file"
          let name = around.hasPrefix("a closure in ") ? around : "a closure in \(around)"
          frames.append(.body(index: recordBody(name, line: token.line), header: pending))
        }
        pending = nil
      case "}":
        let closed = frames.popLast()
        if let declared = initializer, declared.frames > frames.count { initializer = nil }
        if case .body(_, let header)? = closed { pending = header } else { pending = nil }
      case "=":
        guard let property = pending, property.isProperty else { break }
        pending = nil
        if currentBody == nil, let body = property.body {
          initializer = (recordBody(body.name, line: body.line), frames.count)
        }
      case "func":
        guard let name = next?.code else { break }
        pending = Pending(
          body: (name, token.line), depth: depth, isProperty: false, line: token.line)
      case _ where ["init", "deinit", "subscript"].contains(code):
        pending = Pending(
          body: (code, token.line), depth: depth, isProperty: false, line: token.line)
      case _
      where ["var", "let"].contains(code) && !isPattern && next?.kind == .word:
        guard let name = next?.code else { break }
        pending = Pending(
          body: (name, token.line), depth: depth, isProperty: true, line: token.line)
      case _
      where ["var", "let"].contains(code) && !isPattern && next?.code == "(":
        let pattern = tuplePattern(at: index + 1)
        pending = Pending(
          body: (pattern.name, token.line), depth: depth, isProperty: true, line: pattern.endLine)
      case "while" where endsARepeat(at: index, in: tokens):
        break
      case _
      where typeKeywords.contains(code) && declaredNames(after: index, in: tokens) == nil:
        break
      case _ where blockKeywords.contains(code):
        pending = Pending(body: nil, depth: depth, isProperty: false, line: token.line)
      case _ where accessors.contains(code) && next?.code == "{":
        pending = Pending(body: nil, depth: depth, isProperty: false, line: token.line)
      default:
        guard token.kind == .word, builders.contains(code), next?.code == "(",
          previous != "." || (index >= 2 && tokens[index - 2].code == "TypedHTML"),
          let body = currentBody
        else { break }
        counts[body] += 1
        recordCall(code, at: index, body: body)
      }
    }
  }
}
