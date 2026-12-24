/// Decision 46.
package enum WarningsAsErrors: Equatable, Sendable {
  case set
  case refused(line: Int, text: String)
  /// Neither set nor refused, with the reason the passing run's summary gives.
  case unread(String)
}

package func warningsAsErrors(manifest: String, target: String) -> WarningsAsErrors {
  let reader = ManifestReader(manifest)
  let calls = reader.targetCalls().filter { $0.name == target }
  guard let first = calls.first else { return .unread(declaredWhereNotFollowed) }
  switch reader.reading(of: "swiftSettings", in: calls, for: .warningsAsErrors) {
  case .has: return .set
  case .unfollowed(let line, let what, _):
    return .unread(notFollowed("swiftSettings", line: line, what))
  case .lacks, .undone:
    return .refused(
      line: first.line,
      text:
        "target \(target) must build with warnings as errors (swiftSettings: [.treatAllWarnings(as: .error)]): some of TypedHTML's refusals (a Words in a String interpolation) are only warnings"
    )
  }
}

/// Of a target that SwiftPM has and no call the reader follows has the name of: a helper may be given its name, or it is
/// written as another call.
let declaredWhereNotFollowed = "the reader does not follow where the manifest declares it"

private func notFollowed(_ property: String, line: Int, _ what: String) -> String {
  "its \(property): is not followed at line \(line): \(what)"
}

/// Decision 47.
package struct ManifestTarget: Equatable, Sendable {
  /// SwiftPM's `Target.TargetType` names, as a loop's `where` compares them.
  package enum Kind: String, Sendable {
    case regular
    case executable
    case test
  }

  package enum Lint: Equatable, Sendable {
    /// With the `package:` its `.plugin(name:package:)` is given, the word by which SwiftPM knows the plugin's package
    /// in this manifest; `nil` when that is not followed to one word, when two such calls give two, or when none is
    /// given, as only in the package that declares the plugin.
    case applied(package: String?)
    case omitted
    /// Neither refused nor taken as applying it, with the reason the reporting run's summary gives.
    case unread(String)

    package var isApplied: Bool {
      if case .applied = self { true } else { false }
    }
  }

  /// `nil` when its `name:` is not followed to one word.
  package let name: String?
  package let line: Int
  package let kind: Kind
  package let lint: Lint
}

/// Each target that a `.target(`, `.executableTarget(` or `.testTarget(` declares, in manifest order; the others
/// (`.plugin(`, `.macro(`, `.binaryTarget(`, `.systemLibrary(`) build no page. `lint` is whether each applies `plugin`:
/// TypedHTMLLint, or a kit's own (decision 60).
package func manifestTargets(_ manifest: String, plugin: String = "TypedHTMLLint")
  -> [ManifestTarget]
{
  let reader = ManifestReader(manifest)
  let calls = reader.targetCalls()
  let named = Dictionary(grouping: calls, by: \.name)
  return calls.compactMap { call in
    let target = { ManifestTarget(name: call.name, line: call.line, kind: call.kind, lint: $0) }
    guard let name = call.name, let same = named[name] else {
      return target(.unread("its name: is no literal the reader follows"))
    }
    guard same.first?.place == call.place else { return nil }
    switch reader.reading(of: "plugins", in: same, for: .plugin(plugin)) {
    case .has(let package): return target(.applied(package: package))
    case .lacks, .undone: return target(.omitted)
    case .unfollowed(let line, let what, _):
      return target(.unread(notFollowed("plugins", line: line, what)))
    }
  }
}

/// Whether a list, or one item of it, has what is looked for: a plugin, or warnings as errors. Decision 47: only what is
/// read whole is `lacks`, which refuses; what the reader does not follow is told.
private enum Reading: Equatable {
  /// Each way it can fall gives it, a plugin with the word of its `package:`.
  case has(package: String?)
  case lacks
  /// A setting that takes warnings as errors back, whatever else stands beside it.
  case undone
  /// With the place, and what was not followed there; `mayUndo` where one way of a choice takes warnings as errors back.
  case unfollowed(line: Int, String, mayUndo: Bool = false)

  var package: String? {
    if case .has(let package) = self { package } else { nil }
  }
  var isHad: Bool {
    if case .has = self { true } else { false }
  }
  var mayUndo: Bool {
    if case .unfollowed(_, _, let mayUndo) = self { mayUndo } else { self == .undone }
  }

