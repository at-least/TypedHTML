import Testing
import TypedHTML

@Test func theGlobalAttributesOfStage4FollowDirInTheInitsOrder() {
  #expect(
    Div(
      autocapitalize: .words, autofocus: true, contenteditable: .plaintextOnly, draggable: false,
      enterkeyhint: .send, inert: true, inputmode: .numeric, nonce: "n0", popover: .manual,
      spellcheck: true, translate: false, children: []
    ).render().html
      == #"<div autocapitalize="words" autofocus contenteditable="plaintext-only" draggable="false" enterkeyhint="send" inert inputmode="numeric" nonce="n0" popover="manual" spellcheck="true" translate="no"></div>"#
  )
}

@Test func aKeywordPairOfOnAndOffIsABoolWrittenAsItsKeyword() {
  #expect(
    Input(autocorrect: false, spellcheck: false).render().html
      == #"<input autocorrect="off" spellcheck="false">"#)
  #expect(Div(autocorrect: true, children: []).render().html == #"<div autocorrect="on"></div>"#)
  #expect(
    Form(autocomplete: false, children: []).render().html == #"<form autocomplete="off"></form>"#)
}

@Test func aKeywordNoneIsWrittenFromItsNamedCase() {
  #expect(
    Video(preload: .noPreload, resource: .src("/a.mp4")).render().html
      == #"<video preload="none" src="/a.mp4"></video>"#)
  #expect(Input(inputmode: .noInputmode).render().html == #"<input inputmode="none">"#)
}

@Test func dataAttributesAndUntypedAttributesFollowTheTypedOnes() {
  #expect(
    Div(
      id: "row", dataset: [DataAttribute(name: "plan", value: "pro & co")],
      attributes: [
        Attribute(name: "hx-ext", value: "sse"), Attribute(name: "x-cloak", value: nil),
      ],
      children: []
    ).render().html
      == #"<div id="row" data-plan="pro &amp; co" hx-ext="sse" x-cloak></div>"#)
}

@Test func styleGoesThroughAttributesAsNoParameterTypesIt() {
  #expect(
    Span(attributes: [Attribute(name: "style", value: "--progress: 40%")], children: []).render()
      .html
      == #"<span style="--progress: 40%"></span>"#)
}

// Decision 38.
@Test func anAttributeNotEmittedGoesThroughAttributes() {
  #expect(
    Form(
      action: "/search", attributes: [Attribute(name: "novalidate", value: nil)], children: []
    ).render().html == #"<form action="/search" novalidate></form>"#)
  #expect(
    Td(attributes: [Attribute(name: "headers", value: "month")], children: []).render().html
      == #"<td headers="month"></td>"#)
}

@Test func anAttributeTheElementTypesIsRefused() {
  let line = #line + 1
  let a = A(href: "/", attributes: [Attribute(name: "href", value: "/other")], children: [])
  #expect(
    missingRefusal(
      a, line: line,
      ending:
        "A's attributes give href, which TypedHTML decides for A: pass it as href:") == nil)
}

@Test func aGlobalAttributeThroughAttributesIsRefused() {
  let line = #line + 1
  let div = Div(attributes: [Attribute(name: "title", value: "x")], children: [])
  #expect(
    missingRefusal(
      div, line: line,
      ending:
        "Div's attributes give title, which TypedHTML decides for Div: pass it as title:") == nil)
}

@Test func anARIAAttributeThroughAttributesIsRefused() {
  let line = #line + 1
  let div = Div(attributes: [Attribute(name: "aria-label", value: "x")], children: [])
  #expect(
    missingRefusal(
      div, line: line, ending: "Div's attributes give aria-label: pass it as aria: ARIA(…)") == nil)
}

@Test func aRoleThroughAttributesIsRefusedNamingRole() {
  let line = #line + 1
  let div = Div(attributes: [Attribute(name: "role", value: "note")], children: [])
  #expect(
    missingRefusal(div, line: line, ending: "Div's attributes give role: pass it as role:") == nil)
}

