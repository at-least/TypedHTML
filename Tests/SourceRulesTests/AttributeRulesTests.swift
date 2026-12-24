import AttributeRules
import Foundation
import SourceRules
import Testing

private let unparsable =
  "a name holds no space, quote, \"<\", \">\", \"/\", \"=\", control character or noncharacter; write it as the parser reads it"

/// syntax.html: no control, C1's U+0080 to U+009F included, and no noncharacter. The refusal writes the name as a
/// literal does, as a control character shows nothing.
@Test(arguments: [
  ("", ""), ("a\u{7F}", #"a\u{7F}"#), ("a=b", "a=b"), ("a<b", "a<b"), ("a b", "a b"),
  ("a\u{85}b", #"a\u{0085}b"#), ("a\u{FFFF}b", #"a\u{FFFF}b"#), ("\u{1FFFE}", #"\u{0001FFFE}"#),
])
func anAttributeNameTheParserCannotReadIsRefused(name: String, written: String) {
  #expect(attributeNameRefusal(name)?.withValue == "Attribute name \"\(written)\": \(unparsable)")
}

@Test(arguments: [("Z", "z"), ("pathLength", "pathlength"), ("ÜA", "Üa")])
func anAttributeNameWithACapitalIsRefusedNamingItsLowercase(name: String, lowercase: String) {
  #expect(
    attributeNameRefusal(name)?.withValue
      == "Attribute name \"\(name)\": the HTML parser lowers a name (and gives SVG's its capitals back): write it as \"\(lowercase)\""
  )
}

/// A name whose lowercase is refused is refused so at once, as written: one refused first for its capital alone would be
/// refused again once put right.
@Test(arguments: [
  (
    "onClick",
    "an element's attributes give onClick, an event handler, which runs inline script: use htmx (hx:) or a Script file"
  ),
  (
    "className",
    "an element's attributes give className, which TypedHTML decides for every element: pass it as class:"
  ),
  ("aria-Label", "an element's attributes give aria-Label: pass it as aria: ARIA(…)"),
  ("HX-Get", "an element's attributes give HX-Get: pass it as hx: Hx(…)"),
  (
    "data-userId",
    "an element's attributes give data-userId: pass it as dataset: [DataAttribute(name:value:)], under a name of lowercase ASCII letters, digits, \"-\", \"_\" or \".\" after data-, which begins with no other data-"
  ),
  (
    "data-Hx-Post",
    "an element's attributes give data-Hx-Post, which htmx reads as hx-post: pass it as hx: Hx(…)"
  ),
  (
    "hx-on:htmx:afterRequest",
    "an element's attributes give hx-on:htmx:afterRequest, an event handler, which runs inline script: use a Script file, which adds the listener: addEventListener(\"htmx:afterRequest\", …)"
  ),
  (
    "viewBox",
    "Attribute name \"viewBox\": TypedHTML decides it for some elements: on SVG, pass it as viewBox:; on any other, write it as \"viewbox\""
  ),
  (
    "htmlFor",
    "Attribute name \"htmlFor\": TypedHTML decides it for some elements: on Label, Output or Template, pass it as for:; on any other, write it as \"for\""
  ),
  (
    "srcSet",
    "Attribute name \"srcSet\": TypedHTML decides it for some elements: on ImageSource or Img, pass it as srcset:; on MediaSource, only ImageSource takes it, as ImageSource(srcset:); on any other, write it as \"srcset\""
  ),
  (
    "tabIndex",
    "Attribute name \"tabIndex\": TypedHTML decides it for some elements: on every HTML element, pass it as tabindex:; on any other, write it as \"tabindex\""
  ),
  (
    "Title",
    "Attribute name \"Title\": TypedHTML decides it for some elements: on Document or Head, it would read as the page's title: give that as Head(title:); on every other HTML element, pass it as title:; on any other, write it as \"title\""
  ),
  (
    "httpEquiv",
    "Attribute name \"httpEquiv\": TypedHTML decides it for some elements: on Meta, pass it as httpEquiv:; on any other, write it as \"http-equiv\""
  ),
  (
    "hx-Swap-OOB",
    "Attribute name \"hx-Swap-OOB\": TypedHTML decides it for some elements: on an element that takes hx:, pass it as hx: Hx(…); on any other, write it as \"hx-swap-oob\""
  ),
])
func aNameWithACapitalThatIsRefusedInLowercaseIsRefusedSoAtOnce(name: String, want: String) {
  #expect(attributeNameRefusal(name)?.withValue == want)
}

/// The names of attributes with capitals: those of the DOM and of libraries that write pages by it, SVG's own, those of
/// the table with their first letter raised, and of each kind a rule refuses.
private let namesWithCapitals =
  [
    "acceptCharset", "autoCapitalize", "autoComplete", "autoCorrect", "autoFocus", "autoPlay",
    "className", "colSpan", "contentEditable", "crossOrigin", "dateTime", "encType", "enterKeyHint",
    "fetchPriority", "formAction", "formEncType", "formMethod", "formNoValidate", "formTarget",
    "gradientUnits", "htmlFor", "httpEquiv", "inputMode", "isMap", "maxLength", "minLength",
    "noModule", "noValidate", "pathLength", "playsInline", "preserveAspectRatio", "readOnly",
    "referrerPolicy", "rowSpan", "spellCheck", "srcDoc", "srcLang", "srcSet", "strokeLinecap",
    "strokeLinejoin", "strokeWidth", "tabIndex", "useMap", "viewBox", "Role", "aria-Label",
    "onClick", "onMouseEnter", "On", "on-Thing", "data-userId", "data-X.Y", "data-Data-x",
    "data-Hx-Vars", "data-hx-Request", "data-hx-Swap-oob", "data-hx-onClick", "Data-",
    "hx-swap-OOB", "hx-On:click", "hx-on::afterSwap", "hx-Vars", "hx-Request", "HX-Replace-Url",
  ] + hxAttributeNames.map(raised) + literalParameters.values.flatMap(\.keys).map(raised)

private func raised(_ name: String) -> String {
  name.prefix(1).uppercased() + name.dropFirst()
}

/// Each fix is followed: the name it says to write is judged again and passes, on each element it is said of, and what
/// it says of an element is that element's own refusal of the name.
@Test func theNameThatARefusalOfACapitalSaysToWritePasses() throws {
  let write = /(on any other, )?write it as "([^"]+)"$/
  let named = #/[A-Z]\w*(, [A-Z]\w*)*( or [A-Z]\w*)?, /#
  var followed = 0
  for name in Set(namesWithCapitals).sorted() {
    let text = try #require(attributeNameRefusal(name), "\(name) passes").withValue
    #expect(text.contains(name), "\(name): the refusal does not name what is written: \(text)")
    guard let found = text.firstMatch(of: write) else {
      // No name to write: the refusal is one that the name draws in lowercase too, so it names another way.
      #expect(text.hasPrefix("an element's attributes give \(name)"), "\(text)")
      if text.hasSuffix("[DataAttribute(name:value:)]") {
        let part = String(name.dropFirst("data-".count))
        #expect(dataAttributeNameRefusal(part) == nil, "\(text)")
      }
      continue
    }
    followed += 1
    let written = String(found.output.2)
    #expect(attributeNameRefusal(written) == nil, "\(text)")
    let clauses = text.components(separatedBy: "; on ").map {
      $0.components(separatedBy: "for some elements: on ").last ?? $0
    }
    for element in elementTypeNames.sorted() {
      let refusal = attributeRefusal(written, value: nil, element: element)?.withValue
      if found.output.1 == nil {
        #expect(refusal == nil, "\(name) on \(element): \(text)")
        continue
      }
      let own = clauses.first { clause in
        clause.prefixMatch(of: named)?.output.0.matches(of: /\w+/).contains { $0.output == element }
          == true
      }
      let every = clauses.first {
        $0.hasPrefix("every ") || $0.hasPrefix("an element that takes hx:")
      }
      guard let refusal else {
        #expect(own == nil, "\(name) on \(element), which takes \(written): \(text)")
        continue
      }
      let clause = try #require(
        own ?? every, "\(name) on \(element): \(refusal), not told by \(text)")
      let fix = clause.trimmingPrefix(named).trimmingPrefix(#/every (other )?HTML element, /#)
        .trimmingPrefix("an element that takes hx:, ")
      #expect(refusal.hasSuffix(fix), "\(name) on \(element): \(text)")
    }
  }
  #expect(followed > 30, "the names to write are not read")
}

