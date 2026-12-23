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
      "it holds a \"[\" or a \"]\" with no partner, and htmx reads a filter to the \"]\" that closes it: give each bracket its partner, write one that is text in quotes, such as key==='[', or a \"/\" inside a regular expression's brackets as \"\\/\", as in /[\\/]/"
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
  // A string with no end is the last token: what was misread before it is told first.
  if reader.hasTakenEveryToken && !htmxTokens(text).endsItsStrings {
    switch reader.place {
    case .filter: return refusal(openString)
    case .modifiers: return refusal(openSelectorString)
    case .event, .every: break
    }
  }
  return misread.map(refusal)
}

/// What `HxEvent.custom` refuses in a name, which `HxTrigger.raw`'s may hold too.
package let eventNameRule: Wording =
  "an event name holds no whitespace, comma, \"[\", \"/\" or quote, which htmx reads as the name's end or a string's start: dispatch the event under a name without them, such as \"cart:updated\"; give a filter as HxTrigger(_:filter:)"

/// What a typed trigger's selector is refused with too, as the library writes its parentheses.
package let parenthesizedSelectorRule: Wording =
  "htmx reads a selector in parentheses, which one with a space or a comma needs, to its first \")\" or \"}\": give each selector an HxTrigger of its own, or name the elements by a class"

private let openString: Wording =
  "htmx starts a string at a quote and at a \"/\", a division's too, and reads what follows as its text up to the next: close it, write a division as a multiplication (event.clientX*0.5>1) and a \"/\" inside a regular expression's brackets as \"\\/\" (/[\\/]/), or test the condition in a Script file"

private let modifierFix: Wording =
  "once, changed, consume, delay:, throttle:, from:, target:, queue:, root: or threshold:, or a comma before another trigger"

/// The "]" of a regular expression's brackets, after a "/" in them, closes the filter.
private let filterEndFix: Wording =
  "write a \"/\" inside a regular expression's brackets as \"\\/\" (/[\\/]/)"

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

private func openParentheses(_ tokens: ArraySlice<String>) -> Int {
  tokens.count { $0 == "(" } - tokens.count { $0 == ")" }
}

private let modifiersWithoutValue = ["once", "changed", "consume"]

private let modifiersWithValue = [
  "delay", "throttle", "queue", "threshold", "from", "target", "root",
]

/// The names that htmx's `querySelectorAllExt` takes for a sibling, and that its trigger parser reads no selector after.
private let siblings = ["next": "nextElementSibling", "previous": "previousElementSibling"]

private func selectorFix(_ source: String) -> Wording {
  siblings[source].map { "write one after it, or the sibling as from:\(code: $0)" }
    ?? "write one after it, such as from:\(code: source) form"
}

/// Whether the text a selector stands in is a modifier: no element of HTML has the name of one.
private func isModifier(_ selector: String) -> Bool {
  modifiersWithoutValue.contains(selector)
    || (modifiersWithoutValue + modifiersWithValue).contains { selector.hasPrefix($0 + ":") }
}

/// Noncopyable, so the tokens it takes have one owner (decision 35).
private struct TriggerReader: ~Copyable {
  private var tokens: ArraySlice<String>
  /// The part of a trigger it stopped in, which says what a "/" there is. A filter's lasts to the first modifier after it.
  private(set) var place = Place.event

  enum Place {
    case event
    case every
    case filter
    case modifiers
  }

  var hasTakenEveryToken: Bool { tokens.isEmpty }

  init(_ tokens: [String]) {
    self.tokens = tokens[...]
  }

