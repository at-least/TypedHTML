internal import AttributeRules

// How htmx 2.0.11 takes a selector, and a list of them, apart (decision 27): querySelectorAllExt and normalizeSelector
// of its dist/htmx.js. By scalar, as it reads UTF-16 units.

/// `selector` as htmx reads it whole: between "<" and "/>" it splits at no comma, and it takes the two off. Written so
/// everywhere but in hx-trigger, whose parser starts a string at the "/".
func markedForHtmx(_ selector: String) -> String {
  selector.utf8.contains(UInt8(ascii: ",")) ? "<\(selector)/>" : selector
}

/// Whether htmx takes `item`, a selector as it is written, for one item of its list: it splits at each comma that has as
/// many "<" as "/>" before it, those in a string too.
func isOneItem(_ item: String, isLast: Bool) -> Bool {
  var marks = 0
  var previous: UInt8 = 0
  for byte in item.utf8 {
    switch byte {
    case UInt8(ascii: ",") where marks == 0: return false
    case UInt8(ascii: "<"): marks += 1
    case UInt8(ascii: ">") where previous == UInt8(ascii: "/"): marks -= 1
    default: break
    }
    previous = byte
  }
  return isLast || marks == 0
}

/// Where an `HxSelector` stands: in an attribute of its own, or in a trigger's `from:`.
enum HxSelectorPlace {
  case attribute
  case triggerSource
}

/// The words that htmx reads at a selector's start, each with the case that says it, if any, and with what a trigger's
/// `from:` takes in its place. Not "body", which is the same element to it and to CSS.
private let htmxKeywords: [(keyword: String, use: Wording?, inTriggerSource: Wording?)] = [
  ("this", ".this", ": \(leaveFromOut)"), ("closest", ".closest", nil), ("find", ".find", nil),
  ("next", ".next or .nextSibling", nil), ("nextElementSibling", ".nextSibling", nil),
  ("previous", ".previous or .previousSibling", nil),
  ("previousElementSibling", ".previousSibling", nil),
  ("inherit", ".inherit, which stands only in include, indicator or disabledElt", nil),
  ("document", nil, ": write from: .document"), ("window", nil, ": write from: .window"),
  ("root", nil, nil), ("host", nil, nil), ("global", nil, nil),
]

let leaveFromOut: Wording = "leave from: out, as a trigger listens on its own element"

extension CSSSelector {
  /// What a refusal of `.css` says after the selector where it starts with a word of htmx's.
  func keywordRefusal(in place: HxSelectorPlace) -> Wording? {
    guard let (keyword, use, inTriggerSource) = keyword(in: place) else { return nil }
    let start: Wording = " starts with htmx's keyword \(code: keyword)"
    if place == .triggerSource, let inTriggerSource { return "\(start)\(inTriggerSource)" }
    if let use { return "\(start): use \(use)" }
    return
      "\(start), which no case of HxSelector says: leave it out, and name an element of the page"
  }

  /// Of a selector that stands where no `HxSelector` does and that htmx reads as one. `subject` begins each refusal;
  /// `window` is the fix where the place has a case for it.
  func checkInSwap(_ subject: Wording, window: Wording? = nil, into found: inout Refusals) {
    check(into: &found)
    guard !holdsHtmxsMarks else { return }
    if let (keyword, _, _) = keyword(in: .attribute) {
      let fix: Wording =
        window.flatMap { keyword == "window" ? $0 : nil }
        ?? ", which is no CSS: give the CSS of the element itself, such as a class or \"main>form\""
      found.refuse(
        subject, .escaped(value), " starts with htmx's keyword \(code: keyword)\(fix)")
    }
    if !isOneItem(markedForHtmx(value), isLast: true) {
      found.refuse(subject, .escaped(value), marksInAString)
    }
  }

  private func keyword(
    in place: HxSelectorPlace
  ) -> (keyword: String, use: Wording?, inTriggerSource: Wording?)? {
    let read = place == .triggerSource ? htmxPieces[0].text : value
    guard let first = htmxWords(read).first else { return nil }
    return htmxKeywords.first { first.hasBytes(of: $0.keyword) }
  }
}

let marksInAString: Wording =
  ##": htmx counts each "<" and each "/>" in its strings among the marks that it puts around a selector, and splits it, or the list that it stands in, at another comma: write them as CSS's escapes, as in .css(#"[title='a \00003c\000020b']"#) for the title "a < b" and .css(#"[title='a\00002f>b']"#) for the title "a/>b""##