/// Decision 28: the elements that take `aria:` and no `role:`, whose refusal names no parameter they lack.
@Test func aRoleOnAnElementThatTakesNoRoleIsRefusedWithoutNamingRole() {
  let role = [Attribute(name: "role", value: "note")]
  let elements: [(name: String, node: any Node)] = [
    ("Body", Body(attributes: role, children: [])),
    ("Caption", Caption(attributes: role, children: [])),
    ("Dd", Dd(attributes: role, children: [])),
    ("Details", Details(attributes: role, summary: Summary(children: ["More"]), children: [])),
    ("Legend", Legend(attributes: role, children: [])),
    ("Main", Main(attributes: role, children: [])),
    ("Meter", Meter(value: "0.5", attributes: role, children: [])),
    ("Optgroup", Optgroup(label: "Paid", attributes: role, options: [])),
    ("Option", Option(attributes: role, text: "Pro")),
    ("Picture", Picture(attributes: role, sources: [], img: Img(alt: .decorative, src: "/a.png"))),
    ("ProgressElement", ProgressElement(attributes: role, children: [])),
    ("Textarea", Textarea(attributes: role, text: "")),
  ]
  for (name, node) in elements {
    #expect(
      node.check().map(\.rule) == [
        "\(name)'s attributes give role, which TypedHTML decides for \(name): ARIA in HTML allows \(name) no role but its own: leave it out"
      ])
  }
}

@Test func aTypedHtmxAttributeThroughAttributesIsRefused() {
  let line = #line + 1
  let div = Div(attributes: [Attribute(name: "hx-get", value: "/x")], children: [])
  #expect(missingRefusal(div, line: line, holding: "pass it as hx:") == nil)
}

@Test func anEventHandlerThroughAttributesIsRefused() {
  let line = #line + 1
  let button = Button(attributes: [Attribute(name: "onclick", value: "go()")], children: [])
  #expect(missingRefusal(button, line: line, holding: "an event handler") == nil)
}

/// indices.html: srcdoc is "the source of an iframe srcdoc document", whose markup is parsed and whose scripts run.
@Test func srcdocThroughAttributesIsRefusedAndLeftOut() {
  let line = #line + 1
  let frame = Iframe(src: "/a", attributes: [Attribute(name: "srcdoc", value: "<p>x</p>")])
  #expect(
    missingRefusal(
      frame, line: line,
      ending:
        "Iframe's attributes give srcdoc, a whole document, whose markup and scripts the browser runs: serve the document as a page of its own and give its address, as Iframe(src:)"
    ) == nil)
  #expect(frame.render().html == #"<iframe src="/a"></iframe>"#)
}

/// htmx 2.0.11's getValuesForElement evaluates hx-vars always, and hx-request where it begins with "js:" or
/// "javascript:"; it reads each under data- too.
@Test func anAttributeHtmxEvaluatesIsRefusedAndLeftOut() {
  let line = #line + 1
  let vars = Div(
    dataset: [DataAttribute(name: "hx-vars", value: "a:1")],
    attributes: [Attribute(name: "hx-vars", value: "a:1")], children: [])
  let varsFix =
    ", which htmx evaluates as script: pass it as hx: Hx(vals: …), or a value computed in the browser from a Script file, which listens for htmx:configRequest and sets event.detail.parameters"
  #expect(
    missingRefusal(vars, line: line, ending: "Div's attributes give hx-vars" + varsFix) == nil)
  #expect(
    missingRefusal(
      vars, line: line,
      ending: "Div's dataset gives data-hx-vars, which htmx reads as hx-vars" + varsFix) == nil)
  #expect(vars.render().html == "<div></div>")
  let requestLine = #line + 1
  let request = Div(
    dataset: [DataAttribute(name: "hx-request", value: "js:x")],
    attributes: [Attribute(name: "hx-request", value: "js:x")], children: [])
  let requestFix =
    ", which htmx evaluates as script where it begins with \"js:\" or \"javascript:\": use a Script file, which listens for htmx:configRequest and sets event.detail.timeout, .withCredentials or .headers"
  #expect(
    missingRefusal(
      request, line: requestLine, ending: "Div's attributes give hx-request" + requestFix)
      == nil)
  #expect(
    missingRefusal(
      request, line: requestLine,
      ending: "Div's dataset gives data-hx-request, which htmx reads as hx-request" + requestFix)
      == nil)
  #expect(request.render().html == "<div></div>")
}

@Test func hxVarsOnAnElementWithoutHxIsRefusedWithoutNamingHx() {
  let line = #line + 1
  let col = Col(attributes: [Attribute(name: "hx-vars", value: "a:1")])
  #expect(
    missingRefusal(
      col, line: line, ending: "Col's attributes give hx-vars, but Col takes no htmx attributes")
      == nil)
}

@Test func aDataAttributeThroughAttributesIsRefused() {
  let line = #line + 1
  let div = Div(attributes: [Attribute(name: "data-plan", value: "pro")], children: [])
  #expect(missingRefusal(div, line: line, holding: "pass it as dataset:") == nil)
}

