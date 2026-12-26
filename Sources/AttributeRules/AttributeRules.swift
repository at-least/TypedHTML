// Shared by TypedHTML's refusals and typedhtml-lint's refusal of a literal, so both say the same words (DESIGN.md
// decisions 13, 28 and 40).

extension String {
  /// Decision 68: byte for byte, in the time of the shorter, where `==` first brings each text to one Unicode form.
  package func hasBytes(of other: String) -> Bool {
    utf8.elementsEqual(other.utf8)
  }
}

private func isOneToken(_ text: String) -> Bool {
  !text.isEmpty && !text.utf8.contains(where: isASCIIWhitespace)
}

/// Decision 10: the refusal of Words that are empty or whitespace, the init's and the lint's for a literal (55).
package func wordsRefusal(_ text: String) -> RefusalText? {
  isBlank(text)
    ? RefusalText(
      "Words", .escaped(text),
      " are empty or whitespace: words name something, so write them, or leave out the parameter or child they stand in"
    )
    : nil
}

/// Decision 57: words say nothing when every scalar is Unicode's White_Space (U+3000, the space a Chinese or Japanese
/// input method types, and U+00A0) or draws nothing (U+200B, U+FEFF, a variation selector). HTML's own whitespace,
/// which an id and a class are judged by, is ASCII's.
package func isBlank(_ text: String) -> Bool {
  text.unicodeScalars.allSatisfy {
    $0.properties.isWhitespace || $0.properties.isDefaultIgnorableCodePoint
  }
}

package func idRefusal(_ value: String) -> RefusalText? {
  isOneToken(value)
    ? nil
    : RefusalText(
      "ID", .quoted(value),
      ": an id is one token, not empty and without whitespace; write it as one word such as \"email-field\"; an id made of a row's key is (\"row-\" as ID).extended(byKey: key)"
    )
}

package func classRefusal(_ name: String) -> RefusalText? {
  isOneToken(name)
    ? nil
    : RefusalText(
      "Class", .quoted(name),
      ": a Class is one class name; write each as its own value, as in [\"card\", \"wide\"]")
}

/// Decision 19: RFC 5646's well-formed syntax, not its registry; `x` and `i` begin a private-use or grandfathered tag,
/// so a subtag follows them.
package func languageTagRefusal(_ value: String) -> RefusalText? {
  let subtags = value.utf8.split(separator: 0x2D, omittingEmptySubsequences: false)
  let first = subtags[0]
  let valid =
    subtags.allSatisfy { (1...8).contains($0.count) && $0.allSatisfy(isASCIIAlphanumeric) }
    && first.allSatisfy(isASCIILetter)
    && (first.count >= 2
      || subtags.count >= 2
        && ["x", "i", "X", "I"].contains(String(decoding: first, as: UTF8.self)))
  return valid
    ? nil
    : RefusalText(
      "LanguageTag", .quoted(value),
      #": a language tag is BCP 47's: subtags of 1 to 8 ASCII letters or digits joined by "-", the first of letters, such as "en" or "zh-Hant-TW""#
    )
}

/// Decision 43; form-control-infrastructure.html refuses `isindex`.
package func formNameRefusal(_ value: String) -> RefusalText? {
  !value.isEmpty && !value.hasBytes(of: "isindex")
    ? nil
    : RefusalText(
      "FormName", .escaped(value),
      ": a form control's name is not empty and not isindex; write the name its form submits, such as \"email\""
    )
}

/// Decision 67.
package func urlRefusal(_ value: String) -> RefusalText? {
  isScriptURL(value.utf8)
    ? RefusalText(
      "URLValue", .escaped(value),
      ": a browser runs a javascript: address as script in the page: judge an address from data before making it a URLValue, letting pass the schemes the page means (https:, http:, mailto:), and write its text without a link otherwise; what a click runs goes in a Script file"
    ) : nil
}

