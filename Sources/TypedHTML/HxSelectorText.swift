internal import AttributeRules

// How htmx 2.0.11 takes a selector, and a list of them, apart (decision 27): querySelectorAllExt and normalizeSelector
// of its dist/htmx.js. By scalar, as it reads UTF-16 units.

/// `selector` as htmx reads it whole: between "<" and "/>" it splits at no comma, and it takes the two off. Written so
/// everywhere but in hx-trigger, whose parser starts a string at the "/".
func markedForHtmx(_ selector: String) -> String {
  selector.utf8.contains(UInt8(ascii: ",")) ? "<\(selector)/>" : selector
}

/// Whether htmx takes `item`, a selector as it is written, for one item of its list, and the next for another.
func isOneItem(_ item: String, isLast: Bool) -> Bool {
  let (pieces, isMarkOpen) = splitByHtmx(Array(item.unicodeScalars))
  return pieces.count == 1 && (isLast || !isMarkOpen)
}

/// The places of the pieces that querySelectorAllExt splits `scalars` into: at each comma that has as many "<" as "/>"
/// before it, those in a string too. `isMarkOpen`: at the end they are not as many, and what follows is of the last piece.
private func splitByHtmx(
  _ scalars: [Unicode.Scalar]
) -> (pieces: [Range<Int>], isMarkOpen: Bool) {
  var pieces: [Range<Int>] = []
  var start = 0
  var marks = 0
  for index in scalars.indices {
    if scalars[index] == "," && marks == 0 {
      pieces.append(start..<index)
      start = index + 1
    } else if scalars[index] == "<" {
      marks += 1
    } else if scalars[index] == "/" && index + 1 < scalars.count && scalars[index + 1] == ">" {
      marks -= 1
    }
  }
  return (pieces + [start..<scalars.count], marks != 0)
}

/// Where an `HxSelector` stands: in an attribute of its own, or in a trigger's `from:`.
enum HxSelectorPlace {
  case attribute
  case triggerSource
}

/// A word that htmx reads at a selector's start.
private struct HtmxKeyword {
  let word: String
  /// The case that says it, if any.
  let use: Wording?
  /// What a trigger's `from:` takes in its place.
  let inTriggerSource: Wording?
  /// How htmx reads it in a piece after a comma too, where every other word is CSS to it.
  let inPieces: [HtmxPieceForm]
}

private enum HtmxPieceForm {
  /// The word is the whole piece.
  case alone
  /// The word, a space and a selector.
  case beforeASelector
}

/// Not "body", which is the same element to it and to CSS.
private let htmxKeywords = [
  HtmxKeyword(word: "this", use: ".this", inTriggerSource: ": \(leaveFromOut)", inPieces: []),
  HtmxKeyword(
    word: "closest", use: ".closest", inTriggerSource: nil, inPieces: [.beforeASelector]),
  HtmxKeyword(word: "find", use: ".find", inTriggerSource: nil, inPieces: [.beforeASelector]),
  HtmxKeyword(
    word: "next", use: ".next or .nextSibling", inTriggerSource: nil,
    inPieces: [.alone, .beforeASelector]),
  HtmxKeyword(
    word: "nextElementSibling", use: ".nextSibling", inTriggerSource: nil, inPieces: [.alone]),
  HtmxKeyword(
    word: "previous", use: ".previous or .previousSibling", inTriggerSource: nil,
    inPieces: [.alone, .beforeASelector]),
  HtmxKeyword(
    word: "previousElementSibling", use: ".previousSibling", inTriggerSource: nil,
    inPieces: [.alone]),
  // findAttributeTargets alone reads it, for the lists (`holdsInherit`).
  HtmxKeyword(
    word: "inherit", use: ".inherit, which stands only in include, indicator or disabledElt",
    inTriggerSource: nil, inPieces: []),
  HtmxKeyword(
    word: "document", use: nil, inTriggerSource: ": write from: .document", inPieces: [.alone]),
  HtmxKeyword(
    word: "window", use: nil, inTriggerSource: ": write from: .window", inPieces: [.alone]),
  HtmxKeyword(word: "root", use: nil, inTriggerSource: nil, inPieces: [.alone]),
  HtmxKeyword(word: "host", use: nil, inTriggerSource: nil, inPieces: [.alone]),
  // Read before a selector is split, so at its start alone.
  HtmxKeyword(word: "global", use: nil, inTriggerSource: nil, inPieces: []),
]

