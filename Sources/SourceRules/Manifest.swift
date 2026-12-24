/// Decision 46.
package enum WarningsAsErrors: Equatable, Sendable {
  case set
  case refused(line: Int, text: String)
  /// Neither set nor refused, with the reason the passing run's summary gives.
  case unread(String)
}

package func warningsAsErrors(manifest: String, target: String) -> WarningsAsErrors {
  let tokens = lex(manifest)
  let call = targetCalls(tokens).first { $0.name == target }
  if call?.underIf == true { return .unread("it is declared under #if") }
  let own = call?.arguments["swiftSettings"].map { resolved($0, in: tokens).text } ?? ""
  // A loop's `<t>.swiftSettings =` replaces what the target gave, or adds to it where it names `<t>.swiftSettings`.
  let reader = settingsReader(tokens)
  var holds = call?.arguments["swiftSettings"].map { reader.holds($0) } ?? .never
  var written = [own]
  // A loop that may reach the target and changes swiftSettings in a way the reader does not follow (a forEach, a
  // condition in its body) may undo what the target sets.
  var unfollowed = false
  for loop in targetLoops(tokens) {
    let reaches = loop.reaches(name: call?.name, kind: call?.kind)
    guard reaches != false, changesSwiftSettings(loop.body, in: tokens) else { continue }
    guard reaches == true,
      let assigned = unconditionalAssignment(
        of: "swiftSettings", in: loop.body, variable: loop.variable, tokens: tokens)
    else {
      unfollowed = true
      continue
    }
    let text = resolved(assigned, in: tokens).text
    let given = reader.holds(assigned, own: [loop.variable, ".", "swiftSettings"])
    holds = text.contains("\(loop.variable).swiftSettings") ? .any([holds, given]) : given
    written.append(text)
  }
  // Decision 46: a `.warning` setting anywhere refuses.
  if holds == .always && !written.contains(where: downgradesWarnings) {
    return unfollowed
      ? .unread(
        "a loop over package.targets changes its swiftSettings in a way the reader does not follow")
      : .set
  }
  guard let call else {
    return .unread(declaredOtherwise(target))
  }
  return .refused(
    line: call.line,
    text:
      "target \(target) must build with warnings as errors (swiftSettings: [.treatAllWarnings(as: .error)]): some of TypedHTML's refusals (a Words in a String interpolation) are only warnings"
      + (holds == .perhaps
        ? "; its swiftSettings: hold that setting in one branch of a choice alone, or in what a call or a closure is given: write it where every build has it"
        : "")
  )
}

private func settingsReader(_ tokens: [Token]) -> ListReader {
  ListReader(
    tokens: tokens, named: setsWarningsAsErrors,
    item: { call, open in
      guard open > call.startIndex + 1, tokens[open - 2].code == ".",
        ["treatAllWarnings", "treatWarning", "unsafeFlags"].contains(tokens[open - 1].code)
      else { return nil }
      return setsWarningsAsErrors(resolved(call, in: tokens).text) ? .always : .never
    })
}

/// Any `.swiftSettings` but the `swiftSettings:` label: a change through the loop's variable or another way.
private func changesSwiftSettings(_ body: ArraySlice<Token>, in tokens: [Token]) -> Bool {
  body.indices.dropFirst().contains {
    tokens[$0].code == "swiftSettings" && tokens[$0 - 1].code == "." && tokens[$0 + 1].code != ":"
  }
}

/// A `.target(`, `.executableTarget(` or `.testTarget(` that is no dependency, with the arguments at its own level.
private struct TargetCall {
  let kind: ManifestTarget.Kind
  let line: Int
  /// `nil` when its `name:` is no literal, nor a constant of one value the reader follows to one.
  let name: String?
  let arguments: [String: ArraySlice<Token>]
  let underIf: Bool
}

