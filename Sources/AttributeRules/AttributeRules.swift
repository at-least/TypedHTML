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
      ": an id is one token, not empty and without whitespace; write it as one word such as \"email-field\""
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

/// Decision 67: the same of an attribute no parameter writes, given through `attributes:`.
private func attributeURLRefusal(_ name: String, value: String, element: String?) -> RefusalText? {
  guard urlAttributeNames.contains(name) || urlAttributesOutsideTheIndex.contains(name),
    isScriptURL(value.utf8)
      || name == "ping"
        && value.utf8.split(whereSeparator: isASCIIWhitespace).contains(where: isScriptURL)
  else { return nil }
  return scriptURLRefusal("\(whose(element, "attributes")) give \(name)", value)
}

/// Decision 67: the same of the one name that htmx reads as a URL under `data-` and that `datasetRule` lets pass. `given`
/// begins the refusal.
private func dataURLRefusal(_ name: String, value: String, given: String) -> RefusalText? {
  guard name == replaceURLName, isScriptURL(value.utf8) else { return nil }
  return scriptURLRefusal("\(given) data-\(name), which htmx reads as \(name),", value)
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
package func attributeNameRefusal(_ name: String, element: String?) -> RefusalText? {
  if name.isEmpty || name.unicodeScalars.contains(where: isForbiddenInName) {
    // As a literal writes it: a control character shows nothing.
    let written = name.unicodeScalars.map { $0.escaped(asASCII: true) }.joined()
    return RefusalText(
      "Attribute name \"\(code: written)\": a name holds no space, quote, \"<\", \">\", \"/\", \"=\", control character or noncharacter; write it as the parser reads it"
    )
  }
  guard name.utf8.contains(where: isASCIIUpper) else { return nil }
  let lowered =
    "Attribute name \"\(name)\": the HTML parser lowers a name (and gives SVG's its capitals back): write it as"
  if let element, let row = typedAttributes[element] {
    let meant = nameMeant(by: name, onSVG: row.isSVG)
    return RefusalText(
      Wording(
        code: attributeRule(meant, as: name, element: element) ?? "\(lowered) \"\(meant)\""))
  }
  // No element is known, so no parameter is named: which one writes the attribute, if any, is the element's to say.
  let (html, svg) = (nameMeant(by: name, onSVG: false), nameMeant(by: name, onSVG: true))
  let isRefusedByAnElement = typedAttributes.contains { element, row in
    attributeRule(row.isSVG ? svg : html, as: name, element: element) != nil
  }
  return RefusalText(
    Wording(
      code: "\(lowered) \"\(html)\""
        + (html == svg ? "" : ", or as \"\(svg)\" on an element of SVG's")
        + (isRefusedByAnElement
          ? "; an element that refuses it in lowercase too says what to write there" : "")))
}

/// The attribute a name with a capital stands for, in lowercase: judged is that one, so that no fix leads to a name that
/// is refused in its turn. Beside a name whose capitals alone are wrong, it reads the DOM's properties and the names
/// by which libraries write pages: `className` and `htmlFor`, whose attribute has another name, and `defaultValue`; a name
/// that browsers read with a "-" or a ":" in it, as `httpEquiv` (`http-equiv`) and `xlinkHref`; `ariaLabel`,
/// `dataUserId` and `hxGet`. Another name of SVG's has a "-" before each capital, as `fillRule`, since those written with
/// capitals are in the parser's table. A name none of this fits is taken as the parser reads it.
private func nameMeant(by name: String, onSVG: Bool) -> String {
  let lowercase = lowercased(name)
  let startsWord = { (prefix: String) in
    name.hasPrefix(prefix) && name.utf8.dropFirst(prefix.utf8.count).first.map(isASCIIUpper) == true
  }
  if name == "className" { return "class" }
  if name == "htmlFor" { return "for" }
  if let read = readNamesWithoutMarks[lowercase] { return read }
  if startsWord("default") { return String(lowercase.dropFirst("default".count)) }
  let isHyphenated =
    ["aria", "data", "hx"].contains(where: startsWord) || onSVG && !startsWord("on")
  return isHyphenated ? hyphenated(name) : lowercase
}

/// Each name that browsers read, by its letters and digits alone.
private let readNamesWithoutMarks = Dictionary(
  readAttributeNames.map { name in
    (String(decoding: name.utf8.filter(isASCIIAlphanumeric), as: UTF8.self), name)
  }, uniquingKeysWith: { first, _ in first })

/// `strokeWidth` as `stroke-width`: a "-" before each capital that follows a lowercase letter or a digit.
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

private func lowercased(_ name: String) -> String {
  String(decoding: name.utf8.map(asciiLowercased), as: UTF8.self)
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
      given: "\(whose(element, "attributes")) give")
  {
    return refusal
  }
  return attributeRule(name, as: name, element: element).map { RefusalText(Wording(code: $0)) }
    ?? value.flatMap { attributeURLRefusal(name, value: $0, element: element) }
}