/// Whether htmx reads a piece after a comma as a word of its own and no CSS. "body" is one, as it may be a part of a
/// string, which is no element.
private func isOfHtmxsWords(_ piece: String) -> Bool {
  piece.hasBytes(of: "body")
    || htmxKeywords.contains { keyword in
      keyword.inPieces.contains { form in
        switch form {
        case .alone: piece.hasBytes(of: keyword.word)
        case .beforeASelector: piece.utf8.starts(with: (keyword.word + " ").utf8)
        }
      }
    }
}

let leaveFromOut: Wording = "leave from: out, as a trigger listens on its own element"

extension CSSSelector {
  /// What a refusal of `.css` says after the selector where it starts with a word of htmx's.
  func keywordRefusal(in place: HxSelectorPlace) -> Wording? {
    guard let keyword = keyword(in: place) else { return nil }
    let start: Wording = " starts with htmx's keyword \(code: keyword.word)"
    if place == .triggerSource, let fix = keyword.inTriggerSource { return "\(start)\(fix)" }
    if let use = keyword.use { return "\(start): use \(use)" }
    return
      "\(start), which no case of HxSelector says: leave it out, and name an element of the page"
  }

  /// Of a selector that stands where no `HxSelector` does and that htmx reads as one. `subject` begins each refusal;
  /// `window` is the fix where the place has a case for it.
  func checkInSwap(_ subject: Wording, window: Wording? = nil, into found: inout InitRefusals) {
    check(into: &found)
    guard !holdsHtmxsMarks else { return }
    if let word = keyword(in: .attribute)?.word {
      let fix: Wording =
        window.flatMap { word == "window" ? $0 : nil }
        ?? ", which is no CSS: give the CSS of the element itself, such as a class or \"main>form\""
      found.refuse(
        subject, .escaped(value), " starts with htmx's keyword \(code: word)\(fix)")
    }
    if !isOneItem(markedForHtmx(value), isLast: true) {
      found.refuse(subject, .escaped(value), marksInASwapsSelector)
    }
  }

  private func keyword(in place: HxSelectorPlace) -> HtmxKeyword? {
    let read = place == .triggerSource ? htmxPieces[0].text : value
    guard let first = htmxWords(read).first else { return nil }
    return htmxKeywords.first { first.hasBytes(of: $0.word) }
  }
}

private func marksInAString(_ examples: Wording) -> Wording {
  ": htmx counts each \"<\" and each \"/>\" in its strings among the marks that it puts around a selector, and splits it, or the list that it stands in, at another comma: write them as CSS's escapes, as in \(examples)"
}

let marksInAnHxSelector = marksInAString(
  ##".css(#"[title='a \00003c\000020b']"#) for the title "a < b" and .css(#"[title='a\00002f>b']"#) for the title "a/>b""##
)

/// Each example is the literal alone, and holds no space, at which hx-swap is split.
private let marksInASwapsSelector = marksInAString(
  ##"#"[title='a\00003cb']"# for the title "a<b" and #"[title='a\00002f>b']"# for the title "a/>b""##
)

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
      || pieces.dropFirst().contains { isOfHtmxsWords($0.text) }
  }

  /// Unmarked. `isChanged`: htmx takes off what stands in one of CSS's strings, whitespace or marks at an end, or the
  /// whitespace after a comma of a name (`.a\, b`), which there says that `b` stands in `.a\,`; or it drops the piece, an
  /// empty last one, and with it the comma of the name before (`.a\,`, of which it asks for `.a\`).
  var htmxPieces: [(text: String, isChanged: Bool)] {
    let scalars = Array(value.unicodeScalars)
    let isQuoted = quotedPlaces(scalars)
    return splitByHtmx(scalars).pieces.map { piece(scalars, isQuoted, $0) }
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
  let isDropped = range.lowerBound == scalars.count
  return (
    text,
    isAfterACommaOfAName && isDropped
      || left.contains { isQuoted[$0] || isAfterACommaOfAName && $0 < kept.lowerBound }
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