  /// Of a list's items, or of the terms of a sum.
  static func any(_ parts: [Reading]) -> Reading {
    if let undoing = parts.first(where: { $0 == .undone }) ?? parts.first(where: \.mayUndo) {
      return undoing
    }
    let had = parts.filter(\.isHad)
    return had.isEmpty ? parts.first { $0 != .lacks } ?? .lacks : one(of: had)
  }

  /// Of the ways one thing can fall; `differing` says what it is, on `line`, where they are not alike.
  static func each(_ ways: [Reading], line: Int, differing: String) -> Reading {
    if ways.allSatisfy(\.isHad) { return one(of: ways) }
    if ways.allSatisfy({ $0 == .lacks }) { return .lacks }
    if ways.allSatisfy({ $0 == .undone }) { return .undone }
    let mayUndo = ways.contains(where: \.mayUndo)
    if case .unfollowed(let line, let what, _)? = ways.first(where: {
      !$0.isHad && $0 != .lacks && $0 != .undone
    }) {
      return .unfollowed(line: line, what, mayUndo: mayUndo)
    }
    return .unfollowed(line: line, differing, mayUndo: mayUndo)
  }

  /// Two calls that give two words for the package give none.
  private static func one(of had: [Reading]) -> Reading {
    .has(package: Set(had.map(\.package)).count == 1 ? had[0].package : nil)
  }
}

/// A `.target(`, `.executableTarget(` or `.testTarget(` that declares a target.
private struct TargetCall {
  let kind: ManifestTarget.Kind
  let place: Int
  /// Its `name:`'s.
  let line: Int
  let name: String?
  let arguments: [Argument]
}

/// What is looked for in a list.
private enum Item {
  case plugin(String)
  case warningsAsErrors
  /// Of an `unsafeFlags(`.
  case flag(String)
}

private struct Argument {
  let label: String?
  let value: ArraySlice<Token>
}

private let callKinds: [String: ManifestTarget.Kind] = [
  "target": .regular, "executableTarget": .executable, "testTarget": .test,
]

/// Reads a manifest's text for decisions 46 and 47 alike. What it follows is a list written out, or built with `+`, `?:`,
/// `??`, an `if` or constants, and a plain assignment in a loop over `package.targets` at the top level; the rest is
/// `unfollowed`, which refuses nothing.
private struct ManifestReader {
  private let tokens: [Token]
  /// For each token the bracket it stands in, -1 for none. An opening and a closing one stand in that around them.
  private var around: [Int] = []
  private var isUnderIf: [Bool] = []
  private var uses: [String: [Int]] = [:]
  /// Each place a `let` or a `var` declares a name, or a function, a closure or a loop takes one it is given.
  private var declared: [String: [Int]] = [:]

  /// The brackets and constants that are followed into one another, of a manifest that nests them without end.
  private static let depthLimit = 64

  init(_ manifest: String) {
    tokens = lex(manifest)
    var open: [Int] = []
    var conditions = 0
    for (index, token) in tokens.enumerated() {
      if token.code == "#endif" { conditions -= 1 }
      let nested = nesting(token, countingAngles: false)
      if nested < 0 { _ = open.popLast() }
      around.append(open.last ?? -1)
      isUnderIf.append(conditions > 0)
      if nested > 0 { open.append(index) }
      if token.code == "#if" { conditions += 1 }
      if token.kind == .word, let word = token.code { uses[word, default: []].append(index) }
    }
    for index in tokens.indices {
      switch tokens[index].code {
      case "let", "var":
        // `let (a, b) = …` gives each a value that is not read, as `for (a, b) in …` does.
        declare(code(index + 1) == "(" ? Array(inside(index + 1)) : [index + 1])
      case "func", "init":
        guard !memberDots.contains(code(index - 1) ?? ""),
          let list = tokens[index...].firstIndex(where: { $0.code == "(" })
        else { continue }
        declare(inside(list).filter { around[$0] == list && code($0 + 1) == ":" })
      case "in":
        let start = tokens[..<index].lastIndex { ["{", "for"].contains($0.code) } ?? index
        declare(Array(tokens.indices[start..<index]))
      default: break
      }
    }
  }

  private mutating func declare(_ places: [Int]) {
    for place in places where tokens.indices.contains(place) && tokens[place].kind == .word {
      tokens[place].code.map { declared[$0, default: []].append(place) }
    }
  }

  private func code(_ index: Int) -> String? {
    tokens.indices.contains(index) ? tokens[index].code : nil
  }

