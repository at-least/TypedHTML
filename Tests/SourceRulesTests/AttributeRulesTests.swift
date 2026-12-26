import Foundation
import SourceRules
import Testing

@testable import AttributeRules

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
      attributeNameRefusal(name, value: nil, element: element)?.withValue
        == "Attribute name \"\(written)\": \(unparsable)")
  }
}

/// A name TypedHTML knows is the fix; of any other the refusal says that it does not.
private func unknown(_ name: String, as lowercase: String, onSVG: Bool = false) -> String {
  "Attribute name \"\(name)\": the HTML parser lowers a name (and gives SVG's its capitals back) and reads this one as \"\(lowercase)\", which TypedHTML knows as no attribute's: look its spelling up, and write it so only where that is the name, as of one that a script of the page reads"
    + (onSVG
      ? "; a name of SVG's in two words has a spelling of its own, with a \"-\" as stroke-width or in one word as pathlength"
      : "")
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
  ("Div", "HX-Preserve", "Div's attributes give HX-Preserve: pass it as hx: Hx(…)"),
  ("Link", "HX-Preserve", lowered("HX-Preserve", to: "\"hx-preserve\"")),
  (
    "Div", "data-userId",
    "Div's attributes give data-userId: pass it as dataset: [DataAttribute(name:value:)], under a name of lowercase ASCII letters, digits, \"-\", \"_\" or \".\" after data-, which begins with no other data-"
  ),
  (
    "Div", "dataHxPost",
    "Div's attributes give dataHxPost, which stands for data-hx-post, which htmx reads as hx-post: pass it as hx: Hx(…)"
  ),
  (
    "SVG", "viewBox",
    "SVG's attributes give viewBox, which TypedHTML decides for SVG: pass it as viewBox:"
  ),
  (
    "SVG", "ViewBox",
    "SVG's attributes give ViewBox, which the HTML parser reads as SVG's viewBox: pass it as viewBox:"
  ),
  (
    "SVG", "view-Box",
    "SVG's attributes give view-Box, which stands for SVG's viewBox: pass it as viewBox:"
  ),
  ("Path", "viewBox", lowered("viewBox", to: "\"viewbox\"")),
  (
    "Div", "on-Click",
    "Div's attributes give on-Click, which stands for onclick, an event handler, which runs inline script: use htmx (hx:) or a Script file"
  ),
  (
    "Div", "src-Doc",
    "Div's attributes give src-Doc, which stands for srcdoc, a whole document, whose markup and scripts the browser runs: serve the document as a page of its own and give its address, as Iframe(src:)"
  ),
  (
    "Label", "htmlFor",
    "Label's attributes give htmlFor, which TypedHTML decides for Label: pass it as for:"
  ),
  ("Div", "htmlFor", lowered("htmlFor", to: "\"for\"")),
  ("Div", "AriaLabel", "Div's attributes give AriaLabel: pass it as aria: ARIA(…)"),
  ("Div", "ariaLabelledBy", "Div's attributes give ariaLabelledBy: pass it as aria: ARIA(…)"),
  ("Div", "hx-pushUrl", "Div's attributes give hx-pushUrl: pass it as hx: Hx(…)"),
  (
    "Path", "strokeLineCap",
    "Path's attributes give strokeLineCap, which TypedHTML decides for Path: pass it as strokeLinecap:"
  ),
  (
    "Div", "dataHxReplaceUrl",
    "Div's attributes give dataHxReplaceUrl: pass it as dataset: [DataAttribute(name: \"hx-replace-url\", value: …)]"
  ),
  (
    "Div", "onTouchStart",
    "Div's attributes give onTouchStart, an event handler, which runs inline script: use htmx (hx:) or a Script file"
  ),
  (
    "Input", "defaultValue",
    "Input's attributes give defaultValue, which TypedHTML decides for Input: pass it as value:"
  ),
  (
    "Input", "defaultChecked",
    "Input's attributes give defaultChecked, which TypedHTML decides for Input: pass it as checked:"
  ),
  (
    "Option", "defaultSelected",
    "Option's attributes give defaultSelected, which TypedHTML decides for Option: pass it as selected:"
  ),
  (
    "Video", "defaultMuted",
    "Video's attributes give defaultMuted, which TypedHTML decides for Video: pass it as muted:"
  ),
  (
    "Textarea", "defaultValue",
    "Textarea's attributes give defaultValue, which is no attribute but a property of the DOM: pass its text as text:"
  ),
  (
    "Select", "defaultValue",
    "Select's attributes give defaultValue, which is no attribute but a property of the DOM: the option chosen first is its Option(selected: true)"
  ),
  (
    "Output", "defaultValue",
    "Output's attributes give defaultValue, which is no attribute but a property of the DOM: pass its content as children:"
  ),
  (
    "MediaSource", "srcSet",
    "MediaSource's attributes give srcSet, which TypedHTML decides for MediaSource: only ImageSource takes it, as ImageSource(srcset:)"
  ),
  ("Path", "tabIndex", lowered("tabIndex", to: "\"tabindex\"")),
])
func aNameWithACapitalIsRefusedByWhatItsElementSaysOfIt(
  element: String, name: String, want: String
) {
  #expect(attributeNameRefusal(name, value: nil, element: element)?.withValue == want)
}