/// Decision 67: the same of an attribute no parameter writes, given through `attributes:`. `given` begins the refusal.
private func attributeURLRefusal(_ name: String, value: String, given: String) -> RefusalText? {
  let isURL = urlAttributeNames.contains(name) || urlAttributesOutsideTheIndex.contains(name)
  return isURL && holdsScriptURL(value, under: name) ? scriptURLRefusal(given, value) : nil
}

/// A `ping` is a list of URLs.
private func holdsScriptURL(_ value: String, under name: String) -> Bool {
  isScriptURL(value.utf8)
    || name == "ping"
      && value.utf8.split(whereSeparator: isASCIIWhitespace).contains(where: isScriptURL)
}

/// Decision 67: the same of the one name that htmx reads as a URL under `data-` and that `datasetRule` lets pass.
private func dataURLRefusal(_ name: String, value: String, given: String) -> RefusalText? {
  guard name == replaceURLName, isScriptURL(value.utf8) else { return nil }
  return scriptURLRefusal("\(given), which htmx reads as \(name),", value)
}

private func whose(_ element: String?, _ list: String) -> String {
  element.map { "\($0)'s \(list)" } ?? "an element's \(list)"
}

private func scriptURLRefusal(_ given: String, _ value: String) -> RefusalText {
  RefusalText(
    "\(code: given)", .escaped(value),
    ": a browser runs a javascript: address as script in the page: judge an address from data before giving it to the attribute, letting pass the schemes the page means (https:, http:, mailto:), and leave the attribute out otherwise; what a click runs goes in a Script file"
  )
}

private let replaceURLName = "hx-replace-url"

/// SVG's, which the parser reads from HTML too (parsing.html, adjust foreign attributes), and htmx's beside
/// `hx-push-url`.
private let urlAttributesOutsideTheIndex: Set<String> = ["xlink:href", replaceURLName]

/// Those whose value `Hx` takes as a `URLValue`, which refuses the same.
private let urlAttributesOfHx = Set(
  [HxAttribute.get, .post, .put, .patch, .delete, .pushURL].map { $0.name.description })

/// Whether the URL standard's basic URL parser reads the scheme `javascript`: it takes off the C0 controls and spaces
/// before the text and each tab and line end in it, and lowers a scheme's letters.
private func isScriptURL(_ url: some Sequence<UInt8>) -> Bool {
  var scheme = "javascript:".utf8[...]
  for byte in url.drop(while: { $0 <= 0x20 }) where ![0x09, 0x0A, 0x0D].contains(byte) {
    guard asciiLowercased(byte) == scheme.first else { return false }
    scheme = scheme.dropFirst()
    if scheme.isEmpty { return true }
  }
  return false
}

