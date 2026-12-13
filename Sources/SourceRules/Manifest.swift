/// Decision 46.
package enum WarningsAsErrors: Equatable, Sendable {
  case set
  case refused(line: Int, text: String)
  case unread
}

package func warningsAsErrors(manifest: String, target: String) -> WarningsAsErrors {
  let tokens = lex(manifest)
  let loops = swiftSettingsLoops(tokens)
  var targetMatch: (line: Int, kind: ManifestTarget.Kind, settings: ArraySlice<Token>?)?
  for index in tokens.indices.dropFirst().dropLast() {
    guard let kind = callKinds[tokens[index].text], tokens[index - 1].text == ".",
      tokens[index + 1].text == "(", !isDependency(call: index + 1, in: tokens)
    else { continue }
    var nameValue: ArraySlice<Token>?
    var settings: ArraySlice<Token>?
    var depth = 0
    for position in (index + 1)..<max(index + 1, tokens.count - 2) {
      let text = tokens[position].text
      if ["(", "[", "{"].contains(text) { depth += 1 }
      if [")", "]", "}"].contains(text) {
        depth -= 1
        if depth == 0 { break }
      }
      guard depth == 1, tokens[position + 1].text == ":",
        ["(", ","].contains(tokens[position - 1].text)
      else { continue }
      if text == "name" { nameValue = expression(tokens, from: position + 2) }
      if text == "swiftSettings" { settings = expression(tokens, from: position + 2) }
    }
    if let nameValue, let first = nameValue.first,
      literal(resolved(nameValue, in: tokens)) == target
    {
      targetMatch = (first.line, kind, settings)
      break
    }
  }
  guard let match = targetMatch else {
    if loops.contains(where: { $0(nil, nil) }) { return .set }
    return .unread
  }
  let settingsText = match.settings.map { resolved($0, in: tokens).text }
  if let settingsText, setsWarningsAsErrors(settingsText) { return .set }
  if !(settingsText.map(downgradesWarnings) ?? false),
    loops.contains(where: { $0(target, match.kind) })
  {
    return .set
  }
  return .refused(
    line: match.line,
    text:
      "target \(target) must build with warnings as errors (swiftSettings: [.treatAllWarnings(as: .error)]): some of TypedHTML's refusals (a Words in a String interpolation) are only warnings"
  )
}

/// Each `for <t> in package.targets [where …] { … <t>.swiftSettings = … }` that sets warnings as errors, as whether
/// it covers a target of a given name and kind (both nil when the target's declaration was not read, matching only a
/// loop with no `where`).
private func swiftSettingsLoops(_ tokens: [Token]) -> [(String?, ManifestTarget.Kind?) -> Bool] {
  var loops: [(String?, ManifestTarget.Kind?) -> Bool] = []
  for index in tokens.indices.dropLast(6)
  where tokens[index].text == "for" && tokens[index + 2].text == "in"
    && tokens[(index + 3)..<(index + 6)].map(\.text) == ["package", ".", "targets"]
  {
    let variable = tokens[index + 1].text
    guard let open = loopBody(tokens, from: index + 6) else { continue }
    let close = blockEnd(tokens, from: open)
    let body = tokens[(open + 1)..<close]
    guard let conditions = conditions(tokens[(index + 6)..<open], variable: variable),
      let rhs = unconditionalAssignment(
        of: "swiftSettings", in: body, variable: variable, tokens: tokens),
      setsWarningsAsErrors(resolved(rhs, in: tokens).text)
    else { continue }
    loops.append { name, kind in
      for condition in conditions {
        let value = condition.field == "type" ? kind?.rawValue : name
        guard let value else { return false }
        if (value == condition.value) != condition.equal { return false }
      }
      return true
    }
  }
  return loops
}

private func isDependency(call open: Int, in tokens: [Token]) -> Bool {
  var depth = 0
  for index in tokens.indices[..<open].reversed() {
    let text = tokens[index].text
    if [")", "]", "}"].contains(text) { depth += 1 }
    if ["(", "[", "{"].contains(text) {
      if depth > 0 {
        depth -= 1
        continue
      }
      return text == "[" && index >= 2 && tokens[index - 1].text == ":"
        && tokens[index - 2].text == "dependencies"
    }
  }
  return false
}

private func expression(_ tokens: [Token], from start: Int) -> ArraySlice<Token> {
  var depth = 0
  var end = start
  while end < tokens.count {
    let text = tokens[end].text
    if depth == 0 && (text == "," || (end > start && statementKeywords.contains(text))) { break }
    if ["(", "[", "{"].contains(text) { depth += 1 }
    if [")", "]", "}"].contains(text) {
      depth -= 1
      if depth < 0 { break }
    }
    end += 1
  }
  return tokens[start..<end]
}

private let statementKeywords: Set<String> = ["let", "var", "func", "for", "if", "import"]

private func downgradesWarnings(_ settingsText: String) -> Bool {
  settingsText.contains("treatAllWarnings(as:.warning)")
    || settingsText.contains("treatWarning(\"DeprecatedDeclaration\",as:.warning)")
}