/// With no element known, no fix is a parameter, which an element may lack; the name that some element refuses says that
/// this is still to come.
@Test(arguments: [
  ("pathLength", "pathlength"), ("xlinkHref", "xlink:href"), ("hxGet", "hx-get"),
  ("aria-Label", "aria-label"), ("ariaLabelledBy", "aria-labelledby"),
  ("ariaValueNow", "aria-valuenow"), ("onClick", "onclick"), ("strokeWidth", "stroke-width"),
  ("hx-pushUrl", "hx-push-url"),
])
func aNameWithACapitalForNoElementIsRefusedNamingNoParameter(name: String, fix: String) {
  let taken = ["pathlength", "xlink:href"].contains(fix)
  #expect(
    attributeNameRefusal(name, value: nil, element: nil)?.withValue
      == lowered(name, to: "\"\(fix)\"")
      + (taken ? "" : "; an element that refuses it in lowercase too says what to write there"))
}

@Test(arguments: [
  ("Z", "z", ""), ("ÜA", "Üa", ""), ("frameBorder", "frameborder", ""),
  ("strokeDashArray", "strokedasharray", ""), ("contentScriptType", "contentscripttype", ""),
  ("defaultValue", "defaultvalue", "; an element that has another way to write it says so"),
  ("onTouchStart", "ontouchstart", "; an element that has another way to write it says so"),
])
func aNameNotKnownIsNotGuessedForNoElement(name: String, lowercase: String, end: String) {
  #expect(
    attributeNameRefusal(name, value: nil, element: nil)?.withValue
      == unknown(name, as: lowercase, onSVG: true) + end)
}

/// A name that every element refuses with one fix is given it with no element read too.
@Test(arguments: [
  (
    "dataUserId",
    ": pass it as dataset: [DataAttribute(name:value:)], under a name of lowercase ASCII letters, digits, \"-\", \"_\" or \".\" after data-, which begins with no other data-"
  ),
  (
    "data-userId",
    ": pass it as dataset: [DataAttribute(name:value:)], under a name of lowercase ASCII letters, digits, \"-\", \"_\" or \".\" after data-, which begins with no other data-"
  ),
  (
    "dataHxGet",
    ", which stands for data-hx-get, which htmx reads as hx-get: pass it as hx: Hx(…)"
  ),
  ("className", ", which TypedHTML decides for every element: pass it as class:"),
  (
    "data-hx-On:Click",
    ", which htmx reads as hx-on:click, an event handler, which runs inline script: use a Script file, which adds the listener: addEventListener(\"click\", …)"
  ),
  (
    "hxOnClick",
    ", which stands for hx-on:click, an event handler, which runs inline script: use a Script file, which adds the listener: addEventListener(\"click\", …)"
  ),
])
func aNameEveryElementRefusesAlikeIsRefusedSoForNoElement(name: String, rest: String) {
  #expect(
    attributeNameRefusal(name, value: nil, element: nil)?.withValue
      == "an element's attributes give \(name)\(rest)")
}