/// Decision 61: an attribute's name is a `StaticString`, written in the code, never a page's data, so its refusal
/// names it in the rule (`code:`) and holds no value. `element` is as `attributeRefusal`'s.
///
/// Decision 28: a name with a capital is judged as the attribute it stands for, with its value (nil where none is given or
/// read), so that no fix leads to a name or a value that is refused in its turn.
package func attributeNameRefusal(
  _ name: String, value: String?, element: String?
) -> RefusalText? {
  if name.isEmpty || name.unicodeScalars.contains(where: isForbiddenInName) {
    // As a literal writes it: a control character shows nothing.
    let written = name.unicodeScalars.map { $0.escaped(asASCII: true) }.joined()
    return RefusalText(
      "Attribute name \"\(code: written)\": a name holds no space, quote, \"<\", \">\", \"/\", \"=\", control character or noncharacter; write it as the parser reads it"
    )
  }
  guard name.utf8.contains(where: isASCIIUpper) else { return nil }
  let element = element.flatMap { typedAttributes[$0] == nil ? nil : $0 }
  let refusal = { (text: String) in RefusalText(Wording(code: text)) }
  let parser =
    "Attribute name \"\(name)\": the HTML parser lowers a name (and gives SVG's its capitals back)"
  switch nameMeant(by: name, element: element) {
  case .attribute(let meant):
    let rule =
      element != nil || isRefusedAlikeByEveryElement(meant)
      ? attributeRule(meant, as: name, element: element) : nil
    // No element is known, so no parameter is named: which one writes the attribute, if any, is the element's to say.
    let text =
      rule
      ?? "\(parser): write it as \"\(meant)\""
      + (element == nil && isRefusedByAnElement(meant)
        ? "; an element that refuses it in lowercase too says what to write there" : "")
    if let value, isRefusedForItsValue(meant, value, element: element) {
      return scriptURLRefusal("\(text); the value is refused too,", value)
    }
    return refusal(text)
  case .anyOf(let family):
    return attributeRule(family, as: name, element: element).map(refusal)
  case .content(let fix):
    return refusal(
      "\(whose(element, "attributes")) give \(name), which is no attribute but a property of the DOM: \(fix)"
    )
  case .unknown(let lowercase, let isAPropertyElsewhere):
    if let element, let rule = attributeRule(lowercase, as: name, element: element) {
      return refusal(rule)
    }
    let isSVGs = element.map { typedAttributes[$0]?.isSVG == true } ?? true
    return refusal(
      "\(parser) and reads this one as \"\(lowercase)\", which TypedHTML knows as no attribute's: look its spelling up, and write it so only where that is the name, as of one that a script of the page reads"
        + (isSVGs
          ? "; a name of SVG's in two words has a spelling of its own, with a \"-\" as stroke-width or in one word as pathlength"
          : "")
        + (element == nil && (isAPropertyElsewhere || isRefusedByAnElement(lowercase))
          ? "; an element that has another way to write it says so" : ""))
  }
}

private func isRefusedByAnElement(_ name: String) -> Bool {
  typedAttributes.keys.contains { attributeRule(name, as: name, element: $0) != nil }
}

/// Whether a name gets one answer with no element read: where each element gives that very one, and for a `data-*`, which
/// each refuses, in the words the lowercase name has (an element without `hx:` says that of one htmx reads). Of the other
/// names elements differ: a `Col` takes no `aria:` and no `hx:`, and an event handler is told of `hx:` where that is
/// taken.
private func isRefusedAlikeByEveryElement(_ name: String) -> Bool {
  name.hasPrefix("data-") || typedByEveryElement[name] != nil
    || ["srcdoc", "hx-request"].contains(name)
}

/// Whether the attribute, or the parameter that writes it, refuses the value: put right, a name with a capital would be
/// refused again for it. Not on an element that takes no such attribute, which has no value to put right.
private func isRefusedForItsValue(_ name: String, _ value: String, element: String?) -> Bool {
  let htmxs = name.hasPrefix("data-hx-") ? String(name.dropFirst("data-".count)) : name
  if let element, !takesHx(typedAttributes[element]), hxAttributeNames.contains(htmxs) {
    return false
  }
  let isURL =
    urlAttributeNames.contains(name) || urlAttributesOutsideTheIndex.contains(htmxs)
    || urlAttributesOfHx.contains(htmxs)
  return isURL && holdsScriptURL(value, under: name)
}

/// What a name with a capital stands for.
private enum NameMeant {
  /// The attribute of this name, in lowercase.
  case attribute(String)
  /// A name of a family, a `data-*` or an `hx-on*`, that no `attributes:` takes and whose rest is not read as one to
  /// write.
  case anyOf(String)
  /// What an element writes otherwise than by an attribute, with its fix.
  case content(String)
  /// None that is known: the name as the parser reads it, and whether it is a property that some element has.
  case unknown(String, isAPropertyElsewhere: Bool)
}