  private func inside(_ open: Int) -> Range<Int> {
    (open + 1)..<(around[(open + 1)...].firstIndex { $0 < open } ?? tokens.endIndex)
  }

  /// The tokens from `start` to the end of an expression: a `,`, a `;`, the close of the bracket it stands in, or a line
  /// that begins another statement, as it carries on nothing of the line before.
  private func expression(from start: Int) -> ArraySlice<Token> {
    guard start < tokens.endIndex, nesting(tokens[start], countingAngles: false) >= 0 else {
      return tokens[start..<start]
    }
    let end = tokens[start...].indices.first { index in
      guard around[index] <= around[start] else { return false }
      if around[index] < around[start] || [",", ";"].contains(tokens[index].code) { return true }
      return index > start && startsAStatement(index)
    }
    return tokens[start..<(end ?? tokens.endIndex)]
  }

  private func startsAStatement(_ index: Int) -> Bool {
    let (before, token) = (tokens[index - 1], tokens[index])
    if ["let", "var", "func", "for", "import"].contains(token.code) { return true }
    guard token.line > before.line else { return false }
    let isJoined =
      before.kind == .symbol && ![")", "]", "}"].contains(before.code)
      || token.kind == .symbol && !["(", "[", "{"].contains(token.code)
    return !isJoined
  }

  /// A call's arguments, or a list's items.
  private func arguments(_ open: Int) -> [Argument] {
    var arguments: [Argument] = []
    var next = open + 1
    while next < tokens.endIndex, around[next] == open {
      let label = tokens[next].kind == .word && code(next + 1) == ":" ? tokens[next].code : nil
      let value = expression(from: min(label == nil ? next : next + 2, tokens.endIndex))
      arguments.append(Argument(label: label, value: value))
      guard code(value.endIndex) == "," else { break }
      next = value.endIndex + 1
    }
    return arguments
  }

  func targetCalls() -> [TargetCall] {
    callKinds.flatMap { word, kind in (uses[word] ?? []).map { (place: $0, kind: kind) } }
      .sorted { $0.place < $1.place }.compactMap { place, kind in
        guard code(place - 1) == ".", code(place + 1) == "(" else { return nil }
        let arguments = arguments(place + 1)
        guard let name = arguments.first(where: { $0.label == "name" })?.value,
          let line = name.first?.line
        else { return nil }
        // A dependency is written `.target(name:)` or `.target(name:condition:)`. So is a target that depends on nothing,
        // which is one for sure in the package's own list alone; anywhere else it builds no page, whichever it is.
        let list = tokens[..<max(0, around[place])].suffix(3)
        if kind == .regular, arguments.allSatisfy({ ["name", "condition"].contains($0.label) }),
          arguments.count > 1 || !list.contains(where: { $0.code == "targets" })
        {
          return nil
        }
        return TargetCall(
          kind: kind, place: place, line: line, name: word(name), arguments: arguments)
      }
  }

  // MARK: One target's list

  /// `calls` are those of one name, as the two branches of an `#if` have.
  func reading(of property: String, in calls: [TargetCall], for item: Item) -> Reading {
    let changes = changes(of: property)
    return .each(
      calls.map { reading(of: property, in: $0, changes: changes, for: item) },
      line: calls[0].line, differing: "the manifest declares the target more than once")
  }

  private func reading(
    of property: String, in call: TargetCall, changes: [Change], for item: Item
  ) -> Reading {
    if isUnderIf[call.place] {
      return .unfollowed(line: call.line, "the target is declared under #if")
    }
    // `.target(name: other.name, …)` makes a target anew, with lists of its own, of one that a call declares.
    let copy = (uses["name"] ?? []).first { place in
      code(place - 1) == "."
        && tokens[..<max(0, place - 2)].suffix(3).map(\.code) == ["(", "name", ":"]
        && (code(place - 6) == "init" || callKinds[code(place - 6) ?? ""] != nil)
    }
    if let copy {
      return .unfollowed(line: tokens[copy].line, "a target is made of another, by its name")
    }
    let given = call.arguments.first { $0.label == property }?.value
    var list = given.map { reading(of: $0, for: item) } ?? .lacks
    let changes = changes.filter { change in
      !change.loops.contains {
        $0.variable == change.receiver && reaches(call, by: $0) == false
      }
    }
    let after = { (change: Change) -> Reading? in
      let own = (path: [change.receiver, ".", property], list: list)
      let value = change.value.map { reading(of: $0, for: item, own: own) }
      return change.adds ? value.map { .any([list, $0]) } : value
    }
    for change in changes where isPlain(change, for: call) { list = after(change) ?? list }
    // Last, as a function that is called later may hold one that stands first.
    for change in changes where !isPlain(change, for: call) {
      guard list.isHad, let changed = after(change), changed.isHad else {
        return .unfollowed(
          line: tokens[change.place].line,
          "a change of .\(property) other than a plain assignment in a loop over package.targets, at the top level, that takes the target for sure"
        )
      }
      list = .each([list, changed], line: 0, differing: "")
    }
    return list
  }