private func targetCalls(_ tokens: [Token]) -> [TargetCall] {
  var calls: [TargetCall] = []
  var conditionDepth = 0
  let dependencies = opensInDependencies(tokens)
  for index in tokens.indices.dropFirst().dropLast() {
    if tokens[index].code == "#if" { conditionDepth += 1 }
    if tokens[index].code == "#endif" { conditionDepth -= 1 }
    guard let kind = tokens[index].code.flatMap({ callKinds[$0] }), tokens[index - 1].code == ".",
      tokens[index + 1].code == "(", !dependencies.contains(index + 1)
    else { continue }
    var arguments: [String: ArraySlice<Token>] = [:]
    var depth = 0
    for position in (index + 1)..<max(index + 1, tokens.count - 2) {
      let code = tokens[position].code
      if ["(", "[", "{"].contains(code) { depth += 1 }
      if [")", "]", "}"].contains(code) {
        depth -= 1
        if depth == 0 { break }
      }
      guard depth == 1, let label = code, tokens[position + 1].code == ":",
        ["(", ","].contains(tokens[position - 1].code)
      else { continue }
      arguments[label] = expression(tokens, from: position + 2)
    }
    // A `.target(name:condition:)` is a dependency wherever it stands.
    guard let nameValue = arguments["name"], let first = nameValue.first,
      arguments["condition"] == nil
    else { continue }
    calls.append(
      TargetCall(
        kind: kind, line: first.line,
        name: literal(resolved(nameValue, in: tokens, isOneWord: true)),
        arguments: arguments, underIf: conditionDepth > 0))
  }
  return calls
}

/// A `for <t> in package.targets [where …] { … }` or a `package.targets.forEach { … }`.
private struct TargetLoop {
  let variable: String
  /// The `where`'s terms, none when it has none; `nil` when the reader does not follow which targets it reaches.
  let conditions: [(field: String, equal: Bool, value: String)]?
  let body: ArraySlice<Token>

  /// Whether the loop reaches a target of this name and kind; `nil` when the reader cannot tell.
  func reaches(name: String?, kind: ManifestTarget.Kind?) -> Bool? {
    guard let conditions else { return nil }
    for condition in conditions {
      guard let value = condition.field == "type" ? kind?.rawValue : name else { return nil }
      if (value == condition.value) != condition.equal { return false }
    }
    return true
  }
}

private func targetLoops(_ tokens: [Token]) -> [TargetLoop] {
  var loops: [TargetLoop] = []
  var conditionDepth = 0
  for index in tokens.indices.dropLast(6) {
    if tokens[index].code == "#if" { conditionDepth += 1 }
    if tokens[index].code == "#endif" { conditionDepth -= 1 }
    let isFor =
      tokens[index].code == "for" && tokens[index + 2].code == "in"
      && tokens[(index + 3)..<(index + 6)].map(\.code) == ["package", ".", "targets"]
    let isForEach =
      tokens[index..<(index + 6)].map(\.code) == ["package", ".", "targets", ".", "forEach", "{"]
    guard isFor || isForEach else { continue }
    guard let variable = isFor ? tokens[index + 1].code : "$0",
      let open = loopBody(tokens, from: isFor ? index + 6 : index + 5)
    else { continue }
    // The loop a cut manifest ends in has no body when its `{` is the last token.
    let body = tokens[(open + 1)..<max(open + 1, blockEnd(tokens, from: open))]
    loops.append(
      TargetLoop(
        variable: variable,
        // A loop under #if reaches the targets of some builds alone.
        conditions: isFor && conditionDepth == 0
          ? conditions(tokens[(index + 6)..<open], variable: variable) : nil,
        body: body))
  }
  return loops
}

