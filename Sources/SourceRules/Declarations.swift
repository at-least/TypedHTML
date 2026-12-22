let typeKeywords: Set<String> = ["struct", "enum", "class", "actor", "extension", "protocol"]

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
  where keyword.kind == .word && typeKeywords.contains(keyword.text)
    && (index == 0 || tokens[index - 1].text != ".")
  {
    var position = index + 1
    guard position < tokens.count, tokens[position].kind == .word else { continue }
    var name = tokens[position].text
    position += 1
    while position + 1 < tokens.count, tokens[position].text == ".",
      tokens[position + 1].kind == .word
    {
      name += "." + tokens[position + 1].text
      position += 2
    }
    position = afterAngles(from: position, in: tokens)
    guard position < tokens.count, [":", "where", "{"].contains(tokens[position].text) else {
      continue
    }
    var inherited: [String] = []
    if tokens[position].text == ":" {
      position += 1
      while position < tokens.count, !["{", "where"].contains(tokens[position].text) {
        let token = tokens[position]
        if token.text == ".", position + 1 < tokens.count, tokens[position + 1].kind == .word,
          !inherited.isEmpty
        {
          inherited[inherited.count - 1] += "." + tokens[position + 1].text
          position += 2
          continue
        }
        if token.kind == .word, !token.text.hasPrefix("@") {
          inherited.append(token.text)
        }
        position = afterAngles(from: position + 1, in: tokens)
      }
    }
    let head = declarationHead(at: index, in: tokens)
    found.append(
      Declaration(
        keyword: keyword.text, name: name, line: keyword.line, inherited: inherited,
        isPublic: head.isPublic, isUnavailable: head.isUnavailable))
  }
  return found
}

func typedHTMLName(_ written: String, declared: Set<String>) -> String? {
  let parts = written.split(separator: ".")
  if parts.count == 1 { return declared.contains(written) ? nil : written }
  return parts.count == 2 && parts[0] == "TypedHTML" ? String(parts[1]) : nil
}

/// The lexer joins `>>` into one symbol, so each symbol's `<`s and `>`s are counted.
func afterAngles(from position: Int, in tokens: [Token]) -> Int {
  guard position < tokens.count, tokens[position].kind == .symbol,
    tokens[position].text.hasPrefix("<")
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
/// code did not expect. A postfix "!" stands right after a name, ")" or "]" on its line; a prefix one after an
/// operator, a keyword that starts an expression, or a line's end, as Swift reads an operator with space before it as
/// prefix. After `try`, the `!` is try! only with no space between them: `try !g()` negates what g returns.
func forced(at index: Int, in tokens: [Token]) -> String? {
  let token = tokens[index]
  guard token.kind == .symbol, token.text.hasPrefix("!"), !token.text.hasPrefix("!="), index > 0
  else { return nil }
  let before = tokens[index - 1]
  guard before.line == token.line else { return nil }
  let isPostfix =
    switch before.kind {
    case .word where before.text == "try": before.range.upperBound == token.range.lowerBound
    case .word: !keywordsBeforeAnExpression.contains(before.text)
    case .symbol: [")", "]"].contains(before.text)
    case .string, .regex: false
    }
  guard isPostfix else { return nil }
  return ["as", "try"].contains(before.text) ? "\(before.text)!" : "a force unwrap (!)"
}

/// Decision 56: the unsafe construct the token at `index` names: the `unsafe` marker or attribute (and
/// `nonisolated(unsafe)`), an `Unsafe…` pointer type, or `unsafeBitCast` and the other `unsafe…` functions. Strict
/// memory safety lets each through once marked; a page has no pointer to handle, so the rules refuse it.
func unsafeUse(at index: Int, in tokens: [Token]) -> String? {
  let token = tokens[index]
  guard token.kind == .word else { return nil }
  if token.text == "@unsafe" { return token.text }
  if token.text == "unsafe" {
    let isExemption =
      index >= 2 && tokens[index - 1].text == "(" && tokens[index - 2].text == "nonisolated"
    if isExemption { return "nonisolated(unsafe)" }
    return isUnsafeMarker(at: index, in: tokens) ? "unsafe" : nil
  }
  let isPointerType =
    token.text.hasPrefix("Unsafe") && token.text.dropFirst(6).first?.isUppercase == true
  return isPointerType || unsafeFunctions.contains(token.text) ? token.text : nil
}

/// Whether the `unsafe` at `index` is the marker, which an expression follows on its line, or a name, as Swift reads
/// it: after a `.`, before `in`, `is` or `as`, a closer, `,`, `:` or `=`, a binary operator (spaced on both sides or
/// on neither) or a call's `(` or `[` with no space before, it is a name; before a word, a literal, or a symbol with
/// space before it and none after (a prefix operator, a leading-dot member, a `(` or `[` starting an expression), the
/// marker.
private func isUnsafeMarker(at index: Int, in tokens: [Token]) -> Bool {
  if index > 0, tokens[index - 1].text == "." { return false }
  guard index + 1 < tokens.count, tokens[index + 1].line == tokens[index].line else { return false }
  let next = tokens[index + 1]
  switch next.kind {
  case .string, .regex: return true
  case .word: return !["in", "is", "as"].contains(next.text)
  case .symbol:
    guard ![")", "]", "}", ",", ":", "="].contains(next.text) else { return false }
    let spacedBefore = next.range.lowerBound > tokens[index].range.upperBound
    let tightAfter =
      index + 2 < tokens.count && tokens[index + 2].range.lowerBound == next.range.upperBound
    return spacedBefore && tightAfter
  }
}

/// The standard library's functions that skip a check the types make, by name.
private let unsafeFunctions: Set<String> = ["unsafeBitCast", "unsafeDowncast", "unsafeAddress"]
