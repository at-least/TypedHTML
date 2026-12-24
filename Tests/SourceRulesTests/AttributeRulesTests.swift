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
  for element in [nil, "Div", "SVG"] {
    #expect(
      attributeNameRefusal(name, element: element)?.withValue
        == "Attribute name \"\(written)\": \(unparsable)")
  }
}

private func lowered(_ name: String, to fix: String) -> String {
  "Attribute name \"\(name)\": the HTML parser lowers a name (and gives SVG's its capitals back): write it as \(fix)"
}

/// A name whose lowercase the element refuses is refused so at once, as written: one refused first for its capital alone
/// would be refused again once put right.
@Test(arguments: [
  (
    "Div", "onClick",
    "Div's attributes give onClick, an event handler, which runs inline script: use htmx (hx:) or a Script file"
  ),
  (
    "Path", "onClick",
    "Path's attributes give onClick, an event handler, which runs inline script: use a Script file"
  ),
  (
    "Div", "className",
    "Div's attributes give className, which TypedHTML decides for Div: pass it as class:"
  ),
  ("Div", "Role", "Div's attributes give Role: pass it as role:"),
  (
    "Main", "Role",
    "Main's attributes give Role, which TypedHTML decides for Main: ARIA in HTML allows Main no role but its own: leave it out"
  ),
  ("Div", "ariaLabel", "Div's attributes give ariaLabel: pass it as aria: ARIA(…)"),
  (
    "Col", "aria-Label",
    "Col's attributes give aria-Label, but ARIA in HTML allows Col no role or aria-* attribute"
  ),
  ("Div", "HX-Get", "Div's attributes give HX-Get: pass it as hx: Hx(…)"),
  ("Col", "HX-Get", "Col's attributes give HX-Get, but Col takes no htmx attributes"),
  ("Div", "hx-Swap-OOB", "Div's attributes give hx-Swap-OOB: pass it as hx: Hx(…)"),
  ("Col", "hx-Swap-OOB", lowered("hx-Swap-OOB", to: "\"hx-swap-oob\"")),
  (
    "Div", "data-userId",
    "Div's attributes give data-userId: pass it as dataset: [DataAttribute(name:value:)], under a name of lowercase ASCII letters, digits, \"-\", \"_\" or \".\" after data-, which begins with no other data-"
  ),
  (
    "Div", "dataHxPost",
    "Div's attributes give dataHxPost, which htmx reads as hx-post: pass it as hx: Hx(…)"
  ),
  (
    "SVG", "viewBox",
    "SVG's attributes give viewBox, which TypedHTML decides for SVG: pass it as viewBox:"
  ),
  (
    "SVG", "ViewBox",
    "SVG's attributes give ViewBox, which the HTML parser reads as SVG's viewBox: pass it as viewBox:"
  ),
  ("Path", "viewBox", lowered("viewBox", to: "\"viewbox\"")),
  (
    "Label", "htmlFor",
    "Label's attributes give htmlFor, which TypedHTML decides for Label: pass it as for:"
  ),
  ("Div", "htmlFor", lowered("htmlFor", to: "\"for\"")),
  (
    "MediaSource", "srcSet",
    "MediaSource's attributes give srcSet, which TypedHTML decides for MediaSource: only ImageSource takes it, as ImageSource(srcset:)"
  ),
  ("Path", "tabIndex", lowered("tabIndex", to: "\"tabindex\"")),
])
func aNameWithACapitalIsRefusedByWhatItsElementSaysOfIt(
  element: String, name: String, want: String
) {
  #expect(attributeNameRefusal(name, element: element)?.withValue == want)
}

/// With no element known, no fix is a parameter, which an element may lack; the name that some element refuses says that
/// this is still to come.
@Test(arguments: [
  ("Z", "\"z\""), ("pathLength", "\"pathlength\""), ("ÜA", "\"Üa\""),
  (
    "className",
    "\"class\"; an element that refuses it in lowercase too says what to write there"
  ),
  (
    "aria-Label",
    "\"aria-label\"; an element that refuses it in lowercase too says what to write there"
  ),
  (
    "onClick",
    "\"onclick\"; an element that refuses it in lowercase too says what to write there"
  ),
  ("fillRule", "\"fillrule\", or as \"fill-rule\" on an element of SVG's"),
  (
    "strokeWidth",
    "\"strokewidth\", or as \"stroke-width\" on an element of SVG's; an element that refuses it in lowercase too says what to write there"
  ),
])
func aNameWithACapitalForNoElementIsRefusedNamingNoParameter(name: String, fix: String) {
  #expect(attributeNameRefusal(name, element: nil)?.withValue == lowered(name, to: fix))
}

/// The name in lowercase is the attribute a browser reads, where the property of the DOM, or the name by which a library
/// writes the attribute, is another in more than its capitals.
@Test(arguments: [
  ("Path", "fillRule", "fill-rule"), ("G", "clipPath", "clip-path"),
  ("G", "textAnchor", "text-anchor"), ("Circle", "strokeDasharray", "stroke-dasharray"),
  ("G", "xlinkHref", "xlink:href"), ("G", "xmlSpace", "xml:space"),
  ("G", "clipPathUnits", "clippathunits"), ("G", "gradientUnits", "gradientunits"),
  ("G", "tabIndex", "tabindex"), ("Div", "acceptCharset", "accept-charset"),
  ("Div", "httpEquiv", "http-equiv"), ("Div", "defaultValue", "value"),
  ("Div", "defaultChecked", "checked"), ("Div", "hxExt", "hx-ext"),
  ("Iframe", "frameBorder", "frameborder"), ("Div", "xData", "xdata"),
])
func aNameWithACapitalIsReadAsTheAttributeItStandsFor(
  element: String, name: String, attribute: String
) {
  #expect(
    attributeNameRefusal(name, element: element)?.withValue
      == lowered(name, to: "\"\(attribute)\""))
}