/// The place of each `(` and `[` and `{` in what a `Target.Dependency` is written in, at any depth: what an argument or a
/// property `dependencies` is given, and what a constant or a function whose type names `Dependency` holds. A
/// `.target(` there is no target of the package. Read in one pass, as a manifest may have hundreds.
private func opensInDependencies(_ tokens: [Token]) -> Set<Int> {
  /// One bracket's inside, or the manifest's own level.
  struct Level {
    /// The bracket stands in a dependency's place itself.
    let isInside: Bool
    /// The value being read is one of dependencies.
    var isValue = false
    /// The type or signature being read names `Dependency`.
    var namesDependency = false
    var declared: String?
  }
  var opens: Set<Int> = []
  var constants: Set<String> = []
  var levels = [Level(isInside: false)]
  var level: Level {
    get { levels[levels.count - 1] }
    set { levels[levels.count - 1] = newValue }
  }
  for index in tokens.indices {
    let code = tokens[index].code
    let before = index > 0 ? tokens[index - 1].code : nil
    if [",", ";"].contains(code) || code.map(statementKeywords.contains) ?? false
      || startsAStatement(index, in: tokens)
    {
      level = Level(isInside: level.isInside)
    }
    if ["let", "var"].contains(before) { level.declared = code }
    if code == "Dependency" { level.namesDependency = true }
    if code == ":", before == "dependencies" { level.isValue = true }
    if ["=", "+="].contains(code) {
      if level.namesDependency, let name = level.declared { constants.insert(name) }
      level.isValue =
        level.namesDependency || before == "dependencies"
        || before.map(constants.contains) ?? false
    }
    switch nesting(tokens[index], countingAngles: false) {
    case 1:
      let isInside =
        level.isInside || level.isValue || code == "{" && level.namesDependency
        || code == "("
          && (tokens[..<index].suffix(3).map(\.code) == ["dependencies", ".", "append"]
            || index >= 3 && tokens[index - 3].code == "Dependency")
      if isInside { opens.insert(index) }
      levels.append(Level(isInside: isInside))
    case -1 where levels.count > 1:
      // A type written in brackets (`[Target.Dependency]`) names it for the declaration around them.
      let closed = levels.removeLast()
      if closed.namesDependency { level.namesDependency = true }
    default: break
    }
  }
  return opens
}

private func expression(_ tokens: [Token], from start: Int) -> ArraySlice<Token> {
  var depth = 0
  var end = start
  while end < tokens.count {
    let code = tokens[end].code
    let startsAStatement = end > start && code.map(statementKeywords.contains) ?? false
    if depth == 0 && ([",", ";"].contains(code) || startsAStatement) { break }
    if ["(", "[", "{"].contains(code) { depth += 1 }
    if [")", "]", "}"].contains(code) {
      depth -= 1
      if depth < 0 { break }
    }
    end += 1
  }
  return tokens[start..<end]
}

private let statementKeywords: Set<String> = ["let", "var", "func", "for", "if", "import"]

/// Under a `.when` too: a downgrade in some builds is one still.
private func downgradesWarnings(_ settingsText: String) -> Bool {
  settingsText.contains("treatAllWarnings(as:.warning")
    || settingsText.contains("treatWarning(\"DeprecatedDeclaration\",as:.warning")
}

private func setsWarningsAsErrors(_ settingsText: String) -> Bool {
  // A setting under `.when` does not count: the builds it leaves out would only warn.
  settingsText.contains("treatAllWarnings(as:.error)")
    || settingsText.contains("treatWarning(\"DeprecatedDeclaration\",as:.error)")
    || unconditionedFlags(in: settingsText).contains("\"-warnings-as-errors\"")
}

/// The expression's text, each constant it names replaced where it stands by its own expression's text; `unread` when
/// it names a word no `let` or `var` declares (a function, a loop's variable) or a constant reached from itself. An
/// argument label and an implicit member are no constant's name; a member named through its type (`Settings.strict`)
/// is. A constant given several values is read as its first, but where `isOneWord` or it is a `package:`, itself or through
/// another constant: there its name is left.
private func resolved(_ value: ArraySlice<Token>, in tokens: [Token], isOneWord: Bool = false) -> (
  text: String, unread: Bool
) {
  var unread = false
  func substituted(
    _ value: ArraySlice<Token>, reaching: Set<String>, isPackage: Bool
  ) -> String {
    var resolvedText = ""
    for index in value.indices {
      let token = tokens[index]
      guard token.kind == .word, let word = token.code, index > 1,
        !isImplicitMember(index, in: tokens),
        !(index + 1 < tokens.count && tokens[index + 1].code == ":"
          && ["(", ","].contains(tokens[index - 1].code))
      else {
        // Not `token.written`: a raw string `#"Site"#` is compared as `"Site"` is.
        if token.kind == .string, let literal = token.literal {
          resolvedText += "\"\(literal)\""
        } else {
          resolvedText += token.written
        }
        continue
      }
      let isPackage =
        isPackage || tokens[index - 1].code == ":" && tokens[index - 2].code == "package"
      // The first of several values could be a word SwiftPM refuses.
      if isPackage && placesGivingAValue(to: word, in: tokens) > 1 {
        unread = unread || isOneWord
        resolvedText += word
        continue
      }
      guard !reaching.contains(word),
        let value = declarations(of: word, in: tokens).first?.value
      else {
        unread = true
        resolvedText += word
        continue
      }
      resolvedText += substituted(
        value, reaching: reaching.union([word]), isPackage: isPackage)
    }
    return resolvedText
  }
  let read = substituted(value, reaching: [], isPackage: isOneWord)
  return (read, unread)
}