/// A name under `data-` that `dataset:` refuses is told what `dataset:` would say, not to go there.
@Test func aDataNameThatDatasetRefusesIsNotSentThere() {
  for name in [
    "hx-vars", "hx-request", "hx-on:click", "hx-post", "hx-swap-oob", "data-x", "", "Plan",
  ] {
    for element in [nil, "Div", "Col", "SVG"] {
      let text = attributeRefusal("data-\(name)", value: nil, element: element)?.withValue ?? ""
      let isTaken =
        datasetRefusal(name, value: nil, element: element ?? "Div") == nil
        && dataAttributeNameRefusal(name) == nil
      #expect(text.hasSuffix("[DataAttribute(name:value:)]") == isTaken, "\(text)")
    }
  }
}

@Test(arguments: ["v2", "9", "a-b", "a_b", "a.b", "plan"])
func aDataAttributeNameOfLowercaseDigitsAndPunctuationIsTaken(name: String) {
  #expect(dataAttributeNameRefusal(name) == nil)
}

@Test(arguments: ["", "data-plan", "Plan", "a b"])
func anyOtherDataAttributeNameIsRefused(name: String) {
  #expect(
    dataAttributeNameRefusal(name)?.withValue
      == "DataAttribute name \"\(name)\": give the part after data-, in lowercase ASCII letters, digits, \"-\", \"_\" or \".\""
  )
}