/// The name is looked up by its `attributeNameKey` among the names known, so that no fix is a name put together by a rule:
/// SVG has `stroke-linecap` for two words, `pathlength` for two others, and `aria-labelledby` has a "-" where no capital
/// of `ariaLabelledBy` is. Beside those it knows the properties of the DOM whose attribute has another name, `className`,
/// `htmlFor` and those that begin with `default`, which are of the elements that have them alone.
private func nameMeant(by name: String, element: String?) -> NameMeant {
  let lowercase = lowercased(name)
  let key = attributeNameKey(name)
  if key == "classname" { return .attribute("class") }
  if key == "htmlfor" { return .attribute("for") }
  if let known = knownAttributeNames[key] { return .attribute(known) }
  let event = eventHandled(by: name).map(lowercased)
  if lowercase.hasPrefix("hx-on") { return .anyOf(lowercase) }
  if let event, key.hasPrefix("hxon") { return .anyOf("hx-on:" + event) }
  if key.hasPrefix("data"), lowercase.hasPrefix("data-") || startsWord("data", in: name) {
    let part = String(key.dropFirst("data".count))
    if let known = knownAttributeNames[part], known.hasPrefix("hx-") {
      return .attribute("data-" + known)
    }
    if lowercase.hasPrefix("data-hx-on") { return .anyOf(lowercase) }
    if let event { return .anyOf("data-hx-on:" + event) }
    return lowercase.hasPrefix("data-") ? .attribute(lowercase) : .anyOf("data-")
  }
  let owners = defaultProperties[key] ?? [:]
  return element.flatMap { owners[$0] }
    ?? .unknown(lowercase, isAPropertyElsewhere: !owners.isEmpty)
}

/// By a property's `attributeNameKey`, what it writes on each element that has it. An element whose content the property
/// is has no such attribute.
private let defaultProperties: [String: [String: NameMeant]] = [
  "defaultvalue": [
    "Input": .attribute("value"),
    "Textarea": .content("pass its text as text:"),
    "Output": .content("pass its content as children:"),
    "Select": .content("the option chosen first is its Option(selected: true)"),
  ],
  "defaultchecked": ["Input": .attribute("checked")],
  "defaultselected": ["Option": .attribute("selected")],
  "defaultmuted": ["Audio": .attribute("muted"), "Video": .attribute("muted")],
]

private func startsWord(_ word: String, in name: String) -> Bool {
  name.hasPrefix(word) && name.utf8.dropFirst(word.utf8.count).first.map(isASCIIUpper) == true
}

/// An event of htmx's as the kebab-case name it fires it under too, `afterSwap` as `after-swap`: a "-" before each capital
/// that follows a lowercase letter or a digit.
private func hyphenated(_ name: String) -> String {
  var written: [UInt8] = []
  var previous: UInt8 = 0
  for byte in name.utf8 {
    if isASCIIUpper(byte) && (isASCIILower(previous) || isASCIIDigit(previous)) {
      written.append(UInt8(ascii: "-"))
    }
    written.append(asciiLowercased(byte))
    previous = byte
  }
  return String(decoding: written, as: UTF8.self)
}

/// What a name is looked up by among the names known (28): the name without its "-" and ":" and with no capital, so that
/// `strokeWidth`, `Stroke-Width` and `stroke-width` are one. The generator stops where two names known have one key.
package func attributeNameKey(_ name: String) -> String {
  String(
    decoding: name.utf8.filter { $0 != UInt8(ascii: "-") && $0 != UInt8(ascii: ":") }
      .map(asciiLowercased), as: UTF8.self)
}

private func lowercased(_ name: String) -> String {
  String(decoding: name.utf8.map(asciiLowercased), as: UTF8.self)
}

/// Whether a name with a capital, `HX-Swap-Oob` or `hxSwapOob`, stands for `hx-swap-oob`, under `data-` too, as decision 28
/// looks one up.
package func standsForSwapOOB(_ name: String) -> Bool {
  let key = attributeNameKey(name)
  return name.utf8.contains(where: isASCIIUpper) && ["hxswapoob", "datahxswapoob"].contains(key)
}