/// Each `let` or `var` of this name: the tokens of its type, and its value, `nil` where the declaration gives none (a
/// computed property, a value assigned later).
private func declarations(of name: String, in tokens: [Token]) -> [(
  type: ArraySlice<Token>, value: ArraySlice<Token>?
)] {
  tokens.indices.dropFirst().filter {
    tokens[$0].code == name && ["let", "var"].contains(tokens[$0 - 1].code)
  }.map { declared in
    let line = statement(tokens, from: declared)
    let end =
      line.indices.first { ["=", "{"].contains(tokens[$0].code) } ?? line.endIndex
    let isGiven = end < line.endIndex && tokens[end].code == "="
    return (
      tokens[(declared + 1)..<max(declared + 1, end)],
      isGiven ? statement(tokens, from: end + 1) : nil
    )
  }
}

/// At how many places a constant of this name is declared (in each branch of an `#if`) or, where it is a `var`, assigned;
/// an assignment to a property of the same name (`target.path =`) is none.
private func placesGivingAValue(to name: String, in tokens: [Token]) -> Int {
  tokens.indices.dropFirst().dropLast().count {
    tokens[$0].code == name
      && (["let", "var"].contains(tokens[$0 - 1].code)
        || tokens[$0 - 1].code != "." && ["=", "+="].contains(tokens[$0 + 1].code))
  }
}

private func isImplicitMember(_ index: Int, in tokens: [Token]) -> Bool {
  let before = tokens[index - 2]
  return tokens[index - 1].code == "." && before.kind != .word && ![")", "]"].contains(before.code)
}

private func unconditionedFlags(in settingsText: String) -> String {
  settingsText.split(separator: "unsafeFlags([", omittingEmptySubsequences: false).dropFirst()
    .compactMap { call in
      let flags = call.prefix { $0 != "]" }
      return call.dropFirst(flags.count).hasPrefix("])") ? String(flags) : nil
    }.joined(separator: ",")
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
    /// in this manifest; `nil` when that is no literal, nor a constant of one value the reader follows to one, when two
    /// such calls give two words, or when none is given, as only in the package that declares the plugin.
    case applied(package: String?)
    case omitted
    /// Neither refused nor taken as applying it, with the reason the reporting run's summary gives.
    case unread(String)

    package var isApplied: Bool {
      if case .applied = self { true } else { false }
    }
  }

  /// `nil` when its `name:` is no literal, nor a constant of one value the reader follows to one.
  package let name: String?
  package let line: Int
  package let kind: Kind
  package let lint: Lint
}

/// The text a `plugins:` list holds, spaces left out, where it applies the plugin of this name.
private func pluginText(_ plugin: String) -> String { ".plugin(name:\"\(plugin)\"" }

/// The `package:` of the calls of `lintPluginText` in the resolved text, where they give one.
private func package(in text: String, lintPluginText: String) -> String? {
  // A choice between two calls (`local ? … : …`) has a word for each.
  let packages = Set(
    text.ranges(of: lintPluginText).map { package(after: $0.upperBound, in: text) })
  return packages.count == 1 ? packages.first ?? nil : nil
}

