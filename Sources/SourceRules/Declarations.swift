let typeKeywords: Set<String> = ["struct", "enum", "class", "actor", "extension", "protocol"]

/// The words a declaration starts with, after its modifiers.
let declarationStarts = typeKeywords.union([
  "var", "let", "func", "init", "deinit", "subscript", "case", "typealias",
])

/// The words a type's or a statement's block follows.
let blockKeywords = typeKeywords.union([
  "if", "guard", "else", "for", "while", "repeat", "do", "catch", "switch", "defer",
])

/// The words that stand before a declaration's keyword, each with or without one of `modifierArguments` in parentheses.
private let modifierWords: Set<String> = [
  "public", "open", "package", "internal", "fileprivate", "private", "static", "class", "final",
  "override", "required", "convenience", "lazy", "weak", "unowned", "nonisolated", "isolated",
  "mutating", "nonmutating", "borrowing", "consuming", "dynamic", "distributed", "indirect",
  "optional", "prefix", "postfix", "infix",
]

/// What a modifier takes in parentheses (`private(set)`, `unowned(safe)`). A word with anything else there is the name
/// of a case or of a function called on the line before (`case open(Int)`, `prefix(3)`).
private let modifierArguments: Set<String> = ["set", "safe", "unsafe", "nonsending"]

