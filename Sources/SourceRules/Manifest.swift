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
  var settings = own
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
    settings = text.contains("\(loop.variable).swiftSettings") ? settings + "," + text : text
    written.append(text)
  }
  // Decision 46: a `.warning` setting anywhere refuses.
  if setsWarningsAsErrors(settings) && !written.contains(where: downgradesWarnings) {
    return unfollowed
      ? .unread(
        "a loop over package.targets changes its swiftSettings in a way the reader does not follow")
      : .set
  }
  guard let call else {
    return .unread("the manifest declares it other than as .target(name: \"\(target)\", …)")
  }
  return .refused(
    line: call.line,
    text:
      "target \(target) must build with warnings as errors (swiftSettings: [.treatAllWarnings(as: .error)]): some of TypedHTML's refusals (a Words in a String interpolation) are only warnings"
  )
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
  /// `nil` when its `name:` is no literal, nor a constant the reader follows to one.
  let name: String?
  let arguments: [String: ArraySlice<Token>]
  let underIf: Bool
}

private func targetCalls(_ tokens: [Token]) -> [TargetCall] {
  var calls: [TargetCall] = []
  var conditionDepth = 0
  for index in tokens.indices.dropFirst().dropLast() {
    if tokens[index].code == "#if" { conditionDepth += 1 }
    if tokens[index].code == "#endif" { conditionDepth -= 1 }
    guard let kind = tokens[index].code.flatMap({ callKinds[$0] }), tokens[index - 1].code == ".",
      tokens[index + 1].code == "(", !isDependency(call: index + 1, in: tokens)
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
    guard let nameValue = arguments["name"], let first = nameValue.first else { continue }
    calls.append(
      TargetCall(
        kind: kind, line: first.line, name: literal(resolved(nameValue, in: tokens)),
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

private func isDependency(call open: Int, in tokens: [Token]) -> Bool {
  guard let list = enclosingOpen(of: open, in: tokens), list >= 2 else { return false }
  return tokens[list].code == "[" && tokens[list - 1].code == ":"
    && tokens[list - 2].code == "dependencies"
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
/// is. A constant given several values is read as its first, but where it is a `package:`, itself or through another
/// constant: there its name is left.
private func resolved(_ value: ArraySlice<Token>, in tokens: [Token]) -> (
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
        resolvedText += word
        continue
      }
      guard !reaching.contains(word),
        let declared = tokens.indices.dropFirst().first(where: {
          ["let", "var"].contains(tokens[$0 - 1].code) && tokens[$0].code == word
        }),
        let equals = tokens[declared...].firstIndex(where: { $0.code == "=" })
      else {
        unread = true
        resolvedText += word
        continue
      }
      resolvedText += substituted(
        statement(tokens, from: equals + 1), reaching: reaching.union([word]),
        isPackage: isPackage)
    }
    return resolvedText
  }
  let read = substituted(value, reaching: [], isPackage: false)
  return (read, unread)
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

  /// `nil` when its `name:` is no literal, nor a constant the reader follows to one.
  package let name: String?
  package let line: Int
  package let kind: Kind
  package let lint: Lint
}

/// The text a `plugins:` list holds, spaces left out, where it applies the plugin of this name.
private func pluginText(_ plugin: String) -> String { ".plugin(name:\"\(plugin)\"" }

/// `.applied` where the resolved text holds a call of `lintPluginText`, `nil` where it holds none.
private func applied(_ text: String, lintPluginText: String) -> ManifestTarget.Lint? {
  let calls = text.ranges(of: lintPluginText)
  guard !calls.isEmpty else { return nil }
  // A choice between two calls (`local ? … : …`) has a word for each.
  let packages = Set(calls.map { package(after: $0.upperBound, in: text) })
  return .applied(package: packages.count == 1 ? packages.first ?? nil : nil)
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
  let loops = pluginLoops(targetLoops(tokens), tokens: tokens, lintPluginText: lintPluginText)
  return targetCalls(tokens).map { call in
    var lint: ManifestTarget.Lint = .omitted
    if let plugins = call.arguments["plugins"] {
      let read = resolved(plugins, in: tokens)
      if let applied = applied(read.text, lintPluginText: lintPluginText) {
        lint = applied
      } else if read.unread {
        lint = .unread("its plugins: names what the reader does not follow")
      }
    }
    let given = loops.compactMap { $0(call.name, call.kind) }
    if !lint.isApplied, let loop = given.first(where: \.isApplied) ?? given.first {
      lint = loop
    }
    if call.name == nil && !lint.isApplied {
      lint = .unread("its name: is no literal the reader follows")
    }
    if call.underIf {
      lint = .unread("it is declared under #if")
    }
    return ManifestTarget(name: call.name, line: call.line, kind: call.kind, lint: lint)
  }
}

private func literal(_ read: (text: String, unread: Bool)) -> String? {
  let text = read.text.utf8
  guard !read.unread, text.count >= 2, text.first == quote, text.last == quote else { return nil }
  let inner = text.dropFirst().dropLast()
  return inner.contains(quote) ? nil : String(Substring(inner))
}

/// Each `for <t> in package.targets [where …] { … }` and `package.targets.forEach { … }` whose body gives the plugin, as what it gives a target of a name
/// and kind: `.applied`, `.unread` when the reader cannot follow the loop, or `nil` when its `where` leaves the target
/// out. A loop is followed when its `where` compares `<t>.type` or `<t>.name` with `==` or `!=`, joined by `&&`, and
/// its body assigns `<t>.plugins =` under no condition.
private func pluginLoops(_ loops: [TargetLoop], tokens: [Token], lintPluginText: String) -> [(
  String?, ManifestTarget.Kind
) -> ManifestTarget.Lint?] {
  let unread = ManifestTarget.Lint.unread(
    "a loop over package.targets gives the plugin under what the reader does not follow")
  return loops.compactMap { loop in
    let read = resolved(loop.body, in: tokens)
    // Any `.plugins` but the `plugins:` label: a change through the loop's variable or another way to the target.
    let named = loop.body.indices.dropFirst().contains {
      tokens[$0].code == "plugins" && tokens[$0 - 1].code == "." && tokens[$0 + 1].code != ":"
    }
    let applied = applied(read.text, lintPluginText: lintPluginText)
    guard named, applied != nil || namesAnUnreadPlugin(read.text) else { return nil }
    guard let applied,
      unconditionalAssignment(of: "plugins", in: loop.body, variable: loop.variable, tokens: tokens)
        != nil
    else { return { _, _ in unread } }
    return { name, kind in
      switch loop.reaches(name: name, kind: kind) {
      case true?: applied
      case false?: nil
      case nil: unread
      }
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
    let token = tokens[index]
    if ["(", "[", "{"].contains(before.code) { depth += 1 }
    if [")", "]", "}"].contains(before.code) { depth -= 1 }
    let joined =
      before.kind == .symbol && ![")", "]", "}"].contains(before.code)
      || token.kind == .symbol && !["(", "[", "{"].contains(token.code)
    if depth == 0 && token.line > before.line && !joined { return tokens[start..<index] }
  }
  return whole
}