/// Whether a list, or one item of it, holds what is looked for (the plugin, a setting).
private enum Holds {
  /// Whichever way each choice in it falls.
  case always
  /// It is named, but in one branch of a choice alone, or in what a call or a closure is given.
  case perhaps
  case never
  /// Not named, beside a word the reader does not follow.
  case unread

  /// Of a list's items, or of the terms of a sum.
  static func any(_ parts: [Holds]) -> Holds {
    [.always, .perhaps, .unread].first(where: parts.contains) ?? .never
  }

  /// Of the branches of a choice, or a constant's values.
  static func each(_ parts: [Holds]) -> Holds {
    guard let first = parts.first, !parts.allSatisfy({ $0 == first }) else {
      return parts.first ?? .unread
    }
    return parts.contains(.always) || parts.contains(.perhaps) ? .perhaps : .unread
  }
}

/// Reads the expression of a list for `item`, which judges one call (`.plugin(…)`, with what names it before the `.`),
/// given with the place of its `(`, and gives `nil` for one that is none of its kind. `named` is the text that tells, in an expression of a shape that
/// is not read, that the item is in it.
private struct ListReader {
  let tokens: [Token]
  let named: (String) -> Bool
  let item: (ArraySlice<Token>, Int) -> Holds?

  /// The brackets and constants that are followed into one another; what lies deeper is read as a shape that is not.
  private static let depthLimit = 64

  /// `own` is the property that a loop's assignment names to keep what the target gave (`target.plugins`).
  func holds(_ value: ArraySlice<Token>, own: [String] = [], reaching: [String] = []) -> Holds {
    let inner = { (part: ArraySlice<Token>) in holds(part, own: own, reaching: reaching + [""]) }
    guard reaching.count < Self.depthLimit, let first = value.first else {
      return value.isEmpty ? .never : unfollowed(value)
    }
    let marks = topLevel(of: value)
    if let mark = marks.first(where: { tokens[$0].code == "?" }) {
      guard let colon = colon(of: mark, in: marks) else { return unfollowed(value) }
      return .each([inner(value[(mark + 1)..<colon]), inner(value[(colon + 1)...])])
    }
    if let mark = marks.first(where: { tokens[$0].code == "??" }) {
      let kept = value[..<mark].map(\.code) == own.map(Optional.some)
      let otherwise = inner(value[(mark + 1)...])
      return kept ? otherwise : .each([inner(value[..<mark]), otherwise])
    }
    let sums = marks.filter { tokens[$0].code == "+" }
    if !sums.isEmpty { return .any(parts(of: value, at: sums).map(inner)) }
    if let cast = marks.first(where: { tokens[$0].code == "as" }) { return inner(value[..<cast]) }
    let last = value.endIndex - 1
    if let open = marks.first(where: { ["(", "["].contains(tokens[$0].code) }),
      matchingClose(after: open, in: tokens) == last
    {
      let held = value[(open + 1)..<last]
      if open == value.startIndex {
        return .any(
          parts(of: held, at: topLevel(of: held).filter { tokens[$0].code == "," }).map(inner))
      }
      return item(value, open) ?? unfollowed(value)
    }
    let path = value.map(\.code)
    if path == ["nil"] || path == own.map(Optional.some) { return .never }
    guard first.kind == .word, value.allSatisfy({ $0.kind == .word || $0.code == "." }),
      let name = value.last?.code, !reaching.contains(name)
    else { return unfollowed(value) }
    return constant(name, reaching: reaching)
  }

  /// A constant's: each value it is given where it is declared or assigned, and what `+=` adds to it.
  private func constant(_ name: String, reaching: [String]) -> Holds {
    let read = { (value: ArraySlice<Token>) in holds(value, reaching: reaching + [name]) }
    let declared = declarations(of: name, in: tokens)
    let assigned = { (mark: String) in
      tokens.indices.dropFirst().dropLast().filter {
        tokens[$0].code == name && tokens[$0 + 1].code == mark
          && ![".", "let", "var"].contains(tokens[$0 - 1].code)
      }.map { read(statement(tokens, from: $0 + 2)) }
    }
    let values = declared.compactMap(\.value).map(read) + assigned("=")
    guard !declared.isEmpty, !values.isEmpty else { return .unread }
    // What is added may be so under a condition.
    let added = assigned("+=").map { $0 == .always ? .perhaps : $0 }
    return .any([.each(values)] + added)
  }

