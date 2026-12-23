// How htmx 2.0.11 reads the text of an hx-trigger (tokenizeString, maybeGenerateConditional and parseAndCacheTrigger of
// its dist/htmx.js), for the two texts the code writes itself: a trigger's filter and `HxTrigger.raw`'s (DESIGN.md
// decision 58). By scalar, as it reads UTF-16 units.

/// JavaScript's `\s`, at which htmx splits its attributes' values and which its `trim()` takes off: Unicode's
/// White_Space without U+0085, and U+FEFF. Of a scalar: a Character may hold a space after a scalar that joins it
/// (U+0600), and is then no whitespace.
package func isHtmxSpace(_ scalar: Unicode.Scalar) -> Bool {
  scalar == "\u{FEFF}" || scalar.properties.isWhitespace && scalar != "\u{85}"
}

/// Decision 58: the filter is a StaticString, the code's own, so the words quote it.
package func hxTriggerFilterRefusal(_ text: String) -> RefusalText? {
  func refusal(_ rule: Wording) -> RefusalText {
    RefusalText("HxTrigger filter \(code: text.debugDescription): \(rule)")
  }
  if isBlank(text) {
    return refusal(
      "it is empty or whitespace: write the condition, such as \"this.value!==''\", or leave filter: out"
    )
  }
  let (tokens, endsItsStrings) = htmxTokens(text)
  if !endsItsStrings { return refusal(openString) }
  guard openBrackets(tokens) == 0 else {
    return refusal(
      "it holds a \"[\" or a \"]\" with no partner, and htmx reads a filter to the \"]\" that closes it: give each bracket its partner, or write one that is text in quotes, such as key==='['"
    )
  }
  return nil
}

/// Decision 58: `HxTrigger.raw`'s text is a StaticString too.
package func hxTriggerRawRefusal(_ text: String) -> RefusalText? {
  func refusal(_ rule: Wording) -> RefusalText {
    RefusalText("HxTrigger.raw \(code: text.debugDescription): \(rule)")
  }
  if text.unicodeScalars.allSatisfy(isHtmxSpace) {
    return refusal(
      "it is empty or whitespace, which htmx reads as no trigger: write the trigger, such as \"intersect threshold:0.5\", or leave it out of the list"
    )
  }
  // A trigger written after the text, behind a comma, is read as one of its own where htmx ends the text's where it ends.
  var reader = TriggerReader(htmxTokens(text + ",x").tokens)
  let misread = reader.misreadBeforeLastTrigger()
  if !htmxTokens(text).endsItsStrings {
    return refusal(reader.isPastAFilter ? openSelectorString : openString)
  }
  return misread.map(refusal)
}

private let openString: Wording =
  "htmx starts a string at a quote and at a \"/\", a division's too, and reads what follows as its text up to the next: close it, write a division as a multiplication (event.clientX*0.5>1), or test the condition in a Script file"

private let openSelectorString: Wording =
  "htmx starts a string at a quote and at a \"/\", and reads what follows as its text up to the next: close it, or name a selector's elements by a class, or by an attribute selector with its value in quotes, such as [id=\"a/b\"]"

/// `tokenizeString`: a name, a string from a quote or a "/" to its next one, but one after a "\", or one scalar.
private func htmxTokens(_ text: String) -> (tokens: [String], endsItsStrings: Bool) {
  let scalars = Array(text.unicodeScalars)
  var tokens: [String] = []
  var endsItsStrings = true
  var position = 0
  func token(to end: Int) -> String {
    var written = String.UnicodeScalarView()
    written.append(contentsOf: scalars[position..<end])
    return String(written)
  }
  while position < scalars.count {
    let first = scalars[position]
    var end = position + 1
    if isNameScalar(first) && !("0"..."9").contains(first) {
      while end < scalars.count && isNameScalar(scalars[end]) { end += 1 }
    } else if ["\"", "'", "/"].contains(first) {
      while end < scalars.count && scalars[end] != first {
        end += scalars[end] == "\\" ? 2 : 1
      }
      endsItsStrings = end < scalars.count
      end = min(scalars.count, end + 1)
    }
    tokens.append(token(to: end))
    position = end
  }
  return (tokens, endsItsStrings)
}

private func isNameScalar(_ scalar: Unicode.Scalar) -> Bool {
  guard scalar.isASCII else { return false }
  return isASCIIAlphanumeric(UInt8(scalar.value)) || scalar == "_" || scalar == "$"
}

/// The "[" left open, or nil at a "]" that closes none. A bracket in a string is no token of its own.
private func openBrackets(_ tokens: [String]) -> Int? {
  var depth = 0
  for token in tokens {
    if token == "[" { depth += 1 }
    if token == "]" { depth -= 1 }
    if depth < 0 { return nil }
  }
  return depth
}

