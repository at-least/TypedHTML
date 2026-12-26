/// Decision 46.
package enum WarningsAsErrors: Equatable, Sendable {
  case set
  case refused(line: Int, text: String)
  /// Neither set nor refused, with the reason the passing run's summary gives.
  case unread(String)
}

package func warningsAsErrors(manifest: String, target: String) -> WarningsAsErrors {
  var reader = ManifestReader(manifest)
  let targets = reader.targets(having: .warningsAsErrors, in: "swiftSettings")
  guard let read = targets.first(where: { $0.call.name == target }) else {
    return .unread(reader.whereDeclared(target))
  }
  switch read.answer {
  case .has: return .set
  case .unfollowed(let line, let what):
    return .unread("swiftSettings: not followed at line \(line): \(what)")
  case .lacks, .undone:
    return .refused(
      line: read.call.line,
      text:
        "target \(target) must build with warnings as errors (swiftSettings: [.treatAllWarnings(as: .error)]): some of TypedHTML's refusals (a Words in a String interpolation) are only warnings"
    )
  }
}

/// Of each target that SwiftPM has and `manifestTargets` has not, what the reader found.
package func targetsNotFound(in manifest: String) -> (_ name: String) -> String {
  ManifestReader(manifest).whereDeclared
}

/// Decision 47.
package struct ManifestTarget: Equatable, Sendable {
  /// SwiftPM's `Target.TargetType` names, as a loop's `where` compares them.
  package enum Kind: String, Sendable {
    case regular, executable, test
  }

  package enum Lint: Equatable, Sendable {
    /// With the `package:` of its `.plugin(name:package:)`, by which SwiftPM knows the plugin's package here; `nil` when
    /// that is not followed to one word or none is given, as in the package that declares the plugin.
    case applied(package: String?)
    case omitted
    /// Neither refused nor taken as applying it, with the reason the reporting run's summary gives.
    case unread(String)

    package var isApplied: Bool { if case .applied = self { true } else { false } }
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
  var reader = ManifestReader(manifest)
  return reader.targets(having: .plugin(plugin), in: "plugins").map { call, answer in
    let lint: ManifestTarget.Lint =
      switch answer {
      case _ where call.name == nil: .unread("its name: is no literal the reader follows")
      case .has(let package): .applied(package: package)
      case .lacks, .undone: .omitted
      case .unfollowed(let line, let what):
        .unread("plugins: not followed at line \(line): \(what)")
      }
    return ManifestTarget(name: call.name, line: call.line, kind: call.kind, lint: lint)
  }
}

/// Whether a list, or one item of it, has what is looked for: a plugin, or warnings as errors (decision 47).
private enum Reading: Equatable {
  /// Each way it can fall gives it, a plugin with the word of its `package:`.
  case has(package: String?)
  case lacks
  /// A setting that takes warnings as errors back, whatever else stands beside it.
  case undone
  /// With the place, and what was not followed there.
  case unfollowed(line: Int, String)

  var isHad: Bool { if case .has = self { true } else { false } }
  var isUnfollowed: Bool { if case .unfollowed = self { true } else { false } }

  /// Of a list's items, or of the terms of a sum. A plugin that one of them gives is had whatever the others are; a
  /// setting may be taken back by one that is not followed.
  static func any(_ parts: [Reading], for item: Item) -> Reading {
    let had = parts.filter(\.isHad)
    if case .plugin = item, !had.isEmpty { return one(of: had) }
    if let unfollowed = parts.first(where: \.isUnfollowed) { return unfollowed }
    return parts.contains(.undone) ? .undone : had.first ?? .lacks
  }

  /// Of the ways one thing can fall; `differing` says what it is, on `line`, where they are not alike.
  static func each(_ ways: [Reading], line: Int, differing: String) -> Reading {
    if ways.allSatisfy(\.isHad) { return one(of: ways) }
    if let first = ways.first, ways.allSatisfy({ $0 == first }) { return first }
    return ways.first(where: \.isUnfollowed) ?? .unfollowed(line: line, differing)
  }

  /// Two calls that give two words for the package give none.
  static func one(of had: [Reading]) -> Reading {
    had.allSatisfy { $0 == had[0] } ? had[0] : .has(package: nil)
  }
}

/// A `.target(`, `.executableTarget(` or `.testTarget(`.
private struct TargetCall {
  let kind: ManifestTarget.Kind
  let place: Int
  /// Its `name:`'s.
  let line: Int
  let name: String?
  let arguments: [Argument]
  /// `.target(name:)`, or `.target(name:condition:)`.
  let mayBeADependency: Bool
}

/// What is looked for in a list, `flag` in that of an `unsafeFlags(`.
private enum Item: Hashable {
  case plugin(String)
  case warningsAsErrors, flag
}

private typealias Argument = (label: String?, value: ArraySlice<Token>)

/// `<t>.plugins = …` in a loop over `package.targets`, whose `where` takes some of them.
private struct Assignment {
  let variable: String
  let value: ArraySlice<Token>
  let takes: (TargetCall) -> Bool
}

private let callKinds: [String: ManifestTarget.Kind] = [
  "target": .regular, "executableTarget": .executable, "testTarget": .test,
]

/// Reads a manifest's text for decisions 46 and 47. Decision 47 lists what it follows; the rest is `unfollowed`, which
/// refuses nothing. The reading of a list keeps what it found of each name, so it is `mutating`.
private struct ManifestReader {
  private let tokens: [Token]
  /// For each token the bracket it stands in, -1 for none. An opening and a closing one stand in that around them.
  private var around: [Int] = []
  /// Of each opening bracket, its closing one, or the manifest's end.
  private var close: [Int: Int] = [:]
  /// For each token the first one of its statement, among those in the same bracket.
  private var statement: [Int] = []
  private var isUnderIf: [Bool] = []
  private var uses: [String: [Int]] = [:]
  /// Each place a `let` or a `var` declares a name, or a function, a closure or a loop takes one it is given.
  private var declared: [String: [Int]] = [:]
  private var functions: Set<String> = []
  /// Each constant's answer, as many lists may name it, and it another twice.
  private var constants: [Item: [String: Reading]] = [:]
  /// Of each name that gives a target, whether nothing else is done with it.
  private var untouched: [String: Bool] = [:]

  /// The brackets and constants that are followed into one another, of a manifest that nests them without end.
  private static let depthLimit = 64

  init(_ manifest: String) {
    tokens = lex(manifest)
    var open: [Int] = []
    var starts = [0]
    var conditions = 0
    for (index, token) in tokens.enumerated() {
      if token.code == "#endif" { conditions -= 1 }
      let nested = nesting(token, countingAngles: false)
      if nested < 0, let last = open.popLast() {
        close[last] = index
        starts.removeLast()
      }
      around.append(open.last ?? -1)
      if index - 1 == around[index] || startsAStatement(index) { starts[open.count] = index }
      statement.append(starts[open.count])
      isUnderIf.append(conditions > 0)
      if nested > 0 {
        open.append(index)
        starts.append(index + 1)
      }
      if token.code == "#if" { conditions += 1 }
      if token.kind == .word, let word = token.code { uses[word, default: []].append(index) }
    }
    for index in open { close[index] = tokens.endIndex }
    var opener = 0
    for index in tokens.indices {
      switch tokens[index].code {
      case "{", "for": opener = index
      case "let", "var": declareEach(after: index)
      case "func", "init":
        guard !memberDots.contains(code(index - 1) ?? ""),
          let list = tokens[index...].firstIndex(where: { $0.code == "(" })
        else { continue }
        code(index + 1).map { _ = functions.insert($0) }
        declare(inside(list).filter { around[$0] == list && code($0 + 1) == ":" })
      // In brackets it is a label: `path(in: "Sources")`.
      case "in" where !["(", "["].contains(code(around[index])): declare(opener..<index)
      default: break
      }
    }
  }

  /// Each name of a `let` or a `var`, `let a = 1, b: Int = 2`. One after a "," has a type or a value, or the next "," right
  /// after it, which tells it from a condition of the `if` that the `let` stands in.
  private mutating func declareEach(after keyword: Int) {
    var next = keyword + 1
    repeat {
      // `let (a, b) = …` gives each a value that is not read, as `for (a, b) in …` does.
      declare(code(next) == "(" ? inside(next) : next..<(next + 1))
      next = expression(from: next).endIndex + 1
    } while code(next - 1) == "," && [":", "=", ","].contains(code(next + 1))
  }

  private mutating func declare(_ places: some Sequence<Int>) {
    for place in places where tokens.indices.contains(place) && tokens[place].kind == .word {
      code(place).map { declared[$0, default: []].append(place) }
    }
  }

  private func code(_ index: Int) -> String? {
    tokens.indices.contains(index) ? tokens[index].code : nil
  }

  private func inside(_ open: Int) -> Range<Int> { (open + 1)..<(close[open] ?? open + 1) }

  /// The tokens from `start` to the end of an expression: a `,`, a `;`, the close of the bracket it stands in, or a line
  /// that begins another statement, as it carries on nothing of the line before.
  private func expression(from start: Int) -> ArraySlice<Token> {
    let start = min(start, tokens.endIndex)
    var end = start
    while end < tokens.endIndex, around[end] == around[start],
      nesting(tokens[end], countingAngles: false) >= 0, ![",", ";"].contains(tokens[end].code),
      end == start || !startsAStatement(end)
    {
      end = close[end].map { $0 + 1 } ?? end + 1
    }
    return tokens[start..<min(end, tokens.endIndex)]
  }

  private func startsAStatement(_ index: Int) -> Bool {
    guard index > 0 else { return true }
    let (before, token) = (tokens[index - 1], tokens[index])
    if before.code == ";" || ["let", "var", "func", "for"].contains(token.code) { return true }
    guard token.line > before.line, token.code != "where" else { return false }
    return (before.kind != .symbol || [")", "]", "}"].contains(before.code))
      && (token.kind != .symbol || ["(", "[", "{"].contains(token.code))
  }

  /// A call's arguments, or a list's items.
  private func arguments(_ open: Int) -> [Argument] {
    var arguments: [Argument] = []
    var next = open + 1
    while next < tokens.endIndex, around[next] == open {
      let label = tokens[next].kind == .word && code(next + 1) == ":" ? tokens[next].code : nil
      let value = expression(from: label == nil ? next : next + 2)
      arguments.append((label, value))
      guard code(value.endIndex) == "," else { break }
      next = value.endIndex + 1
    }
    return arguments
  }

  // MARK: Targets

  /// Each target once, a name declared twice with what both give it, and each call whose name is not followed.
  mutating func targets(having item: Item, in property: String) -> [(
    call: TargetCall, answer: Reading
  )] {
    let calls = targetCalls().filter { !$0.mayBeADependency }
    let assignments = assignments(of: property)
    let ways = Dictionary(grouping: calls.filter { $0.name != nil }, by: \.name)
      .mapValues { $0.map { reading(of: property, in: $0, assignments, for: item) } }
    let twice = "the manifest declares the target more than once"
    var named: Set<String?> = []
    return calls.filter { $0.name == nil || named.insert($0.name).inserted }.map { call in
      (call, ways[call.name].map { .each($0, line: call.line, differing: twice) } ?? .lacks)
    }
  }

  /// Every `.target(`, `.executableTarget(` and `.testTarget(` with a `name:`, in the manifest's order.
  private func targetCalls() -> [TargetCall] {
    callKinds.flatMap { word, kind in (uses[word] ?? []).map { (place: $0, kind: kind) } }
      .sorted { $0.place < $1.place }.compactMap { place, kind in
        guard code(place - 1) == ".", code(place + 1) == "(" else { return nil }
        let arguments = arguments(place + 1)
        guard let name = arguments.first(where: { $0.label == "name" })?.value,
          let line = name.first?.line
        else { return nil }
        // A target that depends on nothing is written so too, but is one for sure in the package's own list alone.
        let isBare =
          kind == .regular && arguments.allSatisfy { ["name", "condition"].contains($0.label) }
          && (arguments.count > 1
            || !tokens[..<max(0, around[place])].suffix(3).contains { $0.code == "targets" })
        return TargetCall(
          kind: kind, place: place, line: line, name: word(name), arguments: arguments,
          mayBeADependency: isBare)
      }
  }

  /// Of a target that SwiftPM has and `targets(having:in:)` has not.
  func whereDeclared(_ name: String) -> String {
    let calls = targetCalls()
    if let bare = calls.first(where: { $0.name == name && $0.mayBeADependency }) {
      return
        ".target(name: \"\(name)\") at line \(bare.line), which gives nothing but a name, may be a dependency"
    }
    let places = calls.filter { $0.name == nil && !$0.mayBeADependency }.map { "\($0.line)" }
    let unnamed = "; a name: it does not follow is at line \(places.joined(separator: ", "))"
    return "the reader does not follow where the manifest declares it"
      + (places.isEmpty ? "" : unnamed)
  }

  private mutating func reading(
    of property: String, in call: TargetCall, _ assignments: (plain: [Assignment], other: Int?),
    for item: Item
  ) -> Reading {
    let kind = code(call.place) ?? ""
    let why: String? =
      if isUnderIf[call.place] {
        "the target is declared under #if"
      } else if functions.contains(kind) {
        "the manifest declares a \(kind) of its own"
      } else if !isUntouched(call.place, to: call.place + 1) {
        "what is done to the target, or to a list or a name that gives it"
      } else {
        nil
      }
    if let why { return .unfollowed(line: call.line, why) }
    if let place = assignments.other {
      let plain = "<t>.\(property) = … in a loop over package.targets at the top level"
      return .unfollowed(line: tokens[place].line, "\(property) is used other than as \(plain)")
    }
    if let place = (uses["targets"] ?? []).first(where: { !isFollowed(targets: $0) }) {
      let what = "package.targets is used other than by append, insert, += or a loop over it whole"
      return .unfollowed(line: tokens[place].line, what)
    }
    let given = call.arguments.first { $0.label == property }
    var list = given.map { reading(of: $0.value, for: item) } ?? .lacks
    for assignment in assignments.plain where assignment.takes(call) {
      let own = (path: [assignment.variable, ".", property], list: list)
      list = reading(of: assignment.value, for: item, own: own)
    }
    return list
  }

  /// Whether the `targets` at `place` leaves each target that the package has as it is: a label or a declaration, a name
  /// of the manifest's own that is only read, the package's own that are given more, or the whole list that a `for` goes
  /// over.
  private func isFollowed(targets place: Int) -> Bool {
    if isNoUse(place) || isRead(place) || isGivenMore(place) { return true }
    let start = code(place - 1) == "." ? place - 2 : place
    return code(start - 1) == "in" && code(statement[place]) == "for"
      && ["{", "where"].contains(code(place + 1))
  }

  /// Whether nothing is done with what is written from `place` to `end` (a bracket's close, for one that opens), or with
  /// the list, the constant or the function that gives it, but to give it to the package: another call may make another
  /// target of it.
  private mutating func isUntouched(_ place: Int, to end: Int) -> Bool {
    let end = close[end] ?? end
    let next = code(end + 1) ?? ""
    if memberDots.contains(next) || ["[", "("].contains(next) && !startsAStatement(end + 1) {
      return false
    }
    let open = around[place]
    if code(open) == "(" {
      let before = tokens[max(0, open - 1)]
      if before.code == "Package" { return code((close[open] ?? open) + 1) != "." }
      let isACall = before.kind == .word || nesting(before, countingAngles: false) < 0
      if isACall, !["append", "insert"].contains(before.code) { return false }
    }
    if open >= 0, code(open) != "{" { return isUntouched(open, to: open) }
    let start = statement[place]
    switch code(start) {
    case "let", "var", "func": return isUntouched(code(start + 1) ?? "")
    case "package": return true
    case "for": return code(start + 2) == "in" && isUntouched(code(start + 1) ?? "")
    case let list? where list != "return" && [".", "+="].contains(code(start + 1)):
      return isUntouched(list)
    default: return open >= 0 && isUntouched(open, to: open)
    }
  }

  private mutating func isUntouched(_ name: String) -> Bool {
    if untouched[name] == nil {
      untouched[name] = true
      untouched[name] = (uses[name] ?? []).allSatisfy { place in
        isNoUse(place) || isGivenMore(place)
          || isUntouched(place, to: code(place + 1) == "(" ? place + 1 : place)
      }
    }
    return untouched[name] ?? true
  }

  private func isGivenMore(_ place: Int) -> Bool {
    code(place + 1) == "+="
      || code(place + 1) == "." && ["append", "insert"].contains(code(place + 2))
  }

  /// An argument's label, or where the manifest declares the name.
  private func isNoUse(_ place: Int) -> Bool {
    code(place + 1) == ":" && ["(", ","].contains(code(place - 1)) || code(place - 1) == "func"
      || (declared[code(place) ?? ""] ?? []).contains(place)
  }

  // MARK: Loops over the targets

  /// Those that give `property`, or the place of its first use that is none and that may change it. A mere read is one
  /// too, as telling the two apart takes more than the uses met are worth.
  private func assignments(of property: String) -> (plain: [Assignment], other: Int?) {
    var plain: [Assignment] = []
    for place in uses[property] ?? [] where !isNoUse(place) && !isRead(place) {
      // What the assignment before names to keep what the target has.
      if let last = plain.last, last.value.indices.contains(place) { continue }
      guard let assignment = assignment(at: place) else { return ([], place) }
      plain.append(assignment)
    }
    return (plain, nil)
  }

  /// Whether a name that the manifest declares stands at `place`, by itself or through its type, and is only read.
  private func isRead(_ place: Int) -> Bool {
    let next = code(place + 1) ?? ""
    if next == "(" { return functions.contains(code(place) ?? "") }
    let start = code(place - 1) == "." ? max(0, place - 2) : place
    return constant(tokens[start...place]) != nil && code(start - 1) != "&"
      && !isInAssignedBrackets(place)
      && (!["=", "+=", "?", "!", "[", ".", "?.", "!."].contains(next)
        || startsAStatement(place + 1))
  }

  /// `(plugins, path) = ([], nil)`.
  private func isInAssignedBrackets(_ place: Int) -> Bool {
    var open = around[place]
    while code(open) == "(" {
      if code((close[open] ?? open) + 1) == "=" { return true }
      open = around[open]
    }
    return false
  }

  /// `nil` unless it always runs, and on each target that its `where` names.
  private func assignment(at place: Int) -> Assignment? {
    let body = around[place]
    guard code(place + 1) == "=", code(place - 1) == ".", statement[place] == place - 2,
      let variable = code(place - 2), !isUnderIf[place], code(body) == "{", around[body] == -1
    else { return nil }
    let start = statement[body]
    let leaving: Set = ["guard", "continue", "break", "return", "throw"]
    let head = tokens[start..<body].map(\.code)
    guard head.starts(with: ["for", variable, "in", "package", ".", "targets"]),
      !tokens[inside(body)].contains(where: { leaving.contains($0.code ?? "") }),
      !(uses["targets"] ?? []).contains(where: {
        code($0 - 1) == "." && isGivenMore($0) && ($0 > start || around[$0] >= 0)
      })
    else { return nil }
    // `where <t>.type == .test && <t>.name != "Site"`.
    var terms: [(isType: Bool, value: String, isEqual: Bool)] = []
    for term in tokens[(start + 6)..<body].split(whereSeparator: {
      ["where", "&&"].contains($0.code)
    }) {
      let codes = term.map(\.code)
      let isType = codes.count == 6
      guard isType && codes[4] == "." || codes.count == 5, ["==", "!="].contains(codes[3]),
        codes[..<3] == [variable, ".", isType ? "type" : "name"],
        let value = isType ? codes[5] : term.last?.literal
      else { return nil }
      terms.append((isType, value, codes[3] == "=="))
    }
    return Assignment(variable: variable, value: expression(from: place + 2)) { call in
      terms.allSatisfy { (($0.isType ? call.kind.rawValue : call.name) == $0.value) == $0.isEqual }
    }
  }

  // MARK: One expression

  /// `own` is the property that an assignment names to keep what the target has (`target.plugins`), with what it has;
  /// `depth` counts the brackets and constants this is read through.
  private mutating func reading(
    of value: ArraySlice<Token>, for item: Item, own: (path: [String?], list: Reading)? = nil,
    depth: Int = 0
  ) -> Reading {
    guard let first = value.first else { return .lacks }
    guard depth < Self.depthLimit else {
      return .unfollowed(line: first.line, "it nests over \(Self.depthLimit) deep")
    }
    func inner(_ part: ArraySlice<Token>) -> Reading {
      reading(of: part, for: item, own: own, depth: depth + 1)
    }
    let level = Array(
      sequence(first: value.startIndex) { [close] in close[$0] ?? $0 + 1 }
        .prefix { $0 < value.endIndex })
    func marks(_ mark: String) -> [Int] { level.filter { code($0) == mark } }
    let choice = { (ways: [Reading]) -> Reading in
      .each(ways, line: first.line, differing: "the ways of a choice differ")
    }
    if first.code == "if", let last = marks("{").last, code(last - 1) == "else" {
      return choice(marks("{").map { inner(expression(from: $0 + 1)) })
    }
    if let question = marks("?").first, let colon = marks(":").first,
      !marks("?").dropFirst().contains(where: { $0 < colon })
    {
      return choice([inner(value[(question + 1)..<colon]), inner(value[(colon + 1)...])])
    }
    if let mark = marks("??").first {
      let kept = inner(value[..<mark])
      return kept.isHad || kept == .undone ? kept : choice([kept, inner(value[(mark + 1)...])])
    }
    let sums = marks("+")
    if !sums.isEmpty {
      let ends = zip([value.startIndex] + sums.map { $0 + 1 }, sums + [value.endIndex])
      return .any(ends.map { inner(value[$0..<$1]) }, for: item)
    }
    if let cast = marks("as").first { return inner(value[..<cast]) }
    if level.count == 2, ["(", "["].contains(first.code) {
      return .any(arguments(value.startIndex).map { inner($0.value) }, for: item)
    }
    if written(value) == "nil" { return .lacks }
    if let own, value.map(\.code) == own.path { return own.list }
    if let name = constant(value) { return reading(ofConstant: name, for: item, depth: depth) }
    return judged(value, for: item)
      ?? .unfollowed(
        line: first.line, "what \(written(value.prefix(16)))\(value.count > 16 ? "…" : "") gives")
  }

  private mutating func reading(ofConstant name: String, for item: Item, depth: Int) -> Reading {
    if let known = constants[item]?[name] { return known }
    let places = declared[name] ?? []
    let why =
      places.count > 1
      ? "is declared more than once"
      : code(places[0] - 1) == ","
        ? "is declared after a \",\", where its value is not read"
        : code(places[0] - 1) != "var"
          ? "is declared without a value"
          : expression(from: places[0]).contains { $0.code == "=" }
            ? "is a var, which may change" : "is a var that is computed, or given its value later"
    let line = tokens[places[0]].line
    // What a constant that names itself finds too.
    constants[item, default: [:]][name] = .unfollowed(line: line, "\(name) \(why)")
    let answer = given(name).map { reading(of: $0, for: item, depth: depth + 1) }
    if let answer { constants[item, default: [:]][name] = answer }
    return answer ?? .unfollowed(line: line, "\(name) \(why)")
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

  /// What the one `let` that declares a name gives it.
  private func given(_ constant: String) -> ArraySlice<Token>? {
    guard let places = declared[constant], places.count == 1, code(places[0] - 1) == "let" else {
      return nil
    }
    let equals = expression(from: places[0]).indices.first {
      around[$0] == around[places[0]] && code($0) == "="
    }
    return equals.map { expression(from: $0 + 1) }
  }

  /// A literal, or a constant that is one.
  private func word(_ value: ArraySlice<Token>, depth: Int = 0) -> String? {
    if value.count == 1, value.first?.kind == .string { return value.first?.literal }
    guard depth < Self.depthLimit else { return nil }
    return constant(value).flatMap(given).flatMap { word($0, depth: depth + 1) }
  }

  // MARK: Items

  /// `.name(…)`, or `Type.name(…)`; `nil` for another shape, and where the manifest declares that name itself.
  private func call(_ value: ArraySlice<Token>, of type: String) -> (String, [Argument])? {
    let path = value.prefix { $0.code != "(" }
    guard let name = path.last?.code, close[path.endIndex] == value.endIndex - 1,
      [".\(name)", "\(type).\(name)", "Target.\(type).\(name)"].contains(written(path)),
      !functions.contains(name), declared[name] == nil
    else { return nil }
    return (name, arguments(path.endIndex))
  }

  /// What one item of the list, or one flag, is to what is looked for; `nil` for one that is not followed.
  private mutating func judged(_ value: ArraySlice<Token>, for item: Item) -> Reading? {
    switch item {
    case .plugin(let plugin):
      // The package's own plugin may be written as its name alone.
      if let name = word(value) { return name == plugin ? .has(package: nil) : .lacks }
      guard case ("plugin", let arguments)? = call(value, of: "PluginUsage"),
        let name = arguments.first(where: { $0.label == "name" }).flatMap({ word($0.value) })
      else { return nil }
      let package = arguments.first { $0.label == "package" }.flatMap { word($0.value) }
      return name == plugin ? .has(package: package) : .lacks
    case .flag:
      switch word(value) {
      case nil, "-Werror", "-Wwarning": return nil
      case "-warnings-as-errors": return .has(package: nil)
      case "-no-warnings-as-errors": return .undone
      default: return .lacks
      }
    case .warningsAsErrors:
      return call(value, of: "SwiftSetting").flatMap { judged(setting: $0, $1) }
    }
  }

  /// A setting under a condition is none that every build has, but one that takes warnings as errors back does so under
  /// one too: the reader does not judge which of two settings the compiler takes last.
  private mutating func judged(setting name: String, _ arguments: [Argument]) -> Reading? {
    let given = arguments.first?.value ?? []
    let answer: Reading
    switch name {
    case "unsafeFlags": answer = reading(of: given, for: .flag)
    case "treatWarning" where word(given) != "DeprecatedDeclaration":
      return word(given).map { _ in .lacks }
    case "treatAllWarnings", "treatWarning":
      switch arguments.first(where: { $0.label == "as" }).map({ written($0.value) }) {
      case ".error", "WarningLevel.error": answer = .has(package: nil)
      case ".warning", "WarningLevel.warning": answer = .undone
      default: return nil
      }
    // `SwiftSetting`'s others.
    case "define", "defaultIsolation", "enableExperimentalFeature", "enableUpcomingFeature",
      "interoperabilityMode", "strictMemorySafety", "swiftLanguageMode", "swiftLanguageVersion":
      return .lacks
    default: return nil
    }
    let condition = arguments.dropFirst(name == "treatWarning" ? 2 : 1).first?.value
    guard answer.isHad, let condition, written(condition) != "nil" else { return answer }
    return call(condition, of: "BuildSettingCondition")?.0 == "when" ? .lacks : nil
  }
}