/// Of each name known, with a capital: what is said with no element read is what each element says, and a name told in
/// two steps, first in lowercase, is one of which elements differ. Of `data-hx-get` the elements that take no `hx:` differ,
/// and the name is told as the others say it, in one step, as every element refuses it.
@Test func aNameIsToldInTwoStepsOnlyWhereElementsDifferInIt() {
  let elements = typedAttributes.keys.sorted()
  let withoutHx = elements.filter { typedAttributes[$0]?.takesHx == false }
  var (alike, inSteps) = (0, 0)
  let names = Set(knownAttributeNames.values).sorted()
  for known in names + ["data-user-id", "data-hx-ext", "data-hx-get"] {
    let name = raised(known)
    let differing = known == "data-hx-get" ? withoutHx : []
    #expect(
      differing.allSatisfy {
        attributeNameRefusal(name, value: nil, element: $0)?.withValue
          .hasSuffix("but \($0) takes no htmx attributes") ?? false
      })
    let said = Set(
      elements.filter { !differing.contains($0) }.map { element -> String? in
        let text = attributeNameRefusal(name, value: nil, element: element)?.withValue
        return text?.hasPrefix("Attribute name ") == true
          ? nil
          : text?.replacing("\(element)'s attributes give", with: "an element's attributes give")
            .replacing(
              "TypedHTML decides for \(element):", with: "TypedHTML decides for every element:")
      })
    let text = attributeNameRefusal(name, value: nil, element: nil)?.withValue ?? ""
    if text.hasPrefix("Attribute name ") {
      inSteps += 1
      let oneAnswer = said.count == 1 ? said.first ?? nil : nil
      #expect(oneAnswer == nil, "\(name) is told in two steps: \(text)")
    } else {
      alike += 1
      #expect(said == [text], "\(name)")
    }
  }
  #expect(alike >= 5)
  #expect(inSteps > 100)
}

/// The name in lowercase is the attribute a browser reads, where the property of the DOM, or the name by which a library
/// writes the attribute, is another in more than its capitals.
@Test(arguments: [
  ("G", "xlinkHref", "xlink:href"), ("G", "xLinkHref", "xlink:href"),
  ("G", "xmlSpace", "xml:space"), ("G", "clipPathUnits", "clippathunits"),
  ("G", "gradientUnits", "gradientunits"), ("G", "tabIndex", "tabindex"),
  ("Div", "acceptCharset", "accept-charset"), ("Div", "httpEquiv", "http-equiv"),
  ("Div", "strokeWidth", "stroke-width"), ("Div", "hxExt", "hx-ext"),
  ("Div", "hx-replaceUrl", "hx-replace-url"),
])
func aNameWithACapitalIsReadAsTheAttributeItStandsFor(
  element: String, name: String, attribute: String
) {
  #expect(
    attributeNameRefusal(name, value: nil, element: element)?.withValue
      == lowered(name, to: "\"\(attribute)\""))
}

@Test(arguments: [
  ("Div", "frameBorder", "frameborder"), ("Div", "xData", "xdata"), ("Div", "ariaFoo", "ariafoo"),
  ("Div", "hxFoo", "hxfoo"), ("Div", "defaultValue", "defaultvalue"),
  ("Textarea", "defaultChecked", "defaultchecked"), ("Path", "strokeDashArray", "strokedasharray"),
  ("Path", "fillRule", "fillrule"), ("SVG", "contentScriptType", "contentscripttype"),
])
func aNameNotKnownIsNotGuessed(element: String, name: String, lowercase: String) {
  #expect(
    attributeNameRefusal(name, value: nil, element: element)?.withValue
      == unknown(name, as: lowercase, onSVG: ["Path", "SVG"].contains(element)))
}

/// The value is refused at once with the name: put right alone, the name would be refused again for it, by the element or
/// by the parameter that it is told to use.
@Test(
  arguments: [
    ("Div", "HRef", lowered("HRef", to: "\"href\"")),
    (
      nil, "HRef",
      lowered("HRef", to: "\"href\"")
        + "; an element that refuses it in lowercase too says what to write there"
    ),
    ("G", "xlinkHref", lowered("xlinkHref", to: "\"xlink:href\"")),
    ("A", "HRef", "A's attributes give HRef, which TypedHTML decides for A: pass it as href:"),
    ("Img", "Src", "Img's attributes give Src, which TypedHTML decides for Img: pass it as src:"),
    (
      "Form", "Action",
      "Form's attributes give Action, which TypedHTML decides for Form: pass it as action:"
    ),
    ("Div", "HX-Get", "Div's attributes give HX-Get: pass it as hx: Hx(…)"),
    (
      "Div", "data-HX-Replace-Url",
      "Div's attributes give data-HX-Replace-Url: pass it as dataset: [DataAttribute(name: \"hx-replace-url\", value: …)]"
    ),
  ] as [(String?, String, String)])
func aNameWithACapitalIsRefusedForTheValueOfTheAttributeItStandsFor(
  element: String?, name: String, rule: String
) {
  let refusal = { (value: String) in
    attributeNameRefusal(name, value: value, element: element)?.withValue ?? "\(name) passes"
  }
  #expect(
    refusal("javascript:x")
      == rule
      + "; the value is refused too, \"javascript:x\": a browser runs a javascript: address as script in the page: judge an address from data before giving it to the attribute, letting pass the schemes the page means (https:, http:, mailto:), and leave the attribute out otherwise; what a click runs goes in a Script file"
  )
  #expect(refusal("/x") == rule)
}

