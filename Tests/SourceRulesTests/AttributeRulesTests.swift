import AttributeRules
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
