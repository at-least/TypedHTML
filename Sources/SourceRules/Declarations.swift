let typeKeywords: Set<String> = ["struct", "enum", "class", "actor", "extension", "protocol"]

/// The words a declaration starts with, after its modifiers.
let declarationStarts = typeKeywords.union([
  "var", "let", "func", "init", "deinit", "subscript", "case", "typealias",
])

/// The words that stand before a declaration's keyword, each with or without what it takes in parentheses
/// (`private(set)`, `unowned(safe)`).
let modifierWords: Set<String> = [
  "public", "open", "package", "internal", "fileprivate", "private", "static", "class", "final",
  "override", "required", "convenience", "lazy", "weak", "unowned", "nonisolated", "isolated",
  "mutating", "nonmutating", "borrowing", "consuming", "dynamic", "distributed", "indirect",
  "optional", "prefix", "postfix", "infix",
]

/// What stands before a declaration's keyword.
struct Modifiers {
  /// Each modifier, and each attribute with its `@`, without what either takes in parentheses.
  private(set) var words: Set<String> = []
  /// Where the first of them stands, or the keyword where there is none.
  private(set) var start: Int
  /// `@available(…, unavailable, …)` is one of them.
  private(set) var isUnavailable = false

  var isPublic: Bool { !words.isDisjoint(with: ["public", "open"]) }
  /// A property or a method of the type and not of its values.
  var isStatic: Bool { !words.isDisjoint(with: ["static", "class"]) }

  init(before keyword: Int, in tokens: [Token]) {
    start = keyword
    while start > 0 {
      var word = start - 1
      if tokens[word].code == ")" {
        guard let open = matchingOpen(before: word, in: tokens), open > 0 else { return }
        word = open - 1
      }
      let text = tokens[word].code
      guard text.hasPrefix("@") || modifierWords.contains(text), !isName(at: word, in: tokens)
      else { return }
      if text == "@available", tokens[word..<start].contains(where: { $0.code == "unavailable" }) {
        isUnavailable = true
      }
      words.insert(text)
      start = word
    }
  }
}

/// The lexer reads the dot after an optional or a forced value and its mark as one operator.
let memberDots: Set<String> = [".", "?.", "!."]

/// Whether the word at `index` is a name there, whatever keyword it is spelled as: a member after a dot (`x.init`), or
/// an argument's or a parameter's label, before its `:` (`class: tones`) or before the name the body knows the
/// parameter by (`class tones: [Class]`), with the parameter's attributes before it or none. Swift takes every keyword
/// but `let`, `var` and `inout` as a label. Each reader that looks for a keyword asks this first.
func isName(at index: Int, in tokens: [Token]) -> Bool {
  guard tokens[index].kind == .word else { return false }
  let before = index > 0 ? tokens[index - 1].code : ""
  if memberDots.contains(before) { return true }
  guard index + 1 < tokens.count else { return false }
  if tokens[index + 1].code == ":" { return true }
  guard !["let", "var", "inout"].contains(tokens[index].code), tokens[index + 1].kind == .word,
    index + 2 < tokens.count, tokens[index + 2].code == ":"
  else { return false }
  let start = beforeAttributes(of: index, in: tokens)
  return start > 0 && ["(", ","].contains(tokens[start - 1].code)
}

/// The first token of the attributes that stand before the one at `index`, or `index` where there is none.
private func beforeAttributes(of index: Int, in tokens: [Token]) -> Int {
  var start = index
  while start > 0 {
    var word = start - 1
    if tokens[word].code == ")" {
      guard let open = matchingOpen(before: word, in: tokens), open > 0 else { return start }
      word = open - 1
    }
    guard tokens[word].code.hasPrefix("@") else { return start }
    start = word
  }
  return start
}

package struct Declaration {
  package let keyword: String
  package let name: String
  let line: Int
  package let inherited: [String]
  package let isPublic: Bool
  let isUnavailable: Bool

  var callName: String {
    String(name.split(separator: ".").last ?? Substring(name))
  }
}

package func declarations(in tokens: [Token]) -> [Declaration] {
  var found: [Declaration] = []
  for (index, keyword) in tokens.enumerated()
  where typeKeywords.contains(keyword.code) {
    guard let names = declaredNames(after: index, in: tokens) else { continue }
    var position = afterAngles(from: index + 2 * names.count, in: tokens)
    guard position < tokens.count, [":", "where", "{"].contains(tokens[position].code) else {
      continue
    }
    var inherited: [String] = []
    if tokens[position].code == ":" {
      position += 1
      while position < tokens.count, !["{", "where"].contains(tokens[position].code) {
        let token = tokens[position]
        if token.code == ".", position + 1 < tokens.count, tokens[position + 1].kind == .word,
          !inherited.isEmpty
        {
          inherited[inherited.count - 1] += "." + tokens[position + 1].text
          position += 2
          continue
        }
        if token.kind == .word, !token.code.hasPrefix("@") {
          inherited.append(token.text)
        }
        position = afterAngles(from: position + 1, in: tokens)
      }
    }
    let modifiers = Modifiers(before: index, in: tokens)
    found.append(
      Declaration(
        keyword: keyword.text, name: names.joined(separator: "."), line: keyword.line,
        inherited: inherited, isPublic: modifiers.isPublic, isUnavailable: modifiers.isUnavailable))
  }
  return found
}