/// An element that takes no htmx attribute is told that alone: the value has no place to be put right in.
@Test(arguments: ["HX-Get", "data-HX-Get", "hxPushUrl"])
func aNameTheElementTakesNoneOfIsNotRefusedForItsValue(name: String) {
  let text = attributeNameRefusal(name, value: "javascript:x", element: "Col")?.withValue ?? ""
  #expect(text.hasPrefix("Col's attributes give \(name)"))
  #expect(text.hasSuffix(", but Col takes no htmx attributes"))
}

/// A value that no address is stays unjudged, whatever it begins with.
@Test func aNameWithACapitalOfNoAddressIsNotJudgedByItsValue() {
  let text = attributeNameRefusal("Title", value: "javascript:x", element: "Div")?.withValue
  #expect(text == "Div's attributes give Title, which TypedHTML decides for Div: pass it as title:")
}

/// An event that the HTML index or htmx's reference has is named as it is fired, whichever way `hx-on` writes it.
@Test(arguments: [
  ("hx-on:Click", "click"), ("hx-On:click", "click"), ("hxOnClick", "click"),
  ("hx-on:MouseEnter", "mouseenter"), ("hx-on:mouse-enter", "mouseenter"),
  ("hxOnMouseEnter", "mouseenter"), ("hx-on:DOMContentLoaded", "DOMContentLoaded"),
  ("hx-on:htmx:afterRequest", "htmx:afterRequest"), ("hx-on::afterSwap", "htmx:afterSwap"),
  ("hx-on:HTMX:afterSwap", "htmx:afterSwap"), ("hx-on::AfterSwap", "htmx:afterSwap"),
  ("hx-on--After-swap", "htmx:afterSwap"), ("hx-on::after-swap", "htmx:after-swap"),
  ("hx-on::xhr:progress", "htmx:xhr:progress"), ("hxOnHtmxAfterSwap", "htmx:afterSwap"),
  ("hx-on:show-message", "show-message"), ("hx-on:HTMX:custom", "htmx:custom"),
])
func theEventOfHxOnIsNamedAsItIsFired(name: String, event: String) {
  let fix = "adds the listener: addEventListener(\"\(event)\", …)"
  for name in name.hasPrefix("hxOn") ? [name, "dataH" + name.dropFirst()] : [name, "data-" + name] {
    let refusal =
      attributeNameRefusal(name, value: nil, element: "Div")
      ?? attributeRefusal(name, value: nil, element: "Div")
    let text = refusal?.withValue ?? "\(name) passes"
    #expect(text.hasSuffix(fix), "\(text)")
  }
}

@Test(arguments: [
  (
    "hx-on:PointerDown",
    "by the event's own name: most of a browser's are in lowercase, where this one would be \"pointerdown\", a few are not, as webkitTransitionEnd, and one that the page fires itself keeps its name"
  ),
  (
    "hxOnTouchStart",
    "by the event's own name: most of a browser's are in lowercase, where this one would be \"touchstart\", a few are not, as webkitTransitionEnd, and one that the page fires itself keeps its name"
  ),
  (
    "hx-on:showMessage",
    "by the event's own name: most of a browser's are in lowercase, where this one would be \"showmessage\", a few are not, as webkitTransitionEnd, and one that the page fires itself keeps its name"
  ),
  (
    "hx-on:webkitAnimationEnd",
    "by the event's own name: most of a browser's are in lowercase, where this one would be \"webkitanimationend\", a few are not, as webkitTransitionEnd, and one that the page fires itself keeps its name"
  ),
  (
    "hx-on:HTMX:sseMessage",
    "by the name that htmx or its extension gives the event: \"htmx:sseMessage\" is none of those in htmx's reference"
  ),
])
func anEventNotKnownIsNotNamedAsTheListeners(name: String, end: String) {
  let text = attributeNameRefusal(name, value: nil, element: "Div")?.withValue ?? "passes"
  #expect(text.hasSuffix(end), "\(text)")
  #expect(!text.contains("addEventListener(\""), "\(text)")
}