/// Noncopyable, so the tokens it takes have one owner (decision 35).
private struct TriggerReader: ~Copyable {
  private var tokens: ArraySlice<String>
  /// Whether it stopped among a trigger's modifiers, where a "/" is a selector's and no division.
  private(set) var isPastAFilter = false

  init(_ tokens: [String]) {
    self.tokens = tokens[...]
  }

  /// `parseAndCacheTrigger`: nil when its last trigger is "x" alone, else what it reads otherwise than it is written, with the fix.
  mutating func misreadBeforeLastTrigger() -> Wording? {
    repeat {
      isPastAFilter = false
      skipSpace()
      let event = take { $0 == "," || $0 == "[" || isHtmxSpace($0) }
      if tokens.isEmpty && event == "x" { return nil }
      guard !event.isEmpty else {
        return
          "htmx reads an event's name first in each trigger: write one before a \"[\", and a comma only between two triggers"
      }
      if event == "every" {
        skipSpace()
        _ = take { $0 == "," || $0 == "[" || isHtmxSpace($0) }
        skipSpace()
      }
      guard skipFilter() else {
        return "htmx reads a filter to the \"]\" that closes its \"[\", and none does: close it"
      }
      isPastAFilter = true
      skipSpace()
      if event == "every", let word = tokens.first, word != "," {
        return
          "htmx reads every, its interval and a filter, and no modifier after them: leave out what follows"
      }
      while let word = tokens.first, word != "," {
        tokens.removeFirst()
        if let misread = skipModifier(word) { return misread }
        skipSpace()
      }
    } while tokens.popFirst() == ","
    return
      "htmx reads a selector that begins with \"(\" or \"{\" to the next \")\" or \"}\", and none follows: close it"
  }

  /// `maybeGenerateConditional`: false where its "[" has no end.
  private mutating func skipFilter() -> Bool {
    guard tokens.first == "[" else { return true }
    var depth = 0
    while let token = tokens.popFirst() {
      if token == "[" { depth += 1 }
      if token == "]" { depth -= 1 }
      if depth == 0 { return true }
    }
    return false
  }

  /// What is misread of the modifier `word` begins, or nil: htmx reports a word it has no modifier for, and drops the token
  /// after it.
  private mutating func skipModifier(_ word: String) -> Wording? {
    if ["once", "changed", "consume"].contains(word) { return nil }
    guard ["delay", "throttle", "queue", "threshold", "from", "target", "root"].contains(word)
    else {
      return
        "htmx has no modifier \(code: word), and drops what follows it: write once, changed, consume, delay:, throttle:, from:, target:, queue:, root: or threshold:, or a comma before another trigger"
    }
    guard tokens.first == ":" else {
      return "htmx reads \(code: word) with its value after a \":\": write it as \(code: word):…"
    }
    tokens.removeFirst()
    switch word {
    case "from" where !startsCombined:
      let source = take { isHtmxSpace($0) || $0 == "," }
      guard ["closest", "find", "next", "previous"].contains(source) else { return nil }
      guard let space = tokens.popFirst(), space.unicodeScalars.allSatisfy(isHtmxSpace) else {
        return
          "htmx reads a selector after from:\(code: source), the next trigger's text where none is written: write one, or a sibling as from:nextElementSibling or from:previousElementSibling"
      }
      skipSelector()
    case "from", "target", "root": skipSelector()
    default: _ = take { isHtmxSpace($0) || $0 == "," }
    }
    return nil
  }

  private var startsCombined: Bool {
    tokens.first?.unicodeScalars.contains { $0 == "{" || $0 == "(" } ?? false
  }

  /// `consumeCSSSelector`.
  private mutating func skipSelector() {
    guard startsCombined else {
      _ = take { isHtmxSpace($0) || $0 == "," }
      return
    }
    tokens.removeFirst()
    _ = take { $0 == "}" || $0 == ")" }
    _ = tokens.popFirst()
  }

  private mutating func skipSpace() {
    while let token = tokens.first, token.unicodeScalars.allSatisfy(isHtmxSpace) {
      tokens.removeFirst()
    }
  }

  /// `consumeUntil`: up to a token that holds, anywhere in it, a scalar of `isEnd`.
  private mutating func take(until isEnd: (Unicode.Scalar) -> Bool) -> String {
    var taken = ""
    while let token = tokens.first, !token.unicodeScalars.contains(where: isEnd) {
      taken += token
      tokens.removeFirst()
    }
    return taken
  }
}
