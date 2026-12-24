// How htmx 2.0.11 splits the values it takes several things from (DESIGN.md decision 27): querySelectorAllExt,
// issueAjaxRequest and filterValues of its dist/htmx.js. By scalar, as it reads UTF-16 units.

/// A selector as querySelectorAllExt takes it apart before it looks for a keyword in each piece: at each comma, those of
/// CSS's brackets and strings among them, but none while more "<" than "/>" stand before it, or fewer.
package struct HxSelectorPieces {
  /// Each as normalizeSelector gives it: with no whitespace at its ends, and without the "<" and the "/>" that it stands
  /// between.
  package let texts: [String]
  /// A comma in one of CSS's strings ends a piece and has whitespace beside it, which is taken off with the piece's.
  package let trimsAString: Bool
  /// Whether a comma after the selector, in the list that it stands in, splits it from the next.
  package let endsAtAComma: Bool

  package init(_ selector: String) {
    let scalars = Array(selector.unicodeScalars)
    var texts: [String] = []
    var trimsAString = false
    var start = 0
    var marks = 0
    var quote: Unicode.Scalar?
    var isEscaped = false
    for (index, scalar) in scalars.enumerated() {
      if scalar == "," && marks == 0 {
        texts.append(normalized(scalars[start..<index]))
        start = index + 1
        let beside = [index - 1, index + 1].filter(scalars.indices.contains)
        if quote != nil && beside.contains(where: { isHtmxSpace(scalars[$0]) }) {
          trimsAString = true
        }
      } else if scalar == "<" {
        marks += 1
      } else if scalar == "/" && index + 1 < scalars.count && scalars[index + 1] == ">" {
        marks -= 1
      }
      if isEscaped {
        isEscaped = false
      } else if scalar == "\\" {
        isEscaped = true
      } else if let open = quote {
        if scalar == open { quote = nil }
      } else if scalar == "\"" || scalar == "'" {
        quote = scalar
      }
    }
    texts.append(normalized(scalars[start...]))
    self.texts = texts
    self.trimsAString = trimsAString
    endsAtAComma = marks == 0
  }
}

private func normalized(_ piece: ArraySlice<Unicode.Scalar>) -> String {
  var trimmed = piece.drop(while: isHtmxSpace)
  while trimmed.last.map(isHtmxSpace) == true { trimmed.removeLast() }
  if trimmed.count > 2 && trimmed.first == "<" && trimmed.suffix(2).elementsEqual(["/", ">"]) {
    trimmed = trimmed.dropFirst().dropLast(2)
  }
  return String(String.UnicodeScalarView(trimmed))
}

/// `keyword`: htmx's, which `HxSelector` has a case of.
package func hxKeywordSelectorRefusal(_ selector: String, after keyword: String) -> RefusalText? {
  HxSelectorPieces(selector).texts.count > 1
    ? RefusalText(
      "HxSelector.\(code: keyword)", .argument(selector),
      ": htmx splits it at each comma that stands between no \"<\" and \"/>\", one in brackets or quotes too, and reads what follows as a selector of its own, without \(code: keyword): write the whole between them, as .closest(\"<form,fieldset/>\"), or, in a trigger's from:, which takes no \"/\", name the elements by a class"
    )
    : nil
}

/// issueAjaxRequest splits hx-sync at each ":" and takes the first two pieces, one after a "\" too.
package func hxSyncSelectorRefusal(_ selector: String) -> RefusalText? {
  selector.utf8.contains(UInt8(ascii: ":"))
    ? RefusalText(
      "HxSync selector", .quoted(selector),
      ": htmx splits hx-sync at each \":\" and reads what follows the first as the strategy: name the element by an id, a class or an attribute that holds none"
    )
    : nil
}

/// A name in the list of `HxParams.only` or `.not`. `opensOnly`: it is the first of `.only`'s, where htmx reads its own
/// words; `isAlone`: it is the whole list.
package func hxParamRefusal(_ name: String, opensOnly: Bool, isAlone: Bool) -> RefusalText? {
  func misread(_ rest: Wording) -> RefusalText {
    RefusalText("Hx params name", .quoted(name), rest)
  }
  let scalars = name.unicodeScalars
  if scalars.allSatisfy(isHtmxSpace) {
    return misread(
      ": it is empty or whitespace, which names no parameter: leave it out of the list")
  }
  if name.utf8.contains(UInt8(ascii: ",")) {
    return misread(
      ": htmx splits hx-params at each comma: give each parameter as a name of its own, and give one whose name holds a comma another name"
    )
  }
  if scalars.first.map(isHtmxSpace) == true || scalars.last.map(isHtmxSpace) == true {
    return misread(
      ": htmx takes the whitespace off a name's ends, and this one is then another: write it without"
    )
  }
  guard opensOnly, let word = HxParamsWord(name), isAlone || word == .not else { return nil }
  return RefusalText(
    "Hx params .only name", .quoted(name),
    ": htmx reads the list that begins with it as \(word.meaning), or give the parameter another name"
  )
}

/// What htmx reads a whole hx-params as before filterValues reads a list of names.
package enum HxParamsWord {
  case all
  case noParams
  /// getClosestAttributeValue's, for an attribute that is not there.
  case unset
  case not

  package init?(_ written: String) {
    if written.hasBytes(of: "*") {
      self = .all
    } else if written.hasBytes(of: "none") {
      self = .noParams
    } else if written.hasBytes(of: "unset") {
      self = .unset
    } else if written.utf8.starts(with: "not ".utf8) {
      self = .not
    } else {
      return nil
    }
  }

  fileprivate var meaning: Wording {
    switch self {
    case .all: "every parameter: write .all"
    case .noParams: "no parameter: write .noParams"
    case .unset: "no hx-params, which sends every parameter: write .all"
    case .not: "a list of the parameters to leave out: write .not([…])"
    }
  }
}