  private func unfollowed(_ value: ArraySlice<Token>) -> Holds {
    let read = resolved(value, in: tokens)
    return named(read.text) ? .perhaps : read.unread ? .unread : .never
  }

  /// The tokens of `value` in none of its brackets, each opening one's among them.
  private func topLevel(of value: ArraySlice<Token>) -> [Int] {
    var depth = 0
    return value.indices.filter { index in
      let before = depth
      depth += nesting(tokens[index], countingAngles: false)
      return before == 0
    }
  }

  private func colon(of mark: Int, in marks: [Int]) -> Int? {
    var open = 0
    for index in marks where index >= mark {
      if tokens[index].code == "?" { open += 1 }
      if tokens[index].code == ":" { open -= 1 }
      if open == 0 { return index }
    }
    return nil
  }

  private func parts(of value: ArraySlice<Token>, at marks: [Int]) -> [ArraySlice<Token>] {
    zip([value.startIndex] + marks.map { $0 + 1 }, marks + [value.endIndex]).map { value[$0..<$1] }
  }
}

/// The literal a `.plugin(name:` call's `package:` is given; `nil` where it is given more than a literal (a sum, an
/// interpolation's tokens), or nothing.
private func package(after name: String.Index, in text: String) -> String? {
  let label = ",package:\"".utf8
  let rest = text.utf8[name...]
  guard rest.starts(with: label) else { return nil }
  let word = rest.dropFirst(label.count).prefix { $0 != quote }
  let end = text.utf8[word.endIndex...].dropFirst()
  return end.starts(with: ")".utf8) || end.starts(with: ",)".utf8) ? String(Substring(word)) : nil
}

/// Looked for by bytes: a quote with a combining mark after it is another Character.
private let quote = UInt8(ascii: "\"")

private let callKinds: [String: ManifestTarget.Kind] = [
  "target": .regular, "executableTarget": .executable, "testTarget": .test,
]

/// Each `.target(`, `.executableTarget(` and `.testTarget(`, in manifest order; the others (`.plugin(`, `.macro(`,
/// `.binaryTarget(`, `.systemLibrary(`) build no page. `lint` is whether each applies `plugin`: TypedHTMLLint, or a
/// kit's own (decision 60).
package func manifestTargets(_ manifest: String, plugin: String = "TypedHTMLLint")
  -> [ManifestTarget]
{
  let lintPluginText = pluginText(plugin)
  let tokens = lex(manifest)
  let reader = pluginReader(plugin, in: tokens)
  let loops = targetLoops(tokens).compactMap { pluginLoop($0, reader: reader, plugin: plugin) }
  return targetCalls(tokens).map { call in
    var lint: ManifestTarget.Lint = .omitted
    if let plugins = call.arguments["plugins"] {
      switch reader.holds(plugins) {
      case .always:
        let text = resolved(plugins, in: tokens).text
        lint = .applied(package: package(in: text, lintPluginText: lintPluginText))
      case .perhaps:
        lint = .unread("its plugins: gives the plugin under what the reader does not follow")
      case .unread: lint = .unread("its plugins: names what the reader does not follow")
      case .never: break
      }
    }
    for loop in loops { lint = loop(call, lint) }
    if call.name == nil {
      lint = .unread("its name: is no literal the reader follows")
    }
    if call.underIf {
      lint = .unread("it is declared under #if")
    }
    return ManifestTarget(name: call.name, line: call.line, kind: call.kind, lint: lint)
  }
}

private func pluginReader(_ plugin: String, in tokens: [Token]) -> ListReader {
  ListReader(
    tokens: tokens, named: { $0.contains(pluginText(plugin)) },
    item: { call, open in
      guard call[..<open].suffix(2).map(\.code) == [".", "plugin"],
        open + 2 < call.endIndex, tokens[open + 1].code == "name", tokens[open + 2].code == ":"
      else { return nil }
      let name = literal(
        resolved(expression(tokens, from: open + 3), in: tokens, isOneWord: true))
      return name.map { $0 == plugin ? .always : .never } ?? .unread
    })
}