/// `name` is in lowercase, as the HTML parser reads it; `written`, which the refusal quotes, is the name that
/// `nameMeant(by:onSVG:)` read it from.
private func attributeRule(_ name: String, as written: String, element: String?) -> String? {
  let read = element.flatMap { element in
    typedAttributes[element].map { (element: element, row: $0) }
  }
  let who = read.map { "\($0.element)'s attributes" } ?? "an element's attributes"
  if let read {
    let svgName = read.row.own.keys.first { $0 != name && $0.lowercased() == name }
    if let svgName, svgName != written {
      return
        "\(who) give \(written), which the HTML parser reads as SVG's \(svgName): pass it as \(svgName):"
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
    // Decision 49: an element with no hx: is still swapped out of band (hx-swap-oob.html's svg circle), so not
    // every element refuses the name.
    if name == swapOOBName && (read == nil || !takesHx) { return nil }
    guard let read, !takesHx else { return "\(who) give \(written): pass it as hx: Hx(…)" }
    return "\(who) give \(written), but \(read.element) takes no htmx attributes"
  }
  if name == "srcdoc" {
    return
      "\(who) give \(written), a whole document, whose markup and scripts the browser runs: serve the document as a page of its own and give its address, as Iframe(src:)"
  }
  if let rule = evaluatedByHtmx(name, withoutHx: takesHx ? nil : read?.element) {
    return "\(who) give \(written), \(rule)"
  }
  if name.hasPrefix("data-") {
    let part = String(name.dropFirst("data-".count))
    if let rule = datasetRule(part, as: written, given: "\(who) give", element: read?.element) {
      return rule
    }
    return "\(who) give \(written): pass it as dataset: [DataAttribute(name:value:)]"
      + (written == name && dataAttributeNameRefusal(part) == nil
        ? ""
        : ", under a name of lowercase ASCII letters, digits, \"-\", \"_\" or \".\" after data-, which begins with no other data-")
  }
  if name.hasPrefix("hx-on") {
    return
      "\(who) give \(written), an event handler, which runs inline script: \(hxOnFix(name, as: written))"
  }
  // HTML's event handler attributes are `on` and the event's name, never `on` alone.
  if name.utf8.count > 2 && name.hasPrefix("on") && name.utf8.dropFirst(2).allSatisfy(isASCIILower)
  {
    return "\(who) give \(written), an event handler, which runs inline script: "
      + (takesHx ? "use htmx (hx:) or a Script file" : "use a Script file")
  }
  return nil
}

/// `name` is the part after `data-`. A name given twice is the element's refusal alone. Decision 61: a
/// `StaticString`, as `attributeNameRefusal`'s. The value is judged as `attributeRefusal`'s; with no element, it alone is.
package func datasetRefusal(_ name: String, value: String?, element: String?) -> RefusalText? {
  let given = "\(whose(element, "dataset")) gives"
  return element.flatMap { datasetRule(name, as: "data-\(name)", given: given, element: $0) }
    .map { RefusalText(Wording(code: $0)) }
    ?? value.flatMap { dataURLRefusal(name, value: $0, given: given) }
}

/// Asked for a `data-*` name of `attributes:` too, whose fix is `dataset:` only where that takes it. `given` begins the
/// refusal; `element` is nil where it is not read, as `attributeRefusal`'s; `written` is as `attributeRule`'s, and `name`
/// the part after `data-` of what it reads.
private func datasetRule(
  _ name: String, as written: String, given: String, element: String?
) -> String? {
  let read = "\(given) \(written), which htmx reads as \(name)"
  if name.hasPrefix("hx-on") {
    return "\(read), an event handler, which runs inline script: \(hxOnFix(name, as: written))"
  }
  let withoutHx = element.flatMap { takesHx(typedAttributes[$0]) ? nil : $0 }
  if let rule = evaluatedByHtmx(name, withoutHx: withoutHx) {
    return "\(read), \(rule)"
  }
  guard hxAttributeNames.contains(name) else { return nil }
  guard let withoutHx else { return "\(read): pass it as hx: Hx(…)" }
  return name == swapOOBName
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
/// `:`, `-` or `htmx-` as `htmx:` after either separator, so this does. An attribute's name reaches htmx in lowercase, so
/// an event the browser fires is named so (`click`, of `Click`); any other as it is written, as htmx fires
/// `htmx:afterRequest` and a page an event of its own by a name that may have capitals.
private func hxOnFix(_ name: String, as written: String) -> String {
  let lowercase = name.dropFirst("hx-on".count)
  let end = written.suffix(lowercase.count)
  let rest = lowercased(String(end)) == lowercase ? end : lowercase
  let unnamed = "use a Script file, which adds the listener with addEventListener"
  guard let separator = rest.first, separator == ":" || separator == "-" else { return unnamed }
  var event = String(rest.dropFirst())
  if event.first == ":" || event.first == "-" {
    event = "htmx:" + event.dropFirst()
  } else if event.hasPrefix("htmx-") {
    event = "htmx:" + event.dropFirst("htmx-".count)
  }
  if event.isEmpty || event == "htmx:" { return unnamed }
  if eventHandlerNames.contains("on" + lowercased(event)) { event = lowercased(event) }
  return "use a Script file, which adds the listener: addEventListener(\"\(event)\", …)"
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
/// `hx-swap-oob` on an element with no `hx:` (decision 49).
package enum HxAttribute: CaseIterable, Sendable {
  case get, post, put, patch, delete, target, swap, trigger, select, vals, confirm, indicator
  case pushURL, boost, disabledElt, include, params, headers, sync, swapOOB, disinherit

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
    }
  }
}

package let hxAttributeNames: Set<String> = Set(HxAttribute.allCases.map { $0.name.description })

private let swapOOBName = HxAttribute.swapOOB.name.description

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
