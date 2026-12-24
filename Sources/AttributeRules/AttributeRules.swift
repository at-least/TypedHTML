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
/// names it in the rule (`code:`) and holds no value.
package func attributeNameRefusal(_ name: String) -> RefusalText? {
  if name.isEmpty || name.unicodeScalars.contains(where: isForbiddenInName) {
    // As a literal writes it: a control character shows nothing.
    let written = name.unicodeScalars.map { $0.escaped(asASCII: true) }.joined()
    return RefusalText(
      "Attribute name \"\(code: written)\": a name holds no space, quote, \"<\", \">\", \"/\", \"=\", control character or noncharacter; write it as the parser reads it"
    )
  }
  return name.utf8.contains(where: isASCIIUpper) ? capitalRefusal(name) : nil
}

/// The refusal of a name with a capital: where the attribute it stands for is refused as well, that refusal, of the name
/// as it is written, so no fix leads to a name that is refused in its turn. The init of an `Attribute` knows no element,
/// so one that some elements type is told with each fix and the elements it is for.
private func capitalRefusal(_ name: String) -> RefusalText {
  let meant = nameMeant(by: name)
  if let rule = attributeRule(meant, as: name, element: nil) {
    return RefusalText(Wording(code: rule))
  }
  let decided = elementsDeciding(meant)
  guard !decided.isEmpty else {
    return RefusalText(
      "Attribute name \"\(code: name)\": the HTML parser lowers a name (and gives SVG's its capitals back): write it as \"\(code: meant)\""
    )
  }
  return RefusalText(
    "Attribute name \"\(code: name)\": TypedHTML decides it for some elements: \(code: decided); on any other, write it as \"\(code: meant)\""
  )
}

/// The names of the DOM's properties that are not their attribute's in other letters, `httpEquiv` apart, which is a
/// parameter's too. In lowercase each is a name that no browser reads.
private let attributesOfProperties = [
  "acceptCharset": "accept-charset", "className": "class", "htmlFor": "for",
]

/// The attribute a name with a capital stands for: a property's of the DOM, a parameter's (`strokeWidth`,
/// `stroke-width`), else the name in lowercase, as the HTML parser reads it.
private func nameMeant(by name: String) -> String {
  if let attribute = attributesOfProperties[name] { return attribute }
  let fix = "pass it as \(name):"
  for row in typedAttributes.values {
    if let typed = (row.own.first { $0.value == fix } ?? row.globals.first { $0.value == fix }) {
      return lowercased(typed.key)
    }
  }
  return lowercased(name)
}

private func lowercased(_ name: String) -> String {
  String(decoding: name.utf8.map(asciiLowercased), as: UTF8.self)
}

/// `on Img, pass it as srcset:; on MediaSource, only ImageSource takes it, …`: each fix of a name that some elements
/// refuse, with those elements; empty where none does.
private func elementsDeciding(_ name: String) -> String {
  if name == swapOOBName { return "on an element that takes hx:, pass it as hx: Hx(…)" }
  var elements: [String: [String]] = [:]
  for (element, row) in typedAttributes {
    let own = row.own.first { lowercased($0.key) == name }?.value
    if let fix = own ?? row.globals[name] { elements[fix, default: []].append(element) }
  }
  // The fix of a global attribute is that of nearly every element, whose names would fill a page.
  let common = htmlTypedGlobals[name].flatMap { elements.removeValue(forKey: $0) == nil ? nil : $0 }
  var clauses = elements.map { fix, elements in "on \(listed(elements.sorted())), \(fix)" }.sorted()
  if let common {
    clauses.append("on every \(clauses.isEmpty ? "" : "other ")HTML element, \(common)")
  }
  return clauses.joined(separator: "; ")
}

private func listed(_ names: [String]) -> String {
  guard let last = names.last, names.count > 1 else { return names.joined() }
  return names.dropLast().joined(separator: ", ") + " or " + last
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

/// `name` is in lowercase, as the HTML parser reads it; `written`, which the refusal quotes, may have capitals, and may
/// be the name that `nameMeant(by:)` read.
private func attributeRule(_ name: String, as written: String, element: String?) -> String? {
  let read = element.flatMap { element in
    typedAttributes[element].map { (element: element, row: $0) }
  }
  let who = read.map { "\($0.element)'s attributes" } ?? "an element's attributes"
  if let read {
    if let svgName = read.row.own.keys.first(where: { $0 != name && $0.lowercased() == name }) {
      return
        "\(who) give \(written), which the HTML parser reads as SVG's \(svgName): pass it as \(svgName):"
    }
    if let fix = read.row.own[name] ?? read.row.globals[name] {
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
    let part = String(written.dropFirst("data-".count))
    if let rule = datasetRule(
      lowercased(part), as: part, given: "\(who) give", element: read?.element)
    {
      return rule
    }
    return "\(who) give \(written): pass it as dataset: [DataAttribute(name:value:)]"
      + (dataAttributeNameRefusal(part) == nil
        ? ""
        : ", under a name of lowercase ASCII letters, digits, \"-\", \"_\" or \".\" after data-, which begins with no other data-")
  }
  if name.hasPrefix("hx-on") {
    return "\(who) give \(written), an event handler, which runs inline script: \(hxOnFix(written))"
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
  return element.flatMap { datasetRule(name, as: name, given: given, element: $0) }
    .map { RefusalText(Wording(code: $0)) }
    ?? value.flatMap { dataURLRefusal(name, value: $0, given: given) }
}

/// Asked for a `data-*` name of `attributes:` too, whose fix is `dataset:` only where that takes it. `given` begins the
/// refusal; `element` is nil where it is not read, as `attributeRefusal`'s; `written` is as `attributeRule`'s.
private func datasetRule(
  _ name: String, as written: String, given: String, element: String?
) -> String? {
  let read = "\(given) data-\(written), which htmx reads as \(name)"
  if name.hasPrefix("hx-on") {
    return "\(read), an event handler, which runs inline script: \(hxOnFix(written))"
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
/// `:`, `-` or `htmx-` as `htmx:` after either separator, so this does.
private func hxOnFix(_ name: String) -> String {
  let rest = name.dropFirst("hx-on".count)
  let unnamed = "use a Script file, which adds the listener with addEventListener"
  guard let separator = rest.first, separator == ":" || separator == "-" else { return unnamed }
  var event = String(rest.dropFirst())
  if event.first == ":" || event.first == "-" {
    event = "htmx:" + event.dropFirst()
  } else if event.hasPrefix("htmx-") {
    event = "htmx:" + event.dropFirst("htmx-".count)
  }
  if event.isEmpty || event == "htmx:" { return unnamed }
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