/// `dataset:` refuses these names too, so none of them is told to go there.
@Test(
  arguments: [
    (
      "data-hx-vars",
      ", which htmx reads as hx-vars, which htmx evaluates as script: pass it as hx: Hx(vals: …), or a value computed in the browser from a Script file, which listens for htmx:configRequest and sets event.detail.parameters"
    ),
    (
      "data-hx-request",
      ", which htmx reads as hx-request, which htmx evaluates as script where it begins with \"js:\" or \"javascript:\": use a Script file, which listens for htmx:configRequest and sets event.detail.timeout, .withCredentials or .headers"
    ),
    (
      "data-hx-on:click",
      ", which htmx reads as hx-on:click, an event handler, which runs inline script: use a Script file, which adds the listener: addEventListener(\"click\", …)"
    ),
    ("data-hx-get", ", which htmx reads as hx-get: pass it as hx: Hx(…)"),
    (
      "data-é",
      ": pass it as dataset: [DataAttribute(name:value:)], under a name of lowercase ASCII letters, digits, \"-\", \"_\" or \".\" after data-, which begins with no other data-"
    ),
    (
      "data-data-x",
      ": pass it as dataset: [DataAttribute(name:value:)], under a name of lowercase ASCII letters, digits, \"-\", \"_\" or \".\" after data-, which begins with no other data-"
    ),
  ] as [(StaticString, String)])
func aDataAttributeThatDatasetRefusesIsToldWhatIsTaken(name: StaticString, fix: String) {
  let line = #line + 1
  let div = Div(attributes: [Attribute(name: name, value: "x")], children: [])
  #expect(
    missingRefusal(div, line: line, ending: "Div's attributes give \(name)" + fix) == nil)
  #expect(div.render().html == "<div></div>")
}

@Test func anAttributeGivenTwiceIsRefused() {
  let line = #line + 1
  let div = Div(
    dataset: [
      DataAttribute(name: "plan", value: "pro"), DataAttribute(name: "plan", value: "free"),
    ],
    attributes: [Attribute(name: "x-data", value: "{}"), Attribute(name: "x-data", value: "[]")],
    children: [])
  #expect(
    div.check().map(\.withValue) == [
      "AcceptanceTests/AttributeTests.swift:\(line): div: Div's attributes give x-data twice: give it once",
      "AcceptanceTests/AttributeTests.swift:\(line): div: Div's dataset gives data-plan twice: give it once",
    ])
  #expect(div.render().html == #"<div data-plan="pro" x-data="{}"></div>"#)
}

@Test func anAttributeNameWithACapitalIsRefusedAndLeftOut() {
  let line = #line + 1
  let div = Div(attributes: [Attribute(name: "xData", value: nil)], children: [])
  #expect(missingRefusal(div, line: line, holding: "reads this one as \"xdata\"") == nil)
  #expect(div.render().html == "<div></div>")
}

/// A name with a capital is judged as the attribute it stands for, and its value with it.
@Test func aScriptURLUnderANameWithACapitalIsRefusedForItsValue() {
  let line = #line + 1
  let link = G(attributes: [Attribute(name: "xlinkHref", value: "javascript:x")], children: [])
  #expect(
    missingRefusal(
      link, line: line,
      holding:
        "write it as \"xlink:href\"; the value is refused too, \"javascript:x\": a browser"
    ) == nil)
  #expect(link.render().html == "<g></g>")
}

/// Judged for the element that takes it, and once: what the name's init says for no element is not said beside it.
@Test func aNameRefusedAsWrittenIsRefusedOnceInItsElementsWords() {
  let line = #line + 1
  let col = Col(attributes: [Attribute(name: "aria-Label", value: "Total")])
  #expect(
    col.check().map(\.withValue) == [
      "AcceptanceTests/AttributeTests.swift:\(line): col: Col's attributes give aria-Label, but ARIA in HTML allows Col no role or aria-* attribute"
    ])
  let place = #line + 1
  let div = Div(attributes: [Attribute(name: "aria-a b", value: "x")], children: [])
  #expect(
    div.check().map(\.withValue) == [
      "AcceptanceTests/AttributeTests.swift:\(place): div: Attribute name \"aria-a b\": a name holds no space, quote, \"<\", \">\", \"/\", \"=\", control character or noncharacter; write it as the parser reads it"
    ])
}