/// infra's ASCII whitespace, each of its five bytes, splits an id.
@Test(arguments: [" ", "\t", "\n", "\u{0C}", "\r"])
func anIDHoldingWhitespaceIsRefused(space: String) {
  let id = "a\(space)b"
  #expect(
    idRefusal(id)?.withValue
      == "ID \"\(id)\": an id is one token, not empty and without whitespace; write it as one word such as \"email-field\""
  )
}

/// An event handler is `on` and lowercase letters alone; `on-thing` is no handler.
@Test func aNameStartingWithOnIsAHandlerOnlyInLowercaseLetters() {
  #expect(attributeRefusal("on-thing", value: nil, element: "Div") == nil)
}

/// An element not read (a site's part) is taken to take `hx:`.
@Test func anElementNotReadTakesHx() {
  #expect(
    attributeRefusal("onclick", value: nil, element: nil)?.withValue
      == "an element's attributes give onclick, an event handler, which runs inline script: use htmx (hx:) or a Script file"
  )
}

/// An element not read refuses only what every element types: `hidden` is typed by HTML's elements, not SVG's.
@Test func anElementNotReadRefusesOnlyWhatEveryElementTypes() {
  #expect(attributeRefusal("hidden", value: nil, element: "Div") != nil)
  #expect(attributeRefusal("hidden", value: nil, element: nil) == nil)
}

@Test func aDatasetNameHtmxDoesNotReadIsTaken() {
  #expect(datasetRefusal("plan", value: nil, element: "Div") == nil)
}

@Test(arguments: ["x", "i", "X", "I"])
func aBarePrivateUseOrGrandfatheredPrefixIsNotALanguageTag(tag: String) {
  #expect(languageTagRefusal(tag) != nil)
}

@Test func anAttributeNamedOnAloneIsNotAnEventHandler() {
  #expect(attributeRefusal("on", value: nil, element: "Div") == nil)
}