/// Decision 61: a `StaticString`, as `attributeNameRefusal`'s.
package func dataAttributeNameRefusal(_ name: String) -> RefusalText? {
  let taken =
    !name.isEmpty && !name.hasPrefix("data-")
    && name.utf8.allSatisfy {
      isASCIILower($0) || isASCIIDigit($0) || $0 == 0x2D || $0 == 0x5F || $0 == 0x2E
    }
  return taken
    ? nil
    : RefusalText(
      "DataAttribute name \"\(code: name)\": give the part after data-, in lowercase ASCII letters, digits, \"-\", \"_\" or \".\""
    )
}

/// A name given twice is the element's refusal alone, as only it sees the list. `element` is a type name; with none, or one with
/// no row (a site's own part), only what every element refuses. Decision 61: `name` is a `StaticString`, as
/// `attributeNameRefusal`'s. One refusal of an attribute: its value, nil where none is given or read, is judged only under a
/// name that is taken, or that `dataset:` takes and refuses with this value.
package func attributeRefusal(_ name: String, value: String?, element: String?) -> RefusalText? {
  if let value, name.hasPrefix("data-"),
    let refusal = dataURLRefusal(
      String(name.dropFirst("data-".count)), value: value,
      given: "\(whose(element, "attributes")) give \(name)")
  {
    return refusal
  }
  return attributeRule(name, as: name, element: element).map { RefusalText(Wording(code: $0)) }
    ?? value.flatMap {
      attributeURLRefusal(name, value: $0, given: "\(whose(element, "attributes")) give \(name)")
    }
}

/// `name` is in lowercase, as the HTML parser reads it; `written`, which the refusal quotes, is the name that
/// `nameMeant(by:element:)` read it from.
private func attributeRule(_ name: String, as written: String, element: String?) -> String? {
  let read = element.flatMap { element in
    typedAttributes[element].map { (element: element, row: $0) }
  }
  let who = read.map { "\($0.element)'s attributes" } ?? "an element's attributes"
  // `srcDoc` is srcdoc to the parser; `src-Doc` is src-doc, which is nothing to a browser.
  let isRead = lowercased(written) == name
  let what = "\(who) give \(written)" + (isRead ? "" : ", which stands for \(name)")
  if let read {
    let svgName = read.row.own.keys.first { $0 != name && $0.lowercased() == name }
    if let svgName, svgName != written {
      let reads = isRead ? "the HTML parser reads as" : "stands for"
      return "\(who) give \(written), which \(reads) SVG's \(svgName): pass it as \(svgName):"
    }
    if let fix = read.row.own[svgName ?? name] ?? read.row.globals[name] {
      return "\(who) give \(written), which TypedHTML decides for \(read.element): \(fix)"
    }
  } else if let fix = typedByEveryElement[name] {
    return "\(who) give \(written), which TypedHTML decides for every element: \(fix)"
  }
  if name.hasPrefix("aria-") || name == "role" {
    return read?.row.ariaRefusal.map { "\(who) give \(written), but \($0)" }
      ?? "\(who) give \(written): pass it as \(name == "role" ? "role:" : "aria: ARIA(…)")"
  }
  let takesHx = takesHx(read?.row)
  if hxAttributeNames.contains(name) {
    // An element with no hx: takes these, so not every element refuses the name.
    if namesTakenWithoutHx.contains(name) && (read == nil || !takesHx) { return nil }
    guard let read, !takesHx else { return "\(who) give \(written): pass it as hx: Hx(…)" }
    return "\(who) give \(written), but \(read.element) takes no htmx attributes"
  }
  if name == "srcdoc" {
    return
      "\(what), a whole document, whose markup and scripts the browser runs: serve the document as a page of its own and give its address, as Iframe(src:)"
  }
  if let rule = evaluatedByHtmx(name, withoutHx: takesHx ? nil : read?.element) {
    return "\(what), \(rule)"
  }
  if name.hasPrefix("data-") {
    let part = String(name.dropFirst("data-".count))
    if let rule = datasetRule(part, as: written, given: what, element: read?.element) {
      return rule
    }
    let isTaken = dataAttributeNameRefusal(part) == nil
    if written != name, isTaken, knownAttributeNames[attributeNameKey(part)] == part {
      return
        "\(who) give \(written): pass it as dataset: [DataAttribute(name: \"\(part)\", value: …)]"
    }
    return "\(who) give \(written): pass it as dataset: [DataAttribute(name:value:)]"
      + (written == name && isTaken
        ? ""
        : ", under a name of lowercase ASCII letters, digits, \"-\", \"_\" or \".\" after data-, which begins with no other data-")
  }
  if name.hasPrefix("hx-on") {
    return "\(what), an event handler, which runs inline script: \(hxOnFix(written))"
  }
  // HTML's event handler attributes are `on` and the event's name, never `on` alone.
  if name.utf8.count > 2 && name.hasPrefix("on") && name.utf8.dropFirst(2).allSatisfy(isASCIILower)
  {
    return "\(what), an event handler, which runs inline script: "
      + (takesHx ? "use htmx (hx:) or a Script file" : "use a Script file")
  }
  return nil
}