/// What stands before a declaration's keyword.
package struct Modifiers {
  /// Each modifier, without what it takes in parentheses.
  private var words: Set<String> = []
  /// Where the first modifier or attribute stands, or the keyword where there is none.
  private(set) var start: Int
  /// `@available(…, unavailable, …)` is one of them.
  package private(set) var isUnavailable = false

  var isPublic: Bool { !words.isDisjoint(with: ["public", "open"]) }
  /// A property or a method of the type and not of its values.
  var isStatic: Bool { !words.isDisjoint(with: ["static", "class"]) }

  package init(before keyword: Int, in tokens: [Token]) {
    start = keyword
    while start > 0 {
      if let attribute = startOfAttribute(endingAt: start, in: tokens) {
        if tokens[attribute].code == "@available",
          tokens[attribute..<start].contains(where: { $0.code == "unavailable" })
        {
          isUnavailable = true
        }
        start = attribute
        continue
      }
      var word = start - 1
      if word >= 3, tokens[word].code == ")", tokens[word - 2].code == "(",
        let argument = tokens[word - 1].code, modifierArguments.contains(argument)
      {
        word -= 3
      }
      guard let modifier = tokens[word].code, modifierWords.contains(modifier),
        !isName(at: word, in: tokens),
        !isCaseName(at: word, in: tokens)
      else { return }
      words.insert(modifier)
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
  if index > 0, let before = tokens[index - 1].code, memberDots.contains(before) { return true }
  guard index + 1 < tokens.count else { return false }
  if tokens[index + 1].code == ":" { return true }
  guard !["let", "var", "inout"].contains(tokens[index].code), tokens[index + 1].kind == .word,
    index + 2 < tokens.count, tokens[index + 2].code == ":"
  else { return false }
  var start = index
  while let attribute = startOfAttribute(endingAt: start, in: tokens) { start = attribute }
  return start > 0 && ["(", ","].contains(tokens[start - 1].code)
}

/// Whether the word at `index` is a name an enum's `case` declares, the first of its list or a later one
/// (`case shut, open(Int)`, `case shut = -1, open`). Swift takes there each word that is a keyword only in some places,
/// as `open` and `actor`.
func isCaseName(at index: Int, in tokens: [Token]) -> Bool {
  guard index > 0, tokens[index].kind == .word, ["case", ","].contains(tokens[index - 1].code)
  else { return false }
  var name = index
  while name > 0, tokens[name - 1].code == "," {
    guard let before = nameOfCase(endingAt: name - 1, in: tokens) else { return false }
    name = before
  }
  return name > 0 && tokens[name - 1].code == "case" && declaresCases(at: name - 1, in: tokens)
}

/// The name of the enum's case that would end right before the comma at `comma`: a word alone, one with its values in
/// parentheses, or one with an `=` and its raw value. Swift takes only a literal as a raw value, so the tokens of one
/// (`-1.5e-3`) touch. `nil` where no word stands at the name's place.
private func nameOfCase(endingAt comma: Int, in tokens: [Token]) -> Int? {
  guard comma > 0 else { return nil }
  var name = comma - 1
  if tokens[name].code == ")" {
    guard let open = matchingOpen(before: name, in: tokens) else { return nil }
    name = open - 1
  } else {
    var value = name
    while value > 0, !["=", ","].contains(tokens[value - 1].code),
      tokens[value - 1].range.upperBound == tokens[value].range.lowerBound
    {
      value -= 1
    }
    if value > 0, tokens[value - 1].code == "=" { name = value - 2 }
  }
  return name > 0 && tokens[name].kind == .word ? name : nil
}

/// Whether the `case` at `index` stands directly in an enum's body, and in no pattern: neither a `switch`'s nor that of
/// an `if` whose value a property of the enum is given.
private func declaresCases(at index: Int, in tokens: [Token]) -> Bool {
  guard !isName(at: index, in: tokens), index > 0, !["if", ","].contains(tokens[index - 1].code),
    let body = enclosingOpen(of: index, in: tokens), tokens[body].code == "{"
  else { return false }
  for place in tokens[..<body].indices.reversed() {
    if ["{", "}", ";"].contains(tokens[place].code) { return false }
    // Not at any declaration: the `let` of `enum Ring<let count: Int>` stands in the head.
    if let keyword = tokens[place].code, typeKeywords.contains(keyword),
      startsADeclaration(at: place, in: tokens)
    {
      return keyword == "enum"
    }
  }
  return false
}

/// Whether the token at `index` is the word a declaration starts with, and no name spelled as it is.
func startsADeclaration(at index: Int, in tokens: [Token]) -> Bool {
  guard let code = tokens[index].code, declarationStarts.contains(code),
    !isName(at: index, in: tokens)
  else { return false }
  return !typeKeywords.contains(code) || declaredNames(after: index, in: tokens) != nil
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
  for (index, token) in tokens.enumerated() {
    guard let keyword = token.code, typeKeywords.contains(keyword),
      let names = declaredNames(after: index, in: tokens)
    else { continue }
    var position = afterAngles(from: index + 2 * names.count, in: tokens)
    var inherited: [String] = []
    if tokens[position].code == ":" {
      position += 1
      while position < tokens.count, !["{", "where"].contains(tokens[position].code) {
        position = afterAttributes(from: position, in: tokens)
        guard position < tokens.count else { break }
        let token = tokens[position]
        if token.code == ".", position + 1 < tokens.count, tokens[position + 1].kind == .word,
          let member = tokens[position + 1].code, !inherited.isEmpty
        {
          inherited[inherited.count - 1] += "." + member
          position += 2
          continue
        }
        if token.kind == .word, let name = token.code { inherited.append(name) }
        position = afterAngles(from: position + 1, in: tokens)
      }
    }
    let modifiers = Modifiers(before: index, in: tokens)
    found.append(
      Declaration(
        keyword: keyword, name: names.joined(separator: "."), line: token.line,
        inherited: inherited, isPublic: modifiers.isPublic, isUnavailable: modifiers.isUnavailable))
  }
  return found
}

func typedHTMLName(_ written: String, declared: Set<String>) -> String? {
  let parts = written.split(separator: ".")
  if parts.count == 1 { return declared.contains(written) ? nil : written }
  return parts.count == 2 && parts[0] == "TypedHTML" ? String(parts[1]) : nil
}

/// The first token at or after `position` that is no part of an attribute.
func afterAttributes(from position: Int, in tokens: [Token]) -> Int {
  var current = position
  while let next = endOfAttribute(at: current, in: tokens) { current = next }
  return current
}

/// The first token after the attribute that starts at `position`; `nil` where none does. It is a name with its `@`, a
/// module's or an outer type's before it or not, then its generic arguments and what it takes in parentheses, each
/// touching what stands before it: `@Kit.Clamped<Int>(to: 1)`. Parentheses with a function type's effect or its arrow
/// after them are that type's parameters, though they touch: `@Sendable() throws(MyError) -> Class`.
func endOfAttribute(at position: Int, in tokens: [Token]) -> Int? {
  guard position < tokens.count, tokens[position].code?.hasPrefix("@") == true else { return nil }
  var end = position + 1
  while end + 1 < tokens.count, tokens[end].code == ".", tokens[end + 1].kind == .word { end += 2 }
  func touches(_ mark: String) -> Bool {
    end < tokens.count && tokens[end].code?.hasPrefix(mark) == true
      && tokens[end].range.lowerBound == tokens[end - 1].range.upperBound
  }
  if touches("<") { end = afterAngles(from: end, in: tokens) }
  if touches("(") {
    let next = (matchingClose(after: end, in: tokens) ?? end) + 1
    let after = next < tokens.count ? tokens[next].code : nil
    if let after, after == "->" || functionTypeEffects.contains(after) { return end }
    end = next
  }
  return end
}

/// The attribute that ends right before the token at `end`, by the `@` it starts with; `nil` where none does.
private func startOfAttribute(endingAt end: Int, in tokens: [Token]) -> Int? {
  var start = end
  if end > 0, tokens[end - 1].code == ")" {
    guard let open = matchingOpen(before: end - 1, in: tokens) else { return nil }
    start = open
  }
  guard start > 0 else { return nil }
  start = calleeIndex(before: start, in: tokens)
  while start >= 2, tokens[start - 1].code == ".", tokens[start - 2].kind == .word { start -= 2 }
  return endOfAttribute(at: start, in: tokens) == end ? start : nil
}

/// The first token after the `<…>` that starts at `position`; `position` where none does. The lexer joins `>>` into one
/// symbol, so each symbol's `<`s and `>`s are counted. One that nothing closes ends at the bracket that closes what it
/// stands in, so a reader of a parameter list is never taken past the list's `)`; in none, at the source's end.
func afterAngles(from position: Int, in tokens: [Token]) -> Int {
  guard position < tokens.count, tokens[position].kind == .symbol,
    tokens[position].code?.hasPrefix("<") == true
  else { return position }
  var depth = 0
  var brackets = 0
  var current = position
  while current < tokens.count {
    brackets += nesting(tokens[current], countingAngles: false)
    if brackets < 0 { break }
    depth += angles(tokens[current])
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
  guard token.kind == .symbol, let mark = token.code, mark.hasPrefix("!"), !mark.hasPrefix("!="),
    index > 0
  else { return nil }
  let before = tokens[index - 1]
  guard before.range.upperBound == token.range.lowerBound, let code = before.code else {
    return nil
  }
  let isPostfix =
    before.kind == .word
    ? code == "try" || !keywordsBeforeAnExpression.contains(code) : [")", "]"].contains(code)
  guard isPostfix else { return nil }
  return ["as", "try"].contains(code) ? "\(code)!" : "a force unwrap (!)"
}

/// Decision 56: the unsafe construct the token at `index` names: the `unsafe` marker or attribute (and
/// `nonisolated(unsafe)`), an `Unsafe…` pointer type, or `unsafeBitCast` and the other `unsafe…` functions. Strict
/// memory safety lets each through once marked; a page has no pointer to handle, so the rules refuse it.
func unsafeUse(at index: Int, in tokens: [Token]) -> String? {
  let token = tokens[index]
  guard token.kind == .word, let word = token.code else { return nil }
  if word == "@unsafe" { return word }
  if word == "unsafe" {
    let isExemption =
      index >= 2 && tokens[index - 1].code == "(" && tokens[index - 2].code == "nonisolated"
    if isExemption { return "nonisolated(unsafe)" }
    return isUnsafeMarker(at: index, in: tokens) ? "unsafe" : nil
  }
  let isPointerType =
    word.hasPrefix("Unsafe") && word.dropFirst(6).first?.isUppercase == true
  return isPointerType || unsafeFunctions.contains(word) ? word : nil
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