  /// What is done to `target.plugins` or `target.swiftSettings`, wherever it stands.
  private struct Change {
    let place: Int
    let receiver: String?
    /// What it is given, or what is added to it; `nil` for a change of another shape (`.removeAll()`).
    let value: ArraySlice<Token>?
    let adds: Bool
    /// Each loop over `package.targets` that it stands in, the innermost first.
    let loops: [Loop]
  }

  private struct Loop {
    let start: Int
    let variable: String?
    let head: ArraySlice<Token>
    let body: Int
  }

  private func changes(of property: String) -> [Change] {
    var changes: [Change] = []
    for place in uses[property] ?? [] where memberDots.contains(code(place - 1) ?? "") {
      // Not a constant of that name in a type (`Shared.plugins`), nor what the value of the change before names.
      guard constant(tokens[max(0, place - 2)...place]) == nil,
        !(changes.last?.value?.indices.contains(place) ?? false), let change = change(at: place)
      else { continue }
      changes.append(change)
    }
    return changes
  }

  /// `nil` where the variable or property at `place` is only read.
  private func change(at place: Int) -> Change? {
    var next = place + 1
    while ["?", "!"].contains(code(next)) { next += 1 }
    var value: ArraySlice<Token>?
    var adds = false
    switch code(next) {
    case "=", "+=":
      value = expression(from: min(next + 1, tokens.endIndex))
      adds = code(next) == "+="
    case let dot? where memberDots.contains(dot):
      guard ["append", "insert"].contains(code(next + 1)), code(next + 2) == "(" else { break }
      value = arguments(next + 2).first?.value
      adds = true
    case "[": break
    default: if code(place - 1) != "&", code(place - 3) != "&" { return nil }
    }
    var loops: [Loop] = []
    var open = around[place]
    while open >= 0 {
      if let loop = loop(over: open) { loops.append(loop) }
      open = around[open]
    }
    return Change(
      place: place, receiver: code(place - 2), value: value, adds: adds, loops: loops)
  }

  /// The `for <t> in package.targets … {` whose body opens at `body`.
  private func loop(over body: Int) -> Loop? {
    guard code(body) == "{",
      let start = tokens[..<body].indices.last(where: {
        around[$0] <= around[body] && ["for", "{", "}"].contains(code($0))
      }), code(start) == "for", start + 6 <= body,
      tokens[(start + 2)..<(start + 6)].map(\.code) == ["in", "package", ".", "targets"]
    else { return nil }
    return Loop(
      start: start, variable: code(start + 1), head: tokens[(start + 6)..<body], body: body)
  }

  /// Whether the loop's `where` takes the target; `nil` where it does more than compare `<t>.type` or `<t>.name` with
  /// `==` or `!=`, joined by `&&`.
  private func reaches(_ call: TargetCall, by loop: Loop) -> Bool? {
    guard let first = loop.head.first else { return true }
    guard first.code == "where", !loop.head.contains(where: { $0.code == "||" }) else { return nil }
    var isRead = true
    for term in loop.head.dropFirst().split(whereSeparator: { $0.code == "&&" }) {
      let codes = term.map(\.code)
      var isEqual: Bool?
      if codes.starts(with: [loop.variable, ".", "type"]), codes.count == 6, codes[4] == "." {
        isEqual = codes[5] == call.kind.rawValue
      } else if codes.starts(with: [loop.variable, ".", "name"]), codes.count == 5 {
        isEqual = term.last?.literal.map { $0 == call.name }
      }
      guard let isEqual, ["==", "!="].contains(codes[3]) else {
        isRead = false
        continue
      }
      if isEqual != (codes[3] == "==") { return false }
    }
    return isRead ? true : nil
  }