  /// `parseAndCacheTrigger`: nil when its last trigger is "x" alone, else what it reads otherwise than it is written, with the fix.
  mutating func misreadBeforeLastTrigger() -> Wording? {
    repeat {
      place = .event
      skipSpace()
      let event = take { $0 == "," || $0 == "[" || isHtmxSpace($0) }
      if tokens.isEmpty && event == "x" { return nil }
      // A string that holds a space, a comma or a "[" ends the name, and one with no end holds what follows the text.
      if startsAString { return eventNameRule }
      guard !event.isEmpty else {
        return
          "htmx reads an event's name first in each trigger: write one before a \"[\", and a comma only between two triggers"
      }
      if event == "every" {
        place = .every
        skipSpace()
        _ = take { $0 == "," || $0 == "[" || isHtmxSpace($0) }
        skipSpace()
      }
      if tokens.first == "[" { place = .filter }
      guard skipFilter() else {
        return "htmx reads a filter to the \"]\" that closes its \"[\", and none does: close it"
      }
      skipSpace()
      if event == "every", let word = tokens.first, word != "," {
        let rule: Wording =
          "htmx reads every, its interval and a filter, and no modifier after them: leave out what follows"
        return place == .filter ? "\(rule), or \(filterEndFix)" : rule
      }
      if place == .event { place = .modifiers }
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
    guard modifiersWithoutValue.contains(word) || modifiersWithValue.contains(word) else {
      if place == .filter {
        return
          "htmx ends a filter at the \"]\" that closes its \"[\", and has no modifier \(code: word) after it: \(filterEndFix), or after the filter \(modifierFix)"
      }
      return
        "htmx has no modifier \(code: word), and drops what follows it: write \(modifierFix)"
    }
    place = .modifiers
    if modifiersWithoutValue.contains(word) { return nil }
    guard tokens.first == ":" else {
      return "htmx reads \(code: word) with its value after a \":\": write it as \(code: word):…"
    }
    tokens.removeFirst()
    switch word {
    case "from" where !startsCombined:
      let (source, cut) = takeSelector()
      if let cut { return cut }
      guard ["closest", "find", "next", "previous"].contains(source) else { return nil }
      guard let space = tokens.popFirst(), space.unicodeScalars.allSatisfy(isHtmxSpace) else {
        return
          "htmx reads a selector after from:\(code: source), the next trigger's text where none is written: \(selectorFix(source))"
      }
      let isParenthesized = startsCombined
      let (selector, misread) = takeSelector()
      if !isParenthesized && isModifier(selector) {
        return
          "htmx reads \(code: selector) as the selector of from:\(code: source), and no modifier: \(selectorFix(source))"
      }
      if let misread { return misread }
      // htmx reads a bare next or previous before two spaces as the sibling, and a bare closest or find as an element's name.
      if selector.unicodeScalars.allSatisfy(isHtmxSpace) && siblings[source] == nil {
        return "from:\(code: source) has no selector: \(selectorFix(source))"
      }
    case "from", "target", "root": return takeSelector().misread
    default: _ = take { isHtmxSpace($0) || $0 == "," }
    }
    return nil
  }

  private var startsAString: Bool {
    tokens.first?.unicodeScalars.first.map(["\"", "'", "/"].contains) ?? false
  }

  private var startsCombined: Bool {
    tokens.first?.unicodeScalars.contains { $0 == "{" || $0 == "(" } ?? false
  }

  /// `consumeCSSSelector`. What is misread: one that ends inside parentheses of its own, at a ")", a space or a comma. The
  /// token it ends at is taken, so that `hasTakenEveryToken` tells a string with no end.
  private mutating func takeSelector() -> (selector: String, misread: Wording?) {
    guard startsCombined else {
      let selector = tokens.prefix { !$0.unicodeScalars.contains { isHtmxSpace($0) || $0 == "," } }
      tokens = tokens.dropFirst(selector.count)
      guard openParentheses(selector) > 0 else { return (selector.joined(), nil) }
      _ = tokens.popFirst()
      return (selector.joined(), parenthesizedSelectorRule)
    }
    tokens.removeFirst()
    let inside = tokens.prefix { !$0.unicodeScalars.contains { $0 == "}" || $0 == ")" } }
    tokens = tokens.dropFirst(inside.count)
    let end = tokens.popFirst()
    let isCutShort =
      end.map { ![")", "}"].contains($0) || inside.contains("(") || inside.contains("{") } ?? false
    return (inside.joined(), isCutShort ? parenthesizedSelectorRule : nil)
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