@Test func aDataNameWithACapitalIsRefusedAndLeftOut() {
  let line = #line + 1
  let div = Div(dataset: [DataAttribute(name: "userId", value: "7")], children: [])
  #expect(missingRefusal(div, line: line, holding: "give the part after data-") == nil)
  #expect(div.render().html == "<div></div>")
}

@Test func aDataNameHtmxReadsAsATypedAttributeIsRefused() {
  let line = #line + 1
  let div = Div(dataset: [DataAttribute(name: "hx-post", value: "/x")], children: [])
  #expect(missingRefusal(div, line: line, holding: "which htmx reads as hx-post") == nil)
}

@Test func anHtmxEventHandlerThroughAttributesIsRefused() {
  let line = #line + 1
  let button = Button(attributes: [Attribute(name: "hx-on:click", value: "go()")], children: [])
  // Hx takes no hx-on*, so the fix is a Script file alone, with the listener it adds.
  #expect(
    missingRefusal(
      button, line: line,
      ending:
        "Button's attributes give hx-on:click, an event handler, which runs inline script: use a Script file, which adds the listener: addEventListener(\"click\", …)"
    ) == nil)
}

@Test func anAttributeTheElementLeavesOutByADecisionIsRefused() {
  let line = #line + 1
  let option = Option(attributes: [Attribute(name: "label", value: "x")], text: "x")
  #expect(
    missingRefusal(
      option, line: line,
      ending:
        "Option's attributes give label, which TypedHTML decides for Option: the option's text is its label: give it as text:"
    ) == nil)
}

@Test func anAttributeWhoseParameterLabelDiffersIsRefusedNamingTheLabel() {
  let line = #line + 1
  let meta = Meta(content: "30", attributes: [Attribute(name: "http-equiv", value: "refresh")])
  #expect(
    missingRefusal(
      meta, line: line,
      ending:
        "Meta's attributes give http-equiv, which TypedHTML decides for Meta: pass it as httpEquiv:"
    ) == nil)
}

@Test func aGlobalAttributeTheTypeLeavesOutIsRefusedNamingWhereItGoes() {
  let line = #line + 1
  let head = Head(attributes: [Attribute(name: "title", value: "x")], title: "Home", children: [])
  #expect(
    missingRefusal(
      head, line: line,
      ending:
        "Head's attributes give title, which TypedHTML decides for Head: it would read as the page's title: give that as Head(title:)"
    ) == nil)
}

@Test func anUntypedHtmxAttributeGoesThroughAttributes() {
  #expect(
    Div(attributes: [Attribute(name: "hx-ext", value: "sse")], children: []).render().html
      == #"<div hx-ext="sse"></div>"#)
}

@Test func aClassReadsAsItsName() {
  // A kit reads it to refuse a page's class in its own namespace.
  let page: [Class] = ["card", "cui-btn"]
  #expect(page.map(\.name).filter { $0.hasPrefix("cui-") } == ["cui-btn"])
}

@Test func aLanguageTagIsWrittenAsGivenFromALiteralOrAnInterpolation() {
  let region = "TW"
  #expect(
    Span(lang: "zh-Hant-\(region)", children: ["你好"]).render().html
      == #"<span lang="zh-Hant-TW">你好</span>"#)
  #expect(
    Document(lang: "en", head: Head(title: "x"), body: Body()).render().html
      == #"<!DOCTYPE html><html lang="en"><head><meta charset="utf-8"><title>x</title></head><body></body></html>"#
  )
}

@Test func everyWellFormedShapeOfALanguageTagIsTaken() {
  let tags: [LanguageTag] = ["de", "es-419", "sgn-BE-FR", "x-private", "i-klingon", "en-GB-oed"]
  #expect(
    tags.map { Span(lang: $0, children: []).render().html } == [
      #"<span lang="de"></span>"#, #"<span lang="es-419"></span>"#,
      #"<span lang="sgn-BE-FR"></span>"#, #"<span lang="x-private"></span>"#,
      #"<span lang="i-klingon"></span>"#, #"<span lang="en-GB-oed"></span>"#,
    ])
}

@Test func anEmptyLanguageTagIsRefusedAtTheDocument() {
  let line = #line + 1
  let document = Document(lang: "", head: Head(title: "x"), body: Body())
  #expect(
    missingRefusal(
      document, line: line,
      holding:
        #"LanguageTag "": a language tag is BCP 47's: subtags of 1 to 8 ASCII letters or digits joined by "-", the first of letters, such as "en" or "zh-Hant-TW""#
    ) == nil)
}

