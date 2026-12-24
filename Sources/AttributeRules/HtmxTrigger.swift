// How htmx 2.0.11 reads the text of an hx-trigger (tokenizeString, maybeGenerateConditional, parseInterval and
// parseAndCacheTrigger of its dist/htmx.js), for the two texts the code writes itself: a trigger's filter and
// `HxTrigger.raw`'s (DESIGN.md decision 58). By scalar, as it reads UTF-16 units.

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
      "it \(blankFilterRule), such as \"this.value!==''\", or leave filter: out"
    )
  }
  let (tokens, endsItsStrings) = htmxTokens(text)
  if !endsItsStrings { return refusal(openString) }
  guard openBrackets(tokens) == 0 else {
    return refusal(
      "it holds a \"[\" or a \"]\" with no partner, and htmx reads a filter to the \"]\" that closes it: give each bracket its partner, write one that is text in quotes, such as key==='[', or \(slashInBrackets)"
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

/// A browser converts a timer's delay to a 32-bit integer of milliseconds, so a longer one wraps and fires at once.
package let longestTimerMilliseconds = 2_147_483_647

/// This rule and the next refuse a time in `HxTrigger.raw`'s text and a `Duration` given to `Hx` alike.
package let timePastATimerRule: Wording =
  "a browser's timer waits at most \(longestTimerMilliseconds) ms (about 24.8 days); give a shorter duration"

package let partOfAMillisecondRule: Wording =
  "htmx reads whole milliseconds; give a multiple of 1 ms"

/// How a "/" that would end htmx's string is written, in JavaScript and in the Swift literal that holds it.
private let slashInBrackets: Wording =
  "a \"/\" inside a regular expression's brackets as \\/ (/[\\/]/), which a Swift literal writes \"\\\\/\" or #\"\\/\"#"

private let openString: Wording =
  "htmx starts a string at a quote and at a \"/\", a division's too, and reads what follows as its text up to the next: close it, write a division as a multiplication (event.clientX*0.5>1) and \(slashInBrackets), or test the condition in a Script file"

private let modifierFix: Wording =
  "once, changed, consume, delay:, throttle:, from:, target:, queue:, root: or threshold:, or a comma before another trigger"

/// `HxTrigger(_:filter:)`'s and `raw`'s. By `isBlank` for both: of what that takes, JavaScript makes a syntax error, and of
/// the four fillers of Hangul, letters to it (U+115F, U+1160, U+3164, U+FFA0), a name that a page has nothing under. All
/// that JavaScript takes for whitespace is among it. Of nothing at all htmx makes `true`, a filter that lets each event by.
private let blankFilterRule: Wording = "is empty or whitespace: write the condition"

/// The "]" of a regular expression's brackets, after a "/" in them, closes the filter.
private let filterEndFix: Wording = "write \(slashInBrackets)"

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

/// The tokens of a selector that CSS reads as marks: one after a "\" is a character of a name, as the "(" of `.a\(b`.
/// `escapesTheNext`: whether the last is such a "\".
private func marks(_ selector: ArraySlice<String>) -> (tokens: [String], escapesTheNext: Bool) {
  var marks: [String] = []
  var isEscaped = false
  for token in selector {
    if isEscaped {
      isEscaped = false
    } else if token == "\\" {
      isEscaped = true
    } else {
      marks.append(token)
    }
  }
  return (marks, isEscaped)
}

/// `parseInterval`'s number and unit, without one for ms. It reads the number by `parseFloat`, which drops what follows
/// it, so that "1h" is 1 ms to htmx: nil for what is no number whole, and for one below zero, at which no timer is set.
/// `refusal`: why a browser does not wait the time.
private func htmxTime(_ text: String) -> (isZero: Bool, refusal: Wording?)? {
  let units = [("ms", 1.0), ("s", 1_000.0), ("m", 60_000.0)]
  let (unit, unitMilliseconds) = units.first { text.hasSuffix($0.0) } ?? ("", 1)
  let digits = text.dropLast(unit.count)
  guard digits.utf8.allSatisfy({ isASCIIDigit($0) || ".eE+-".utf8.contains($0) }),
    let number = Double(digits), number >= 0
  else { return nil }
  // The nearest whole number is this one cut off: `rounded()` would call libm (decision 13).
  let milliseconds = number * unitMilliseconds + 0.5
  guard milliseconds < Double(longestTimerMilliseconds + 1) else {
    return (false, timePastATimerRule)
  }
  // Divided back, as the product is inexact: 1.005 * 1000 is below 1005, and 1005 / 1000 is the Double that "1.005" is.
  let isWhole = Double(Int(milliseconds)) / unitMilliseconds == number
  return (number == 0, isWhole ? nil : partOfAMillisecondRule)
}

private let modifiersWithoutValue = ["once", "changed", "consume"]

private let times = ["delay", "throttle"]

private func isBareNumber(_ time: String) -> Bool {
  time.utf8.last.map { isASCIIDigit($0) || $0 == UInt8(ascii: ".") } ?? false
}

/// Each with a value of its own as the fix writes it.
private let modifiersWithValue = [
  "delay": "500ms", "throttle": "500ms", "queue": "last", "threshold": "0.5", "from": "body",
  "target": ".row", "root": ".list",
]

/// The names that htmx's `querySelectorAllExt` takes for a sibling, and that its trigger parser reads no selector after.
private let siblings = ["next": "nextElementSibling", "previous": "previousElementSibling"]

private func selectorFix(_ source: String) -> Wording {
  siblings[source].map { "write one after it, or the sibling as from:\(code: $0)" }
    ?? "write one after it, such as from:\(code: source) form"
}

private func parenthesesFix(_ word: String) -> Wording {
  let closest: Wording = word == "from" ? " or from:closest (form .row)" : ""
  return
    "write the whole selector in parentheses, such as \(code: word):(form .row)\(closest)"
}

/// Whether the text a selector stands in is a modifier: no element of HTML has the name of one.
private func isModifier(_ selector: String) -> Bool {
  modifiersWithoutValue.contains(selector)
    || (modifiersWithoutValue + modifiersWithValue.keys).contains { selector.hasPrefix($0 + ":") }
}

/// Noncopyable, so the tokens it takes have one owner (decision 35).
private struct TriggerReader: ~Copyable {
  private var tokens: ArraySlice<String>
  /// The part of a trigger it stopped in, which says what a "/" there is. A filter's lasts to the first modifier after it.
  private(set) var place = Place.event
  /// What was read last, where it says how a word after it came to stand there.
  private var previous = Previous.other

  private enum Previous {
    case other
    /// A selector in no parentheses, of the modifier named: a space or a comma of its own may have ended it.
    case bareSelector(of: String)
    /// A time with no unit, of the word named: the unit may stand after a space.
    case bareNumber(of: String)
  }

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
        let interval = take { $0 == "," || $0 == "[" || isHtmxSpace($0) }
        guard let time = htmxTime(interval), !time.isZero else {
          return interval.isEmpty
            ? "htmx reads an interval after every, a number above zero and ms, s or m, and none stands there: write one, such as every 2s"
            : "htmx reads \(code: interval) as the interval of every, which takes a number above zero and ms, s or m: write one there, such as every 2s"
        }
        if let refusal = time.refusal, !isBareNumber(interval) || !unitMayFollow {
          return "in every \(code: interval), \(refusal)"
        }
        previous = isBareNumber(interval) ? .bareNumber(of: event) : .other
        skipSpace()
      }
      if tokens.first == "[" {
        place = .filter
        guard let filter = takeFilter() else {
          return "htmx reads a filter to the \"]\" that closes its \"[\", and none does: close it"
        }
        if isBlank(filter) {
          return
            "the filter after \(code: event) \(blankFilterRule), such as [this.value!==''], or leave the brackets out"
        }
      }
      skipSpace()
      if event == "every", let word = tokens.first, word != "," {
        let rule: Wording =
          if case .bareNumber = previous {
            "htmx takes an interval with no unit for ms, and reads no word after it but a filter: write the unit right after the number, such as every 2s, and leave out what else follows"
          } else {
            "htmx reads every, its interval and a filter, and no modifier after them: leave out what follows"
          }
        return place == .filter ? "\(rule), or \(filterEndFix)" : rule
      }
      if place == .event { place = .modifiers }
      previous = .other
      while let word = tokens.first, word != "," {
        tokens.removeFirst()
        if let misread = skipModifier(word) { return misread }
        skipSpace()
      }
    } while tokens.popFirst() == ","
    return
      "htmx reads a selector that begins with \"(\" or \"{\" to the next \")\" or \"}\", and none follows: close it"
  }

  /// `maybeGenerateConditional`, at a "[": what stands between it and the "]" that closes it, nil where none does.
  private mutating func takeFilter() -> String? {
    var filter = ""
    var depth = 0
    while let token = tokens.popFirst() {
      if token == "]" { depth -= 1 }
      if depth == 0 && token == "]" { return filter }
      if depth > 0 { filter += token }
      if token == "[" { depth += 1 }
    }
    return nil
  }

  /// What is misread of the modifier `word` begins, or nil: htmx reports a word it has no modifier for, and drops the token
  /// after it.
  private mutating func skipModifier(_ word: String) -> Wording? {
    guard modifiersWithoutValue.contains(word) || modifiersWithValue[word] != nil else {
      if place == .filter {
        return
          "htmx ends a filter at the \"]\" that closes its \"[\", and has no modifier \(code: word) after it: \(filterEndFix), or after the filter \(modifierFix)"
      }
      switch previous {
      case .bareSelector(let owner):
        return
          "htmx ends a selector in no parentheses at its first space or comma, and has no modifier \(code: word) after it: \(parenthesesFix(owner)), or after the selector \(modifierFix)"
      case .bareNumber(let owner):
        return
          "htmx takes a time with no unit for ms, and has no modifier \(code: word) after it: write the unit right after the number, such as \(code: owner):500ms, or after the time \(modifierFix)"
      case .other: break
      }
      return
        "htmx has no modifier \(code: word), and drops what follows it: write \(modifierFix)"
    }
    place = .modifiers
    previous = .other
    if modifiersWithoutValue.contains(word) { return nil }
    guard tokens.first == ":" else {
      return "htmx reads \(code: word) with its value after a \":\": write it as \(code: word):…"
    }
    tokens.removeFirst()
    switch word {
    case "from", "target", "root":
      let isBare = !startsCombined
      if isBare { previous = .bareSelector(of: word) }
      let (source, cut) = takeSelector(of: word)
      if let cut { return cut }
      guard word == "from", isBare,
        ["closest", "find", "next", "previous"].contains(source)
      else { return misreadValue(source, of: word) }
      guard let space = tokens.popFirst(), space.unicodeScalars.allSatisfy(isHtmxSpace) else {
        return
          "htmx reads a selector after from:\(code: source), the next trigger's text where none is written: \(selectorFix(source))"
      }
      if tokens.first?.unicodeScalars.allSatisfy(isHtmxSpace) == true {
        // htmx reads a bare next or previous here as the sibling, and a bare closest or find as an element's name.
        previous = .other
        skipSpace()
        if let next = tokens.first, next != ",", !modifiersWithoutValue.contains(next),
          modifiersWithValue[next] == nil
        {
          return
            "htmx reads the selector of from:\(code: source) after one space, and more than one stands there: write one space, as in from:\(code: source) form"
        }
        return siblings[source] == nil ? noSelector(of: source) : nil
      }
      let isParenthesized = startsCombined
      previous = isParenthesized ? .other : .bareSelector(of: word)
      let (selector, misread) = takeSelector(of: word)
      if !isParenthesized && isModifier(selector) {
        return
          "htmx reads \(code: selector) as the selector of from:\(code: source), and no modifier: \(selectorFix(source))"
      }
      if let misread { return misread }
      if selector.unicodeScalars.allSatisfy(isHtmxSpace) && siblings[source] == nil {
        return noSelector(of: source)
      }
      return nil
    default:
      let value = take { isHtmxSpace($0) || $0 == "," }
      if times.contains(word) && isBareNumber(value) { previous = .bareNumber(of: word) }
      return misreadValue(value, of: word)
    }
  }

  private func noSelector(of source: String) -> Wording {
    "from:\(code: source) has no selector: \(selectorFix(source))"
  }

  /// What is misread of the value of the modifier `word`: none, a modifier's word, or a time that is no number
  /// or that a browser does not wait.
  private func misreadValue(_ value: String, of word: String) -> Wording? {
    let fix: Wording =
      "write one there, such as \(code: word):\(code: modifiersWithValue[word] ?? "")"
    if value.unicodeScalars.allSatisfy(isHtmxSpace) {
      // A string that holds a space or has no end is told of as the word it is read as next.
      if startsAString { return nil }
      return "htmx reads a value right after \(code: word):, and none stands there: \(fix)"
    }
    if times.contains(word) {
      guard let time = htmxTime(value) else {
        return
          "htmx reads \(code: value) as the value of \(code: word):, which takes a number, zero or more, and ms, s or m: \(fix)"
      }
      if isBareNumber(value) && unitMayFollow { return nil }
      return time.refusal.map { "in \(code: word):\(code: value), \($0)" }
    }
    guard isModifier(value) else { return nil }
    return "htmx reads \(code: value) as the value of \(code: word):, and no modifier: \(fix)"
  }

  /// Whether a word that is no modifier comes next, as the "s" of `0.5 s`: after a number with no unit it is told of as
  /// the unit it may be, before the number is judged as ms.
  private var unitMayFollow: Bool {
    guard let word = tokens.first(where: { !$0.unicodeScalars.allSatisfy(isHtmxSpace) }) else {
      return false
    }
    return ![",", "["].contains(word) && !modifiersWithoutValue.contains(word)
      && modifiersWithValue[word] == nil
  }

  private var startsAString: Bool {
    // A closure: of the bare method, `.map(["/"].contains)`, Swift 6.2 takes the overload that looks for a sequence.
    tokens.first?.unicodeScalars.first.map { ["\"", "'", "/"].contains($0) } ?? false
  }

  private var startsCombined: Bool {
    tokens.first?.unicodeScalars.contains { $0 == "{" || $0 == "(" } ?? false
  }

  /// `consumeCSSSelector`. What is misread: one that begins with a string that holds a "(" or a "{", which htmx drops as it
  /// does the "(" itself, and one that ends inside parentheses of its own, at a ")", a space or a comma. The token it ends
  /// at is taken, as such a string is, so that `hasTakenEveryToken` tells a string with no end.
  private mutating func takeSelector(of word: String) -> (selector: String, misread: Wording?) {
    guard startsCombined else {
      let selector = tokens.prefix { !$0.unicodeScalars.contains { isHtmxSpace($0) || $0 == "," } }
      tokens = tokens.dropFirst(selector.count)
      let (marks, escapesTheEnd) = marks(selector)
      var misread: Wording?
      if marks.count(where: { $0 == "(" }) > marks.count(where: { $0 == ")" }) {
        misread = parenthesizedSelectorRule
      } else if escapesTheEnd {
        misread =
          "htmx ends a selector in no parentheses at its first space or comma, an escaped one too: \(parenthesesFix(word))"
      }
      if misread != nil { _ = tokens.popFirst() }
      return (selector.joined(), misread)
    }
    let opening = tokens.removeFirst()
    guard ["(", "{"].contains(opening) else {
      return (
        opening,
        "htmx drops \(code: opening) where a selector begins with it, as it does each string, from a quote or a \"/\" to its next, that holds a \"(\" or a \"{\": begin the selector with an element's name, a class or an attribute selector, such as [title=\"a(b\"]"
      )
    }
    let inside = tokens.prefix { !$0.unicodeScalars.contains { $0 == "}" || $0 == ")" } }
    tokens = tokens.dropFirst(inside.count)
    let end = tokens.popFirst()
    let (marks, escapesTheEnd) = marks(inside)
    let isCutShort =
      end.map {
        ![")", "}"].contains($0) || escapesTheEnd || marks.contains("(") || marks.contains("{")
      } ?? false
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