/// Whether findAttributeTargets, which looks for the word in the whole attribute, finds it between two commas.
func holdsInherit(_ selector: String) -> Bool {
  selector.unicodeScalars.split(separator: ",", omittingEmptySubsequences: false)
    .dropFirst().dropLast().contains { piece in
      let words = htmxWords(String(piece))
      return words.count == 1 && words[0].hasBytes(of: "inherit")
    }
}

extension CSSSelector {
  /// No CSS has a "<" or a "/" outside a string but an escaped one.
  var holdsHtmxsMarks: Bool {
    let scalars = Array(value.unicodeScalars)
    let isQuoted = quotedPlaces(scalars)
    return scalars.indices.contains { index in
      !isQuoted[index]
        && (scalars[index] == "<"
          || scalars[index] == "/" && index + 1 < scalars.count && scalars[index + 1] == ">")
    }
  }

  /// Whether htmx reads a piece of the selector, unmarked, otherwise than it stands. A comma of CSS's own list splits it
  /// too, and it joins what begins with no word of its own by commas again.
  var changesWhereHtmxSplitsIt: Bool {
    let pieces = htmxPieces
    return pieces.contains(where: \.isChanged)
      || pieces.dropFirst().contains { piece in
        htmxPieceWords.contains {
          $0.utf8.last == UInt8(ascii: " ")
            ? piece.text.utf8.starts(with: $0.utf8) : piece.text.hasBytes(of: $0)
        }
      }
  }

  /// Unmarked. `isChanged`: htmx takes off what stands in one of CSS's strings, whitespace or marks at an end, or the
  /// whitespace after a comma of a name (`.a\, b`), which there says that `b` stands in `.a\,`.
  var htmxPieces: [(text: String, isChanged: Bool)] {
    let scalars = Array(value.unicodeScalars)
    let isQuoted = quotedPlaces(scalars)
    var pieces: [(text: String, isChanged: Bool)] = []
    var start = 0
    var marks = 0
    for index in scalars.indices {
      if scalars[index] == "," && marks == 0 {
        pieces.append(piece(scalars, isQuoted, start..<index))
        start = index + 1
      } else if scalars[index] == "<" {
        marks += 1
      } else if scalars[index] == "/" && index + 1 < scalars.count && scalars[index + 1] == ">" {
        marks -= 1
      }
    }
    pieces.append(piece(scalars, isQuoted, start..<scalars.count))
    return pieces
  }
}

/// normalizeSelector's reading of the scalars at `range`.
private func piece(
  _ scalars: [Unicode.Scalar], _ isQuoted: [Bool], _ range: Range<Int>
) -> (text: String, isChanged: Bool) {
  var kept = range
  while let first = kept.first, isHtmxSpace(scalars[first]) { kept.removeFirst() }
  while let last = kept.last, isHtmxSpace(scalars[last]) { kept.removeLast() }
  let read = scalars[kept]
  if read.count > 2 && read.first == "<" && read.suffix(2).elementsEqual(["/", ">"]) {
    kept = kept.dropFirst().dropLast(2)
  }
  let left = Array(range.lowerBound..<kept.lowerBound) + Array(kept.upperBound..<range.upperBound)
  var text = ""
  text.unicodeScalars.append(contentsOf: scalars[kept])
  let isAfterACommaOfAName = range.lowerBound > 0 && isQuoted[range.lowerBound - 1]
  return (
    text, left.contains { isQuoted[$0] || isAfterACommaOfAName && $0 < kept.lowerBound }
  )
}

/// Of each scalar, whether it stands in one of CSS's strings, its quotes among them, or after a "\".
private func quotedPlaces(_ scalars: [Unicode.Scalar]) -> [Bool] {
  var quote: Unicode.Scalar?
  var isEscaped = false
  return scalars.map { scalar in
    if isEscaped {
      isEscaped = false
      return true
    }
    if scalar == "\\" {
      isEscaped = true
    } else if let open = quote {
      if scalar == open { quote = nil }
      return true
    } else if scalar == "\"" || scalar == "'" {
      quote = scalar
    }
    return quote != nil
  }
}

/// What a piece after a comma is to htmx and to no CSS: one that begins with a keyword and its space, or is the word
/// alone.
private let htmxPieceWords = [
  "closest ", "find ", "next ", "previous ", "next", "nextElementSibling", "previous",
  "previousElementSibling", "inherit", "body", "document", "window", "root", "host",
]
