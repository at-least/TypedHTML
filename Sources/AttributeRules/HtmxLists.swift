// How htmx 2.0.11 splits the values it takes several things from, and the words it reads before it takes a value as it
// is given (DESIGN.md decision 27): getClosestAttributeValue, issueAjaxRequest and filterValues of its dist/htmx.js. By
// scalar, as it reads UTF-16 units.

/// What htmx reads as an attribute that is not there, for each that is inherited.
package let unsetWord = "unset"

/// The words of an hx-confirm that are not blank.
package func hxQuestionRefusal(_ text: String) -> RefusalText? {
  text.hasBytes(of: unsetWord)
    ? RefusalText(
      "Words", .quoted(text),
      " ask nothing, as htmx reads them as no question and sends the request: ask in other words, or, to ask nothing under an ancestor that asks, leave the question out and put this element alone in one whose Hx has disinherit: .only([.confirm])"
    )
    : nil
}

/// The address of an `HxPushURL.url`, which htmx compares with its words before it takes it as relative to the page's.
package func hxPushURLRefusal(_ value: String) -> RefusalText? {
  if value.isEmpty {
    return RefusalText(
      "HxPushURL.url", .argument(value),
      ": htmx reads it as no hx-push-url, and pushes an ancestor's or the request's address: give the address, or write .false to push none"
    )
  }
  return ["true", "false", unsetWord].contains { value.hasBytes(of: $0) }
    ? RefusalText(
      "HxPushURL.url", .argument(value),
      ": htmx reads it as a word of its own, not as an address: write it after \"./\"")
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
private enum HxParamsWord {
  case all
  case noParams
  /// getClosestAttributeValue's, for an attribute that is not there.
  case unset
  case not

  init?(_ written: String) {
    if written.hasBytes(of: "*") {
      self = .all
    } else if written.hasBytes(of: "none") {
      self = .noParams
    } else if written.hasBytes(of: unsetWord) {
      self = .unset
    } else if written.utf8.starts(with: "not ".utf8) {
      self = .not
    } else {
      return nil
    }
  }

  var meaning: Wording {
    switch self {
    case .all: "every parameter: write .all"
    case .noParams: "no parameter: write .noParams"
    case .unset: "no hx-params, which sends every parameter: write .all"
    case .not: "a list of the parameters to leave out: write .not([…])"
    }
  }
}