private func setsWarningsAsErrors(_ settingsText: String) -> Bool {
  // A setting under `.when` does not count: the builds it leaves out would only warn.
  let sets =
    settingsText.contains("treatAllWarnings(as:.error)")
    || settingsText.contains("treatWarning(\"DeprecatedDeclaration\",as:.error)")
    || unconditionedFlags(in: settingsText).contains("\"-warnings-as-errors\"")
  // Decision 46: a `.warning` setting anywhere refuses.
  return sets && !downgradesWarnings(settingsText)
}

/// The expression's text, each constant it names replaced where it stands by its own expression's text; `unread` when
/// it names a word no `let` or `var` declares (a function, a loop's variable) or a constant reached from itself. An
/// argument label and an implicit member are no constant's name; a member named through its type (`Settings.strict`)
/// is.
private func resolved(_ value: ArraySlice<Token>, in tokens: [Token]) -> (
  text: String, unread: Bool
) {
  var unread = false
  func substituted(_ value: ArraySlice<Token>, reaching: Set<String>) -> String {
    var written = ""
    for index in value.indices {
      let token = tokens[index]
      guard token.kind == .word, index > 1, !isImplicitMember(index, in: tokens),
        !(index + 1 < tokens.count && tokens[index + 1].text == ":"
          && ["(", ","].contains(tokens[index - 1].text))
      else {
        written += token.kind == .string ? "\"\(token.text)\"" : token.text
        continue
      }
      guard !reaching.contains(token.text),
        let declared = tokens.indices.dropFirst().first(where: {
          ["let", "var"].contains(tokens[$0 - 1].text) && tokens[$0].text == token.text
        }),
        let equals = tokens[declared...].firstIndex(where: { $0.text == "=" })
      else {
        unread = true
        written += token.text
        continue
      }
      written += substituted(
        expression(tokens, from: equals + 1), reaching: reaching.union([token.text]))
    }
    return written
  }
  let read = substituted(value, reaching: [])
  return (read, unread)
}

private func isImplicitMember(_ index: Int, in tokens: [Token]) -> Bool {
  let before = tokens[index - 2]
  return tokens[index - 1].text == "." && before.kind != .word && ![")", "]"].contains(before.text)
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
    case applied
    case omitted
    /// Neither refused nor taken as applying it, with the reason the reporting run's summary gives.
    case unread(String)
  }

  /// `nil` when its `name:` is no literal, nor a constant the reader follows to one.
  package let name: String?
  package let line: Int
  package let kind: Kind
  package let lint: Lint
}

/// The text a `plugins:` list holds, spaces left out, where it applies the plugin of this name.
private func pluginText(_ plugin: String) -> String { ".plugin(name:\"\(plugin)\"" }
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
  let loops = pluginLoops(tokens, lintPluginText: lintPluginText)
  var found: [ManifestTarget] = []
  var conditionDepth = 0
  for index in tokens.indices.dropFirst().dropLast() {
    if tokens[index].text == "#if" { conditionDepth += 1 }
    if tokens[index].text == "#endif" { conditionDepth -= 1 }
    guard let kind = callKinds[tokens[index].text], tokens[index - 1].text == ".",
      tokens[index + 1].text == "(", !isDependency(call: index + 1, in: tokens)
    else { continue }
    var nameValue: ArraySlice<Token>?
    var plugins: ArraySlice<Token>?
    var depth = 0
    for position in (index + 1)..<max(index + 1, tokens.count - 2) {
      let text = tokens[position].text
      if ["(", "[", "{"].contains(text) { depth += 1 }
      if [")", "]", "}"].contains(text) {
        depth -= 1
        if depth == 0 { break }
      }
      guard depth == 1, tokens[position + 1].text == ":",
        ["(", ","].contains(tokens[position - 1].text)
      else { continue }
      if text == "name" { nameValue = expression(tokens, from: position + 2) }
      if text == "plugins" { plugins = expression(tokens, from: position + 2) }
    }
    guard let nameValue, let first = nameValue.first else { continue }
    let name = literal(resolved(nameValue, in: tokens))
    var lint: ManifestTarget.Lint = .omitted
    if let plugins {
      let read = resolved(plugins, in: tokens)
      if read.text.contains(lintPluginText) {
        lint = .applied
      } else if read.unread {
        lint = .unread("its plugins: names what the reader does not follow")
      }
    }
    let given = loops.compactMap { $0(name, kind) }
    if lint != .applied, let loop = given.first(where: { $0 == .applied }) ?? given.first {
      lint = loop
    }
    if name == nil && lint != .applied {
      lint = .unread("its name: is no literal the reader follows")
    }
    if conditionDepth > 0 {
      lint = .unread("it is declared under #if")
    }
    found.append(ManifestTarget(name: name, line: first.line, kind: kind, lint: lint))
  }
  return found
}

private func literal(_ read: (text: String, unread: Bool)) -> String? {
  guard !read.unread, read.text.count >= 2, read.text.first == "\"", read.text.last == "\"" else {
    return nil
  }
  let inner = read.text.dropFirst().dropLast()
  return inner.contains("\"") ? nil : String(inner)
}