/// `name` is the part after `data-`. A name given twice is the element's refusal alone. Decision 61: a
/// `StaticString`, as `attributeNameRefusal`'s. The value is judged as `attributeRefusal`'s; with no element, it alone is.
package func datasetRefusal(_ name: String, value: String?, element: String?) -> RefusalText? {
  let given = "\(whose(element, "dataset")) gives"
  return element.flatMap {
    datasetRule(name, as: "data-\(name)", given: "\(given) data-\(name)", element: $0)
  }
  .map { RefusalText(Wording(code: $0)) }
    ?? value.flatMap { dataURLRefusal(name, value: $0, given: "\(given) data-\(name)") }
}

/// Asked for a `data-*` name of `attributes:` too, whose fix is `dataset:` only where that takes it. `given` begins the
/// refusal, with the name; `element` is nil where it is not read, as `attributeRefusal`'s; `written` is as `attributeRule`'s, and `name`
/// the part after `data-` of what it reads.
private func datasetRule(
  _ name: String, as written: String, given: String, element: String?
) -> String? {
  let read = "\(given), which htmx reads as \(name)"
  if name.hasPrefix("hx-on") {
    return "\(read), an event handler, which runs inline script: \(hxOnFix(written))"
  }
  let withoutHx = element.flatMap { takesHx(typedAttributes[$0]) ? nil : $0 }
  if let rule = evaluatedByHtmx(name, withoutHx: withoutHx) {
    return "\(read), \(rule)"
  }
  guard hxAttributeNames.contains(name) else { return nil }
  guard let withoutHx else { return "\(read): pass it as hx: Hx(…)" }
  return namesTakenWithoutHx.contains(name)
    ? "\(read): pass it as attributes: [Attribute(name: \"\(name)\", value: …)]"
    : "\(read), but \(withoutHx) takes no htmx attributes"
}

/// Why an attribute whose value htmx 2.0.11 evaluates as JavaScript is refused, with what to write instead, but for those
/// `Hx` writes (hx-vals and hx-headers, as JSON, and hx-trigger) and `hx-on*`, which have refusals of their own: it reads
/// no other. `withoutHx`: the element, when it takes no `hx:`.
private func evaluatedByHtmx(_ name: String, withoutHx: String?) -> String? {
  switch name {
  case "hx-vars":
    withoutHx.map { "but \($0) takes no htmx attributes" }
      ?? "which htmx evaluates as script: pass it as hx: Hx(vals: …), or a value computed in the browser from a Script file, which listens for htmx:configRequest and sets event.detail.parameters"
  case "hx-request":
    "which htmx evaluates as script where it begins with \"js:\" or \"javascript:\": use a Script file, which listens for htmx:configRequest and sets event.detail.timeout, .withCredentials or .headers"
  default: nil
  }
}