  /// Whether the change is `<t>.plugins = …` in the body of a loop at the top level, which always runs and takes the
  /// target, declared before it: in `Package(…)`, or anywhere where nothing puts more into `package.targets` after it.
  private func isPlain(_ change: Change, for call: TargetCall) -> Bool {
    guard let loop = change.loops.first, loop.body == around[change.place], !change.adds,
      change.value != nil, loop.variable == change.receiver, around[loop.body] == -1,
      !isUnderIf[change.place], reaches(call, by: loop) == true, call.place < loop.start,
      !tokens[loop.body..<change.place].contains(where: {
        ["guard", "continue", "break", "return"].contains($0.code)
      })
    else { return false }
    var open = around[call.place]
    while open > 0 {
      if code(open - 1) == "Package" { return true }
      open = around[open]
    }
    return !(uses["targets"] ?? []).contains {
      $0 > loop.start && code($0 - 2) == "package" && self.change(at: $0)?.value != nil
    }
  }

  // MARK: One expression

  /// `own` is the property that an assignment names to keep what the target has (`target.plugins`), with what it has;
  /// `within` are the brackets and constants this is read through.
  private func reading(
    of value: ArraySlice<Token>, for item: Item,
    own: (path: [String?], list: Reading)? = nil, within names: [String] = []
  ) -> Reading {
    guard let first = value.first else { return .lacks }
    guard names.count < Self.depthLimit else {
      return .unfollowed(line: first.line, "it nests over \(Self.depthLimit) deep")
    }
    let inner = { (part: ArraySlice<Token>) in
      reading(of: part, for: item, own: own, within: names + [""])
    }
    let level = value.indices.filter { around[$0] == around[value.startIndex] }
    let marks = { (mark: String) in level.filter { tokens[$0].code == mark } }
    let choice = { (ways: [ArraySlice<Token>]) -> Reading in
      .each(ways.map(inner), line: first.line, differing: "the ways of a choice differ")
    }
    if first.code == "if", let last = marks("{").last, code(last - 1) == "else" {
      return choice(marks("{").map { expression(from: $0 + 1) })
    }
    if let question = marks("?").first, let colon = colon(of: question, in: level) {
      return choice([value[(question + 1)..<colon], value[(colon + 1)...]])
    }
    if let mark = marks("??").first {
      let kept = inner(value[..<mark])
      return kept.isHad || kept == .undone ? kept : choice([value[..<mark], value[(mark + 1)...]])
    }
    let sums = marks("+")
    if !sums.isEmpty {
      let ends = zip([value.startIndex] + sums.map { $0 + 1 }, sums + [value.endIndex])
      return .any(ends.map { inner(value[$0..<$1]) })
    }
    if let cast = marks("as").first { return inner(value[..<cast]) }
    if level.count == 2, ["(", "["].contains(first.code) {
      return .any(arguments(value.startIndex).map { inner($0.value) })
    }
    if value.map(\.code) == ["nil"] { return .lacks }
    if let own, value.map(\.code) == own.path { return own.list }
    if let name = constant(value), !names.contains(name) {
      return reading(ofConstant: name, for: item, within: names)
    }
    return judged(value, for: item)
      ?? .unfollowed(
        line: first.line, "what \(written(value.prefix(16)))\(value.count > 16 ? "…" : "") gives")
  }

  /// A constant has one value where one `let` declares it. One declared more than once, or a `var`, has the item where
  /// each value it is given has it, and is not followed otherwise.
  private func reading(
    ofConstant name: String, for item: Item, within names: [String]
  ) -> Reading {
    let read = { reading(of: $0, for: item, within: names + [name]) }
    let places = declared[name] ?? []
    let line = tokens[places[0]].line
    let isVar = places.contains { code($0 - 1) == "var" }
    let what =
      places.count > 1
      ? "\(name) is declared more than once"
      : isVar ? "\(name) is a var, which may change" : "\(name) is declared without a value"
    let notFollowed = Reading.unfollowed(line: line, what)
    let values = places.map { value(at: $0).map(read) ?? notFollowed }
    if places.count == 1, !isVar { return values[0] }
    let changes =
      !isVar ? [] : (uses[name] ?? []).filter { !places.contains($0) }.compactMap { change(at: $0) }
    let added = changes.map { $0.adds ? $0.value.map(read) ?? .undone : .undone }
    let all = Reading.any(values + added)
    return values.allSatisfy(\.isHad) && all.isHad
      ? all : .unfollowed(line: line, what, mayUndo: all.mayUndo)
  }