/// An event that a browser fires is named as it fires it; htmx's own, and one of the page, keep their capitals.
@Test(arguments: [
  ("hx-on:Click", "click"), ("hx-On:click", "click"), ("hxOnClick", "click"),
  ("hx-on:MouseEnter", "mouseenter"), ("hx-on:htmx:afterRequest", "htmx:afterRequest"),
  ("hx-on::afterSwap", "htmx:afterSwap"), ("hx-on:showMessage", "showMessage"),
])
func theEventOfHxOnIsNamedAsItIsFired(name: String, event: String) {
  let fix = "adds the listener: addEventListener(\"\(event)\", …)"
  for name in name.hasPrefix("hxOn") ? [name] : [name, "data-" + name] {
    let text = attributeNameRefusal(name, element: "Div")?.withValue ?? "\(name) passes"
    #expect(text.hasSuffix(fix), "\(text)")
  }
}

/// The names of attributes with capitals: those of the DOM and of libraries that write pages by it, SVG's own, those of
/// the table with their first letter raised, and of each kind a rule refuses.
private let namesWithCapitals =
  [
    "acceptCharset", "ariaLabel", "autoCapitalize", "autoComplete", "autoCorrect", "autoFocus",
    "autoPlay", "className", "clipPath", "colSpan", "contentEditable", "crossOrigin", "dataUserId",
    "dateTime", "defaultChecked", "defaultValue", "encType", "enterKeyHint", "fetchPriority",
    "fillRule", "formAction", "formEncType", "formMethod", "formNoValidate", "formTarget",
    "gradientUnits", "htmlFor", "httpEquiv", "hxGet", "inputMode", "isMap", "maxLength",
    "minLength", "noModule", "noValidate", "pathLength", "playsInline", "preserveAspectRatio",
    "readOnly", "referrerPolicy", "rowSpan", "spellCheck", "srcDoc", "srcLang", "srcSet",
    "strokeDasharray", "strokeLinecap", "strokeLinejoin", "strokeWidth", "tabIndex", "textAnchor",
    "useMap", "viewBox", "xlinkHref", "Role", "aria-Label", "onClick", "onMouseEnter",
    "onTouchStart", "On", "on-Thing", "data-userId", "data-X.Y", "data-Data-x", "data-Hx-Vars",
    "data-hx-Request", "data-hx-Swap-oob", "data-hx-onClick", "Data-", "hx-swap-OOB",
    "hx-On:click", "hx-on::afterSwap", "hx-Vars", "hx-Request", "HX-Replace-Url", "Bad",
  ] + hxAttributeNames.map(raised) + literalParameters.values.flatMap(\.keys).map(raised)

private func raised(_ name: String) -> String {
  name.prefix(1).uppercased() + name.dropFirst()
}

/// The labels of each type's inits that the library declares.
private func parametersOfTheLibrarysTypes() throws -> [String: Set<String>] {
  let library = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
    .deletingLastPathComponent().deletingLastPathComponent().appending(path: "Sources/TypedHTML")
  var parameters: [String: Set<String>] = [:]
  for file in ["Attributes.swift", "Elements.generated.swift", "SVG.generated.swift"] {
    let source = try String(contentsOf: library.appending(path: file), encoding: .utf8)
    for found in swiftInits(in: source).inits where !found.isUnavailable {
      parameters[found.typePath.joined(separator: "."), default: []]
        .formUnion(found.parameters.map(\.label))
    }
  }
  return parameters
}

/// Each fix is followed, on each element: the name it says to write passes there, and a parameter it says to use is one of
/// that element's, or of the type it names.
@Test func theFixOfANameWithACapitalIsOneItsElementTakes() throws {
  let write = /write it as "([^"]+)"$/
  let own = #/(?:pass it as |use htmx \()(\w+):/#
  let ofAType = #/([A-Z]\w*)\((\w+):/#
  let parameters = try parametersOfTheLibrarysTypes()
  var followed = (names: 0, parameters: 0)
  for element in elementTypeNames.sorted() {
    guard let taken = parameters[element], taken.contains("attributes") else { continue }
    for name in Set(namesWithCapitals).sorted() {
      let text = try #require(
        attributeNameRefusal(name, element: element), "\(name) passes on \(element)"
      ).withValue
      #expect(text.contains(name), "the refusal does not name what is written, \(name): \(text)")
      if let fix = text.firstMatch(of: write)?.output.1 {
        followed.names += 1
        let again =
          attributeNameRefusal(String(fix), element: element)
          ?? attributeRefusal(String(fix), value: nil, element: element)
        #expect(again == nil, "\(name) on \(element): \(text); then \(again?.withValue ?? "")")
      }
      if let label = text.firstMatch(of: own)?.output.1 {
        followed.parameters += 1
        #expect(taken.contains(String(label)), "\(element) has no \(label): \(text)")
      }
      for match in text.matches(of: ofAType) {
        let (type, label) = (String(match.output.1), String(match.output.2))
        guard let labels = parameters[type] else { continue }
        #expect(labels.contains(label), "\(type) has no \(label): \(text)")
      }
    }
  }
  #expect(followed.names > 1000, "the names to write are not read")
  #expect(followed.parameters > 1000, "the parameters to use are not read")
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