/// The listener a Script file adds in place of `hx-on*` (hx-on.html: the event follows `:` or `-`, `htmx:` shortened
/// to a second `:` or `-`; htmx fires each of its events under the kebab-case name too). htmx 2.0.11 reads a leading
/// `:`, `-` or `htmx-` as `htmx:` after either separator, so this does. An event is looked up as an attribute's name is,
/// among those of the HTML index and of htmx's reference. One of neither that is written in lowercase is named as it is
/// written; with a capital it may be a browser's own, whose name mostly has none, or one the page fires by that very name,
/// so neither is named as the listener's.
private func hxOnFix(_ written: String) -> String {
  let unnamed = "use a Script file, which adds the listener with addEventListener"
  let listener = { (event: String) in
    "use a Script file, which adds the listener: addEventListener(\"\(event)\", …)"
  }
  guard let given = eventHandled(by: written) else { return unnamed }
  guard let event = eventOfHtmx(given) else {
    if let known = browserEventNames[attributeNameKey(given)] { return listener(known) }
    return given.utf8.contains(where: isASCIIUpper)
      ? "\(unnamed), by the event's own name: most of a browser's are in lowercase, where this one would be \"\(lowercased(given))\", a few are not, as webkitTransitionEnd, and one that the page fires itself keeps its name"
      : listener(given)
  }
  if event.isEmpty { return unnamed }
  if let known = htmxEventNames[attributeNameKey(event)] {
    return listener("htmx:" + (event == hyphenated(known) ? event : known))
  }
  return event.utf8.contains(where: isASCIIUpper)
    ? "\(unnamed), by the name that htmx or its extension gives the event: \"htmx:\(event)\" is none of those in htmx's reference"
    : listener("htmx:" + event)
}

/// What follows `hx-on:`, `hx-on-` or `hxOn` in a name, under `data-` too; nil where nothing does or htmx reads no event.
private func eventHandled(by written: String) -> String? {
  var rest = written.utf8[...]
  let key = attributeNameKey(written)
  for letter in (key.hasPrefix("data") ? "datahxon" : "hxon").utf8 {
    rest = rest.drop { $0 == UInt8(ascii: "-") || $0 == UInt8(ascii: ":") }
    guard rest.first.map(asciiLowercased) == letter else { return nil }
    rest = rest.dropFirst()
  }
  guard let first = rest.first else { return nil }
  if first == UInt8(ascii: "-") || first == UInt8(ascii: ":") {
    rest = rest.dropFirst()
  } else if !isASCIIUpper(first) {
    return nil
  }
  return rest.isEmpty ? nil : String(decoding: rest, as: UTF8.self)
}

/// The event without its `htmx:`, in each way `hx-on` and `hxOn` write that; nil for an event that is not htmx's.
private func eventOfHtmx(_ event: String) -> String? {
  if event.hasPrefix(":") || event.hasPrefix("-") { return String(event.dropFirst()) }
  let lowercase = lowercased(event)
  if lowercase.hasPrefix("htmx:") || lowercase.hasPrefix("htmx-") {
    return String(event.dropFirst("htmx:".count))
  }
  return startsWord("Htmx", in: event) ? String(event.dropFirst("Htmx".count)) : nil
}

/// An element not read is taken to take `hx:`, as most do.
private func takesHx(_ row: TypedAttributes?) -> Bool {
  row?.takesHx ?? true
}

/// `ariaRefusal`: nil when it takes `aria:`, else why it takes no role or aria-*.
struct TypedAttributes: Sendable {
  let own: [String: String]
  let globals: [String: String]
  let ariaRefusal: String?
  let takesHx: Bool

  /// `xmlns` is a row of the table of SVG's shared attributes alone.
  var isSVG: Bool { globals["xmlns"] != nil }
}