/// The names of attributes with capitals: those of the DOM and of libraries that write pages by it, SVG's own, those of
/// the table with their first letter raised, and of each kind a rule refuses.
private let namesWithCapitals =
  [
    "acceptCharset", "ariaLabel", "autoCapitalize", "autoComplete", "autoCorrect", "autoFocus",
    "autoPlay", "className", "clipPath", "colSpan", "contentEditable", "crossOrigin", "dataUserId",
    "dateTime", "defaultChecked", "defaultValue", "encType", "enterKeyHint", "fetchPriority",
    "fillRule", "formAction", "formEncType", "formMethod", "formNoValidate", "formTarget",
    "gradientUnits", "htmlFor", "ariaLabelledBy", "ariaValueNow", "contentScriptType",
    "defaultMuted", "defaultSelected", "frameBorder", "hx-pushUrl", "strokeDashArray",
    "strokeLineCap", "httpEquiv", "hxGet", "inputMode", "isMap", "maxLength",
    "minLength", "noModule", "noValidate", "pathLength", "playsInline", "preserveAspectRatio",
    "readOnly", "referrerPolicy", "rowSpan", "spellCheck", "srcDoc", "srcLang", "srcSet",
    "strokeDasharray", "strokeLinecap", "strokeLinejoin", "strokeWidth", "tabIndex", "textAnchor",
    "useMap", "viewBox", "xlinkHref", "Role", "aria-Label", "onClick", "onMouseEnter",
    "onTouchStart", "On", "on-Thing", "data-userId", "data-X.Y", "data-Data-x", "data-Hx-Vars",
    "data-hx-Request", "data-hx-Swap-oob", "data-hx-onClick", "Data-", "hx-swap-OOB",
    "data-XML:Lang", "data-Http-Equiv", "data-Accept:Charset", "hx-On:click", "hx-on::afterSwap",
    "hx-Vars", "hx-Request", "HX-Replace-Url", "Bad",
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

@Test func eachNameARuleReadsIsAmongThoseKnown() {
  let ruled =
    typedAttributes.values.flatMap { Array($0.own.keys) + Array($0.globals.keys) }
    .map { $0.lowercased() } + hxAttributeNames + urlAttributeNames
  for name in Set(ruled).sorted() {
    #expect(knownAttributeNames[attributeNameKey(name)] == name)
  }
}

/// Each fix is followed, on each element: the name it says to write is one that is known and passes there, and a parameter it says to use is one of
/// that element's, or of the type it names.
@Test func theFixOfANameWithACapitalIsOneItsElementTakes() throws {
  let write = /write it as "([^"]+)"$/
  let own = #/(?:pass it as |use htmx \()(\w+):/#
  let ofAType = #/([A-Z]\w*)\((\w+):/#
  let part = /DataAttribute\(name: "([^"]+)"/
  let parameters = try parametersOfTheLibrarysTypes()
  var followed = (names: 0, parameters: 0, parts: 0)
  for element in elementTypeNames.sorted() {
    guard let taken = parameters[element], taken.contains("attributes") else { continue }
    for name in Set(namesWithCapitals).sorted() {
      let text = try #require(
        attributeNameRefusal(name, value: nil, element: element), "\(name) passes on \(element)"
      ).withValue
      #expect(text.contains(name), "the refusal does not name what is written, \(name): \(text)")
      if let fix = text.firstMatch(of: write)?.output.1 {
        followed.names += 1
        let isKnown =
          fix.hasPrefix("data-")
          || knownAttributeNames[attributeNameKey(String(fix))] == String(fix)
        #expect(isKnown, "\(name) on \(element) is sent to a name nobody knows: \(text)")
        let again =
          attributeNameRefusal(String(fix), value: nil, element: element)
          ?? attributeRefusal(String(fix), value: nil, element: element)
        #expect(again == nil, "\(name) on \(element): \(text); then \(again?.withValue ?? "")")
      }
      if let given = text.firstMatch(of: part)?.output.1 {
        followed.parts += 1
        let again =
          dataAttributeNameRefusal(String(given))
          ?? datasetRefusal(String(given), value: nil, element: element)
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
  #expect(followed.parts > 100, "the names to give a DataAttribute are not read")
}

/// A name under `data-` that `dataset:` refuses is told what `dataset:` would say, not to go there.
@Test func aDataNameThatDatasetRefusesIsNotSentThere() {
  for name in [
    "hx-vars", "hx-request", "hx-on:click", "hx-post", "hx-swap-oob", "hx-preserve", "data-x", "",
    "Plan",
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
      == "ID \"\(id)\": an id is one token, not empty and without whitespace; write it as one word such as \"email-field\"; an id made of a row's key is (\"row-\" as ID).extended(byKey: key)"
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