private func literal(_ read: (text: String, unread: Bool)) -> String? {
  let text = read.text.utf8
  guard !read.unread, text.count >= 2, text.first == quote, text.last == quote else { return nil }
  let inner = text.dropFirst().dropLast()
  return inner.contains(quote) ? nil : String(Substring(inner))
}

/// What a `for <t> in package.targets [where …] { … }` or a `package.targets.forEach { … }` makes of whether a target
/// applies the plugin; `nil` for a loop that changes no `.plugins`. A loop is followed when its `where` compares
/// `<t>.type` or `<t>.name` with `==` or `!=`, joined by `&&`, and its body assigns `<t>.plugins =` under no condition.
private func pluginLoop(_ loop: TargetLoop, reader: ListReader, plugin: String) -> (
  (TargetCall, ManifestTarget.Lint) -> ManifestTarget.Lint
)? {
  let tokens = reader.tokens
  // Any `.plugins` but the `plugins:` label: a change through the loop's variable or another way to the target.
  let places = loop.body.indices.dropFirst().filter {
    tokens[$0].code == "plugins" && tokens[$0 - 1].code == "." && tokens[$0 + 1].code != ":"
  }
  guard !places.isEmpty else { return nil }
  let gives = ManifestTarget.Lint.unread(
    "a loop over package.targets gives the plugin under what the reader does not follow")
  let changes = ManifestTarget.Lint.unread(
    "a loop over package.targets changes its plugins: in a way the reader does not follow")
  guard
    let assigned = unconditionalAssignment(
      of: "plugins", in: loop.body, variable: loop.variable, tokens: tokens)
  else {
    let text = resolved(loop.body, in: tokens).text
    let isGiven = text.contains(pluginText(plugin)) || namesAnUnreadPlugin(text)
    // An assignment that neither names what the target gave nor gives the plugin whichever way it falls.
    let mayTake = places.contains { place in
      if tokens[place + 1].code != "=" {
        return tokens[place...].prefix(4).contains { $0.code?.hasPrefix("remove") ?? false }
      }
      let value = statement(tokens, from: place + 2)
      return !value.contains { $0.code == "plugins" } && reader.holds(value) != .always
    }
    return { call, lint in
      guard loop.reaches(name: call.name, kind: call.kind) != false, mayTake || !lint.isApplied
      else { return lint }
      return isGiven ? gives : lint.isApplied ? changes : lint
    }
  }
  let own = [loop.variable, ".", "plugins"]
  let holds = reader.holds(assigned, own: own)
  let keeps = assigned.contains { $0.code == "plugins" }
  let package = package(
    in: resolved(assigned, in: tokens).text, lintPluginText: pluginText(plugin))
  return { call, lint in
    let reaches = loop.reaches(name: call.name, kind: call.kind)
    guard reaches != false, !(keeps && lint.isApplied) else { return lint }
    switch holds {
    case .always:
      return reaches == true ? .applied(package: package) : lint.isApplied ? lint : gives
    case .perhaps: return gives
    case .unread: return changes
    case .never: return keeps ? lint : reaches == true ? .omitted : lint.isApplied ? changes : lint
    }
  }
}

/// The `{` opening a loop's body: the first at the level of its head whose block is not followed by another, as a
/// trailing closure in the head (`package.targets.filter { … } {`) is.
private func loopBody(_ tokens: [Token], from start: Int) -> Int? {
  var depth = 0
  var index = start
  while index < tokens.count {
    let code = tokens[index].code
    if ["(", "["].contains(code) { depth += 1 }
    if [")", "]"].contains(code) { depth -= 1 }
    if code == "{" && depth == 0 {
      let close = blockEnd(tokens, from: index)
      guard close + 1 < tokens.count, tokens[close + 1].code == "{" else { return index }
      index = close
    }
    index += 1
  }
  return nil
}