  /// The name of a constant that the whole of `value` is, by itself or through its type (`Settings.strict`).
  private func constant(_ value: ArraySlice<Token>) -> String? {
    guard value.count % 2 == 1, let name = value.last?.code, declared[name] != nil,
      value.dropLast().enumerated().allSatisfy({ offset, token in
        offset % 2 == 1 ? token.code == "." : token.code?.first?.isUppercase ?? false
      })
    else { return nil }
    return name
  }

  /// What the `let` or `var` of the name at `place` gives it.
  private func value(at place: Int) -> ArraySlice<Token>? {
    guard ["let", "var"].contains(code(place - 1)) else { return nil }
    let equals = expression(from: place).indices.first {
      around[$0] == around[place] && code($0) == "="
    }
    return equals.map { expression(from: min($0 + 1, tokens.endIndex)) }
  }

  /// A literal, or a constant of one value that is one.
  private func word(_ value: ArraySlice<Token>, depth: Int = 0) -> String? {
    if value.count == 1, value.first?.kind == .string { return value.first?.literal }
    guard depth < Self.depthLimit, let name = constant(value), let places = declared[name],
      places.count == 1, code(places[0] - 1) == "let", let given = self.value(at: places[0])
    else { return nil }
    return word(given, depth: depth + 1)
  }

  private func colon(of question: Int, in level: [Int]) -> Int? {
    var open = 0
    return level.first { index in
      guard index >= question else { return false }
      if tokens[index].code == "?" { open += 1 }
      if tokens[index].code == ":" { open -= 1 }
      return open == 0
    }
  }

  // MARK: Items

  /// `.name(…)`, or `Type.name(…)`; `nil` for another shape, and where the manifest declares a function of that name.
  private func call(_ value: ArraySlice<Token>, of type: String) -> (String, [Argument])? {
    let level = value.indices.filter { around[$0] == around[value.startIndex] }
    guard let open = level.dropLast().last, tokens[open].code == "(",
      open - value.startIndex >= 2, code(open - 2) == ".", let name = code(open - 1),
      value[..<(open - 2)].allSatisfy({ $0.kind == .word || $0.code == "." }),
      open - value.startIndex == 2 || code(open - 3) == type,
      !(uses[name] ?? []).contains(where: { code($0 - 1) == "func" })
    else { return nil }
    return (name, arguments(open))
  }

  /// What one item of the list, or one flag, is to what is looked for; `nil` for one that is not followed.
  private func judged(_ value: ArraySlice<Token>, for item: Item) -> Reading? {
    switch item {
    case .plugin(let plugin):
      // The package's own plugin may be written as its name alone.
      if let name = word(value) { return name == plugin ? .has(package: nil) : .lacks }
      guard case ("plugin", let arguments)? = call(value, of: "PluginUsage"),
        let name = arguments.first(where: { $0.label == "name" }).flatMap({ word($0.value) })
      else { return nil }
      let package = arguments.first { $0.label == "package" }.flatMap { word($0.value) }
      return name == plugin ? .has(package: package) : .lacks
    case .flag(let flag):
      return word(value).map { $0 == flag ? .has(package: nil) : .lacks }
    case .warningsAsErrors:
      return call(value, of: "SwiftSetting").flatMap { judged(setting: $0, $1) }
    }
  }

  /// A setting under a condition is none that every build has, but one that takes warnings as errors back does so under
  /// one too: the reader does not judge which of two settings the compiler takes last.
  private func judged(setting name: String, _ arguments: [Argument]) -> Reading? {
    let isConditional = arguments.contains {
      $0.label == nil && $0.value.dropFirst().first?.code == "when"
    }
    let given = arguments.first?.value ?? []
    if name == "unsafeFlags" {
      return isConditional ? .lacks : reading(of: given, for: .flag("-warnings-as-errors"))
    }
    guard ["treatAllWarnings", "treatWarning"].contains(name) else { return .lacks }
    if name == "treatWarning" {
      guard let group = word(given) else { return nil }
      if group != "DeprecatedDeclaration" { return .lacks }
    }
    switch arguments.first(where: { $0.label == "as" })?.value.suffix(2).map(\.code) {
    case [".", "error"]: return isConditional ? .lacks : .has(package: nil)
    case [".", "warning"]: return .undone
    default: return nil
    }
  }
}