private let typedByEveryElement: [String: String] = {
  let names =
    typedAttributes.values.map { Set($0.own.keys).union($0.globals.keys) }
    .reduce(nil as Set<String>?) { $0?.intersection($1) ?? $1 } ?? []
  return htmlTypedGlobals.filter { names.contains($0.key) }
}()

/// The attributes `Hx` writes (decision 27), which `attributes:` and `dataset:` refuse; `attributes:` takes
/// `namesTakenWithoutHx` on an element with no `hx:`.
package enum HxAttribute: CaseIterable, Sendable {
  case get, post, put, patch, delete, target, swap, trigger, select, vals, confirm, indicator
  case pushURL, boost, disabledElt, include, params, headers, sync, swapOOB, disinherit, preserve

  package var name: StaticString {
    switch self {
    case .get: "hx-get"
    case .post: "hx-post"
    case .put: "hx-put"
    case .patch: "hx-patch"
    case .delete: "hx-delete"
    case .target: "hx-target"
    case .swap: "hx-swap"
    case .trigger: "hx-trigger"
    case .select: "hx-select"
    case .vals: "hx-vals"
    case .confirm: "hx-confirm"
    case .indicator: "hx-indicator"
    case .pushURL: "hx-push-url"
    case .boost: "hx-boost"
    case .disabledElt: "hx-disabled-elt"
    case .include: "hx-include"
    case .params: "hx-params"
    case .headers: "hx-headers"
    case .sync: "hx-sync"
    case .swapOOB: "hx-swap-oob"
    case .disinherit: "hx-disinherit"
    case .preserve: "hx-preserve"
    }
  }
}

package let hxAttributeNames: Set<String> = Set(HxAttribute.allCases.map { $0.name.description })

/// What htmx reads on an element with no `hx:` too: an SVG shape is swapped out of band (decision 49), and is kept across
/// a swap, as is what a page's head holds by htmx's head-support extension (decision 69).
private let namesTakenWithoutHx = Set(
  [HxAttribute.swapOOB, .preserve].map { $0.name.description })

/// syntax.html's attribute names, which hold no control, space, quote, ">", "/", "=" or noncharacter; and `<`, which
/// the syntax takes and no name needs.
private func isForbiddenInName(_ scalar: Unicode.Scalar) -> Bool {
  [" ", "\"", "'", ">", "/", "=", "<"].contains(scalar)
    || scalar.properties.generalCategory == .control
    || scalar.properties.isNoncharacterCodePoint
}

/// infra's ASCII whitespace.
package func isASCIIWhitespace(_ byte: UInt8) -> Bool {
  byte == 0x20 || byte == 0x09 || byte == 0x0A || byte == 0x0C || byte == 0x0D
}

func isASCIIUpper(_ byte: UInt8) -> Bool {
  byte >= 0x41 && byte <= 0x5A
}

func isASCIILower(_ byte: UInt8) -> Bool {
  byte >= 0x61 && byte <= 0x7A
}

package func isASCIILetter(_ byte: UInt8) -> Bool {
  isASCIIUpper(byte) || isASCIILower(byte)
}

package func isASCIIDigit(_ byte: UInt8) -> Bool {
  byte >= 0x30 && byte <= 0x39
}

/// nil for a byte that is no ASCII hex digit: an integer's `init(_:radix:)` reads a sign too, which no reference or
/// percent-encoded byte holds.
package func hexDigitValue(_ byte: UInt8) -> UInt8? {
  switch asciiLowercased(byte) {
  case let digit where isASCIIDigit(digit): digit - 0x30
  case let letter where letter >= 0x61 && letter <= 0x66: letter - 0x61 + 10
  default: nil
  }
}

package func isASCIIAlphanumeric(_ byte: UInt8) -> Bool {
  isASCIILetter(byte) || isASCIIDigit(byte)
}

package func asciiLowercased(_ byte: UInt8) -> UInt8 {
  isASCIIUpper(byte) ? byte + 0x20 : byte
}