func typedHTMLName(_ written: String, declared: Set<String>) -> String? {
  let parts = written.split(separator: ".")
  if parts.count == 1 { return declared.contains(written) ? nil : written }
  return parts.count == 2 && parts[0] == "TypedHTML" ? String(parts[1]) : nil
}

/// The first token at or after `position` that is no attribute, nor what one takes in the parentheses touching it
/// (`@Clamped(to: 1) width: Int`).
func afterAttributes(from position: Int, in tokens: [Token]) -> Int {
  var current = position
  while current < tokens.count, tokens[current].code.hasPrefix("@") {
    let next = current + 1
    let takes =
      next < tokens.count && tokens[next].code == "("
      && tokens[next].range.lowerBound == tokens[current].range.upperBound
    current = takes ? (matchingClose(after: next, in: tokens) ?? next) + 1 : next
  }
  return current
}

/// The lexer joins `>>` into one symbol, so each symbol's `<`s and `>`s are counted.
func afterAngles(from position: Int, in tokens: [Token]) -> Int {
  guard position < tokens.count, tokens[position].kind == .symbol,
    tokens[position].code.hasPrefix("<")
  else { return position }
  var depth = 0
  var current = position
  while current < tokens.count {
    let token = tokens[current]
    if token.kind == .symbol {
      depth += token.text.filter { $0 == "<" }.count - token.text.filter { $0 == ">" }.count
    }
    current += 1
    if depth <= 0 { break }
  }
  return current
}

/// Decision 53: "as!", "try!" or "a force unwrap (!)" where the token at `index` is one, each a trap on a value the
/// code did not expect. Swift takes a "!" as postfix only where it touches the name, the ")" or the "]" before it, so
/// `try !g()` negates what g returns, and in `"\(name) \(!flag)"` the two interpolations' tokens do not touch.
func forced(at index: Int, in tokens: [Token]) -> String? {
  let token = tokens[index]
  guard token.kind == .symbol, token.code.hasPrefix("!"), !token.code.hasPrefix("!="), index > 0
  else { return nil }
  let before = tokens[index - 1]
  guard before.range.upperBound == token.range.lowerBound else { return nil }
  let isPostfix =
    switch before.kind {
    case .word where before.code == "try": true
    case .word: !keywordsBeforeAnExpression.contains(before.code)
    case .symbol: [")", "]"].contains(before.code)
    case .string, .regex: false
    }
  guard isPostfix else { return nil }
  return ["as", "try"].contains(before.code) ? "\(before.text)!" : "a force unwrap (!)"
}

/// Decision 56: the unsafe construct the token at `index` names: the `unsafe` marker or attribute (and
/// `nonisolated(unsafe)`), an `Unsafe…` pointer type, or `unsafeBitCast` and the other `unsafe…` functions. Strict
/// memory safety lets each through once marked; a page has no pointer to handle, so the rules refuse it.
func unsafeUse(at index: Int, in tokens: [Token]) -> String? {
  let token = tokens[index]
  guard token.kind == .word else { return nil }
  if token.code == "@unsafe" { return token.text }
  if token.code == "unsafe" {
    let isExemption =
      index >= 2 && tokens[index - 1].code == "(" && tokens[index - 2].code == "nonisolated"
    if isExemption { return "nonisolated(unsafe)" }
    return isUnsafeMarker(at: index, in: tokens) ? "unsafe" : nil
  }
  let isPointerType =
    token.code.hasPrefix("Unsafe") && token.text.dropFirst(6).first?.isUppercase == true
  return isPointerType || unsafeFunctions.contains(token.code) ? token.text : nil
}

/// Whether the `unsafe` at `index` is the marker, which an expression follows on its line, or a name, as Swift reads
/// it: a member or a label (`isName`), at the end of a string's interpolation, before `in`, `is` or `as`, a closer, `,`, `:` or `=`, a binary operator (spaced on both sides or
/// on neither) or a call's `(` or `[` with no space before, it is a name; before a word, a literal, or a symbol with
/// space before it and none after (a prefix operator, a leading-dot member, a `(` or `[` starting an expression), the
/// marker.
private func isUnsafeMarker(at index: Int, in tokens: [Token]) -> Bool {
  if isName(at: index, in: tokens) || tokens[index].endsInterpolation { return false }
  guard index + 1 < tokens.count, tokens[index + 1].line == tokens[index].line else { return false }
  let next = tokens[index + 1]
  switch next.kind {
  case .string, .regex: return true
  case .word: return !["in", "is", "as"].contains(next.code)
  case .symbol:
    guard ![")", "]", "}", ",", ":", "="].contains(next.code) else { return false }
    let spacedBefore = next.range.lowerBound > tokens[index].range.upperBound
    let tightAfter =
      index + 2 < tokens.count && tokens[index + 2].range.lowerBound == next.range.upperBound
    return spacedBefore && tightAfter
  }
}

/// The standard library's functions that skip a check the types make, by name.
private let unsafeFunctions: Set<String> = ["unsafeBitCast", "unsafeDowncast", "unsafeAddress"]