/// Each `for <t> in package.targets [where …] { … }` and `package.targets.forEach { … }` whose body gives the plugin, as what it gives a target of a name
/// and kind: `.applied`, `.unread` when the reader cannot follow the loop, or `nil` when its `where` leaves the target
/// out. A loop is followed when its `where` compares `<t>.type` or `<t>.name` with `==` or `!=`, joined by `&&`, and
/// its body assigns `<t>.plugins =` under no condition.
private func pluginLoops(_ tokens: [Token], lintPluginText: String) -> [(
  String?, ManifestTarget.Kind
) -> ManifestTarget
  .Lint?]
{
  var loops: [(String?, ManifestTarget.Kind) -> ManifestTarget.Lint?] = []
  for index in tokens.indices.dropLast(6) {
    let isFor =
      tokens[index].text == "for" && tokens[index + 2].text == "in"
      && tokens[(index + 3)..<(index + 6)].map(\.text) == ["package", ".", "targets"]
    let isForEach =
      tokens[index..<(index + 6)].map(\.text) == ["package", ".", "targets", ".", "forEach", "{"]
    guard isFor || isForEach else { continue }
    let variable = isFor ? tokens[index + 1].text : "$0"
    guard let open = loopBody(tokens, from: isFor ? index + 6 : index + 5) else { continue }
    let close = blockEnd(tokens, from: open)
    let body = tokens[(open + 1)..<close]
    let read = resolved(body, in: tokens)
    // Any `.plugins` but the `plugins:` label: a change through the loop's variable or another way to the target.
    let named = body.indices.dropFirst().contains {
      tokens[$0].text == "plugins" && tokens[$0 - 1].text == "." && tokens[$0 + 1].text != ":"
    }
    guard named, read.text.contains(lintPluginText) || namesAnUnreadPlugin(read.text) else {
      continue
    }
    let unread = ManifestTarget.Lint.unread(
      "a loop over package.targets gives the plugin under what the reader does not follow")
    let conditions = isFor ? conditions(tokens[(index + 6)..<open], variable: variable) : nil
    guard let conditions, read.text.contains(lintPluginText),
      unconditionalAssignment(of: "plugins", in: body, variable: variable, tokens: tokens) != nil
    else {
      loops.append { _, _ in unread }
      continue
    }
    loops.append { name, kind in
      for condition in conditions {
        let value = condition.field == "type" ? kind.rawValue : name
        guard let value else { return unread }
        if (value == condition.value) != condition.equal { return nil }
      }
      return .applied
    }
  }
  return loops
}

/// The `{` opening a loop's body: the first at the level of its head whose block is not followed by another, as a
/// trailing closure in the head (`package.targets.filter { … } {`) is.
private func loopBody(_ tokens: [Token], from start: Int) -> Int? {
  var depth = 0
  var index = start
  while index < tokens.count {
    let text = tokens[index].text
    if ["(", "["].contains(text) { depth += 1 }
    if [")", "]"].contains(text) { depth -= 1 }
    if text == "{" && depth == 0 {
      let close = blockEnd(tokens, from: index)
      guard close + 1 < tokens.count, tokens[close + 1].text == "{" else { return index }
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
    if tokens[position].text == "{" { depth += 1 }
    if tokens[position].text == "}" { depth -= 1 }
    if depth == 0 { return position }
  }
  return tokens.count - 1
}

/// `.plugin(name:` given no string, after each constant is substituted: a plugin whose name the reader does not follow.
private func namesAnUnreadPlugin(_ text: String) -> Bool {
  text.split(separator: ".plugin(name:", omittingEmptySubsequences: false).dropFirst().contains {
    $0.first != "\""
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
      ["type", "name"].contains(word(head, at: position + 2)),
      ["==", "!="].contains(word(head, at: position + 3))
    else { return nil }
    let field = head[position + 2].text
    let equal = head[position + 3].text == "=="
    if field == "type", word(head, at: position + 4) == ".", position + 5 < head.endIndex,
      head[position + 5].kind == .word
    {
      terms.append((field, equal, head[position + 5].text))
      position += 6
    } else if field == "name", head[position + 4].kind == .string {
      terms.append((field, equal, head[position + 4].text))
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
  slice.indices.contains(index) ? slice[index].text : nil
}

/// The RHS of `<variable>.<property> = …` at the body's own level when the body holds no statement that skips it.
private func unconditionalAssignment(
  of property: String, in body: ArraySlice<Token>, variable: String, tokens: [Token]
) -> ArraySlice<Token>? {
  let conditional: Set<String> = ["if", "guard", "switch", "continue", "break", "return", "?"]
  guard !body.contains(where: { conditional.contains($0.text) }) else { return nil }
  var depth = 0
  for index in body.indices.dropLast(3) {
    let text = tokens[index].text
    if ["(", "[", "{"].contains(text) { depth += 1 }
    if [")", "]", "}"].contains(text) { depth -= 1 }
    if depth == 0 && text == variable && tokens[index + 1].text == "."
      && tokens[index + 2].text == property && tokens[index + 3].text == "="
    {
      return expression(tokens, from: index + 4)
    }
  }
  return nil
}