@Test func aMalformedLanguageTagIsRefusedAtTheElement() {
  let line = #line + 1
  let p = P(lang: "en_US", children: [])
  #expect(
    missingRefusal(p, line: line, holding: #"LanguageTag "en_US": a language tag is BCP 47's"#)
      == nil)
}

@Test func aKitExtendsThePagesIDWithoutReadingIt() {
  let email: ID = "email"
  let error = email.extended(by: "-error")
  let field = Div(children: [
    Input(name: "email", id: email, aria: ARIA(describedby: [error])),
    P(id: error, children: ["Required"]),
  ])
  #expect(
    field.render().html
      == #"<div><input name="email" id="email" aria-describedby="email-error"><p id="email-error">Required</p></div>"#
  )
  #expect(field.check().isEmpty)
  #expect(email.extended(by: "-option-\(2)") == "email-option-2")
}

@Test func anIDExtendedFromAnEmptyIDIsRefused() {
  let page: ID = ""
  let line = #line + 1
  let div = Div(id: page.extended(by: "-help"))
  #expect(missingRefusal(div, line: line, holding: "ID \"\": an id is one token") == nil)
}

@Test func anIDExtendedByASuffixWithASpaceIsRefused() {
  let page: ID = "email"
  let line = #line + 1
  let div = Div(id: page.extended(by: " help"))
  #expect(missingRefusal(div, line: line, holding: "ID \" help\": an id is one token") == nil)
  #expect(div.render().html == #"<div id="email help"></div>"#)
}

/// The part refused is named at its own line; the whole is not refused again at the element's, inside the kit.
@Test func anIDExtendedFromARefusedOneIsRefusedOnce() {
  let page: ID = "a b"
  let named = page.named("Field id", fileID: "Pages/Home.swift", line: 12)
  let p = P(id: named.extended(by: "-help"), children: [], fileID: "Kit/Field.swift", line: 30)
  #expect(
    p.check().map(\.withValue) == [
      #"Pages/Home.swift:12: p#a b-help: Field id: ID "a b": an id is one token, not empty and without whitespace; write it as one word such as "email-field"; an id made of a row's key is ("row-" as ID).extended(byKey: key)"#
    ])
}

/// Named after it was extended, it is refused under that name, at the line the name gives, and its part is not told
/// beside it.
@Test func anIDNamedAfterItWasExtendedIsRefusedUnderItsName() {
  let page: ID = "a b"
  let help = page.extended(by: "-help").named("Field help", fileID: "Pages/Home.swift", line: 12)
  #expect(
    P(id: help, children: []).check().map(\.withValue) == [
      #"Pages/Home.swift:12: p#a b-help: Field help: ID "a b-help": an id is one token, not empty and without whitespace; write it as one word such as "email-field"; an id made of a row's key is ("row-" as ID).extended(byKey: key)"#
    ])
}

@Test func aDataNameStartingWithDataIsRefused() {
  let line = #line + 1
  let div = Div(dataset: [DataAttribute(name: "data-id", value: "7")], children: [])
  #expect(missingRefusal(div, line: line, holding: "give the part after data-") == nil)
}

@Test func aDataNameHtmxReadsAsAnEventHandlerIsRefused() {
  let line = #line + 1
  let div = Div(dataset: [DataAttribute(name: "hx-on-click", value: "x")], children: [])
  // Hx takes no hx-on*, so the fix is a Script file, not hx:.
  #expect(
    missingRefusal(
      div, line: line,
      ending:
        "Div's dataset gives data-hx-on-click, which htmx reads as hx-on-click, an event handler, which runs inline script: use a Script file, which adds the listener: addEventListener(\"click\", …)"
    ) == nil)
}

@Test func aLanguageSubtagOfEightCharactersIsTaken() {
  #expect(
    Span(lang: "en-x-private1", children: []).render().html
      == #"<span lang="en-x-private1"></span>"#,
    "a subtag holds 1 to 8 characters")
}

/// An element ARIA in HTML allows no aria-* takes no `hx:` either, so an htmx name's refusal does not send the
/// caller to it.
@Test func anHtmxNameOnAnElementWithoutHxIsRefusedWithoutNamingHx() {
  let line = #line + 1
  let col = Col(attributes: [Attribute(name: "hx-get", value: "/x")])
  #expect(
    missingRefusal(
      col, line: line,
      ending:
        "Col's attributes give hx-get, but Col takes no htmx attributes") == nil)
}