/// The `}` closing the block opened at `open`, or the last token when none does.
private func blockEnd(_ tokens: [Token], from open: Int) -> Int {
  var depth = 0
  for position in open..<tokens.count {
    if tokens[position].code == "{" { depth += 1 }
    if tokens[position].code == "}" { depth -= 1 }
    if depth == 0 { return position }
  }
  return tokens.count - 1
}

/// `.plugin(name:` given no string, after each constant is substituted: a plugin whose name the reader does not follow.
private func namesAnUnreadPlugin(_ text: String) -> Bool {
  text.split(separator: ".plugin(name:", omittingEmptySubsequences: false).dropFirst().contains {
    $0.utf8.first != quote
  }
}

/// `where <t>.type == .test && <t>.name != "Tool"` as its terms; `nil` for any other shape; none for no `where`.
private func conditions(_ head: ArraySlice<Token>, variable: String) -> [(
  field: String, equal: Bool, value: String
)]? {
  guard !head.isEmpty else { return [] }
  guard word(head, at: head.startIndex) == "where" else { return nil }
  var terms: [(field: String, equal: Bool, value: String)] = []
  var position = head.startIndex + 1
  while true {
    guard head.indices.contains(position + 4), word(head, at: position) == variable,
      word(head, at: position + 1) == ".",
      let field = word(head, at: position + 2), ["type", "name"].contains(field),
      ["==", "!="].contains(word(head, at: position + 3))
    else { return nil }
    let equal = head[position + 3].code == "=="
    if field == "type", word(head, at: position + 4) == ".", position + 5 < head.endIndex,
      head[position + 5].kind == .word, let kind = head[position + 5].code
    {
      terms.append((field, equal, kind))
      position += 6
    } else if field == "name", let name = head[position + 4].literal {
      terms.append((field, equal, name))
      position += 5
    } else {
      return nil
    }
    if position == head.endIndex { return terms }
    guard word(head, at: position) == "&&" else { return nil }
    position += 1
  }
}

private func word(_ slice: ArraySlice<Token>, at index: Int) -> String? {
  slice.indices.contains(index) ? slice[index].code : nil
}

/// The RHS of `<variable>.<property> = …` at the body's own level when the body holds no statement that skips it.
private func unconditionalAssignment(
  of property: String, in body: ArraySlice<Token>, variable: String, tokens: [Token]
) -> ArraySlice<Token>? {
  let conditional: Set<String> = [
    "if", "#if", "guard", "switch", "continue", "break", "return", "?",
  ]
  guard !body.contains(where: { $0.code.map(conditional.contains) ?? false }) else { return nil }
  var depth = 0
  for index in body.indices.dropLast(3) {
    let code = tokens[index].code
    if ["(", "[", "{"].contains(code) { depth += 1 }
    if [")", "]", "}"].contains(code) { depth -= 1 }
    if depth == 0 && code == variable && tokens[index + 1].code == "."
      && tokens[index + 2].code == property && tokens[index + 3].code == "="
    {
      return statement(tokens, from: index + 4)
    }
  }
  return nil
}

/// `expression`'s tokens, cut where a new line starts another statement: neither the line before ends with an operator
/// nor the new one starts with one or a `.`.
private func statement(_ tokens: [Token], from start: Int) -> ArraySlice<Token> {
  let whole = expression(tokens, from: start)
  var depth = 0
  for index in whole.indices.dropFirst() {
    let before = tokens[index - 1]
    if ["(", "[", "{"].contains(before.code) { depth += 1 }
    if [")", "]", "}"].contains(before.code) { depth -= 1 }
    if depth == 0 && startsAStatement(index, in: tokens) { return tokens[start..<index] }
  }
  return whole
}

/// Whether the token begins a line that carries on nothing of the line before.
private func startsAStatement(_ index: Int, in tokens: [Token]) -> Bool {
  guard index > 0, tokens[index].line > tokens[index - 1].line else { return false }
  let (before, token) = (tokens[index - 1], tokens[index])
  let isJoined =
    before.kind == .symbol && ![")", "]", "}"].contains(before.code)
    || token.kind == .symbol && !["(", "[", "{"].contains(token.code)
  return !isJoined
}
