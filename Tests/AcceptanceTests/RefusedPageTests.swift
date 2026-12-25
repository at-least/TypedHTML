import Foundation
import Testing
@_spi(Raw) import TypedHTML

// Decision 53: a page holding every kind of refusal, as data can hold, is written and checked, and the process goes
// on. eachWordingOfARefusalIsReachedByThePageOrByATestNamedForIt (SourceRulesTests) says which refusals of
// Sources/TypedHTML the page reaches, and holds it to them by reading `wanted` and `wantedInLog`; the wordings
// Sources/AttributeRules chooses among are held by AttributeTests, HxTests and LintTests.

private struct Thread: FlowPart {
  var content: [any Flow] { [Div(children: [Thread()], fileID: place, line: 9)] }
}

private struct Card: FlowPart {
  let title: Words

  var content: [any Flow] {
    [
      KitRefusal("Card: a card holds one heading: give it one title", fileID: place, line: 8),
      H2(children: [title.named("Card title", fileID: place, line: 7)]),
    ]
  }
}

/// The file each element of the page says it is written in, at a line of its own.
private let place: StaticString = "Pages/Home.swift"

/// What an element's values are refused for.
private func values(_ blank: Words, _ slug: String, _ number: Double) -> [any Flow] {
  [
    Div(
      id: "album-\(slug)", class: ["two words"], title: blank,
      aria: ARIA(label: blank, fileID: place, line: 10),
      dataset: [
        DataAttribute(name: "Wide", value: blank, fileID: place, line: 11),
        DataAttribute(name: "plan", value: "a"), DataAttribute(name: "plan", value: "b"),
        DataAttribute(name: "hx-get", value: "/x"),
      ],
      attributes: [
        Attribute(name: "on click", value: "x", fileID: place, line: 12),
        Attribute(name: "xData", value: "x", fileID: place, line: 13),
        Attribute(name: "onclick", value: "x"), Attribute(name: "x-data", value: "a"),
        Attribute(name: "x-data", value: "b"), Attribute(name: "ping", value: "javascript:x"),
      ],
      children: ["" as Words, "\(blank) - Acme" as Words], fileID: place, line: 14),
    P(children: [
      Img(alt: .text(blank), src: "javascript:x", fileID: place, line: 15),
      Input(name: "", id: "\(slug)", hidden: true, fileID: place, line: 16),
      Button(
        command: .custom(slug), formaction: "", children: ["Save"], fileID: place, line: 17),
      Raw(reason: blank, html: "<x-badge></x-badge>", fileID: place, line: 18),
    ]),
    SVG(
      viewBox: ViewBox(minX: number, minY: number, width: number, height: number),
      width: .number(number),
      fill: .url("\(slug)"), children: [Rect(width: number, height: 1, fileID: place, line: 19)],
      fileID: place, line: 20),
    KitRefusal(
      "Card title", value: slug, rule: "longer than a card shows: shorten it", fileID: place,
      line: 21),
  ]
}

private func triggers(_ slug: String) -> [HxTrigger] {
  [
    HxTrigger(.custom(slug), fileID: place, line: 30),
    HxTrigger(.custom("every"), fileID: place, line: 31),
    HxTrigger(.click, filter: " ", fileID: place, line: 32),
    HxTrigger(.click, filter: "x/2", fileID: place, line: 33),
    HxTrigger(.click, filter: "a]", fileID: place, line: 34),
    HxTrigger(.click, from: .element(.inherit), fileID: place, line: 35),
    HxTrigger(.click, target: "(\(slug))", fileID: place, line: 36),
    HxTrigger(.click, target: "a/\(slug)", fileID: place, line: 37),
    HxTrigger(.click, target: "tr:not(.a) \(slug)", fileID: place, line: 38),
    HxTrigger(
      .click, delay: .microseconds(1500), throttle: .seconds(2_147_484), fileID: place, line: 39),
    .every(.zero, fileID: place, line: 40), .raw("click from:next", fileID: place, line: 41),
    HxTrigger(.click, from: .element(.css("\(slug),body")), fileID: place, line: 42),
    HxTrigger(.click, from: .element(.closest("form,\(slug)")), fileID: place, line: 43),
  ]
}

/// What an `Hx` and its values are refused for.
private func htmx(_ blank: Words, _ slug: String) -> [any Flow] {
  let first = Hx(
    request: .get("javascript:x"), target: .inherit,
    swap: HxSwap(
      .innerHTML, swapDelay: .seconds(-1), scroll: .topOf("\(slug)"), show: .bottomOf("#"),
      fileID: place, line: 50),
    trigger: triggers(slug), confirm: blank, disabledElt: [.this, .find("a")],
    include: [
      .css("closest tr"), .css("next"), .css("previous"), .css("inherit"), .css("#list"),
      .css("[title='\(slug),inherit,<']"), .closest("<\(slug)/>"),
    ],
    params: .only([]), swapOOB: .byID(.outerHTML),
    disinherit: .only([]), fileID: place, line: 51)
  let second = Hx(
    confirm: "Sure?", params: .not([]), sync: HxSync(.css("tr:hover")),
    swapOOB: .bySelector(.beforeend, "#log"), fileID: place, line: 52)
  return [
    Div(hx: first, children: [], fileID: place, line: 53),
    Section(
      id: "jobs",
      hx: second.confirming("Delete?", fileID: place, line: 54)
        .swappingOOB(.replace, fileID: place, line: 55), children: [], fileID: place, line: 56),
    Aside(hx: Hx(preserve: true), children: [], fileID: place, line: 57),
    Aside(id: "2026", hx: Hx(preserve: true), children: [], fileID: place, line: 58),
    Aside(
      id: "feed", hx: Hx(swapOOB: .replace, preserve: true), children: [], fileID: place, line: 59),
    Aside(
      id: "log", hx: Hx(swapOOB: .byID(.delete), preserve: true), children: [], fileID: place,
      line: 99),
    Aside(
      id: "toast", hx: Hx(preserve: true).swappingOOB(.replace, fileID: place, line: 102),
      children: [], fileID: place, line: 103),
    Aside(
      id: "news", hx: Hx(preserve: true).swappingOOB(.byID(.delete), fileID: place, line: 104),
      children: [], fileID: place, line: 105),
  ]
}

/// What the page check refuses of a link, a control and their labels.
private func controls() -> [any Flow] {
  [
    P(children: [
      A(
        href: "#nowhere", children: [A(href: "/", children: [], fileID: place, line: 60)],
        fileID: place, line: 61),
      Label(for: "none", children: [Input(fileID: place, line: 62)], fileID: place, line: 63),
      Label(children: ["Size", Input(), Select(options: [], fileID: place, line: 64)]),
      Button(aria: ARIA(hidden: true), children: ["Save"], fileID: place, line: 65),
      Textarea(text: "", fileID: place, line: 66), Button(children: [], fileID: place, line: 67),
      Label(children: [Textarea(text: "", fileID: place, line: 68)], fileID: place, line: 69),
      A(href: "/", children: ["Home", Span(tabindex: 0, children: [], fileID: place, line: 90)]),
      Button(children: ["Save", Button(children: ["Undo"], fileID: place, line: 91)]),
    ])
  ]
}

/// What it refuses of a role and of the `aria-*` beside one.
private func roles() -> [any Flow] {
  [
    P(children: [
      Input(
        type: .hidden, role: .button, aria: ARIA(label: "Id"), fileID: place, line: 70),
      Button(role: .heading, children: ["Jobs"], fileID: place, line: 71),
      Br(aria: ARIA(label: "gap"), fileID: place, line: 72),
      Span(aria: ARIA(label: "Status"), children: [], fileID: place, line: 73),
      Button(aria: ARIA(checked: .true), children: ["Save"], fileID: place, line: 74),
      SVG(aria: ARIA(checked: .true), children: [], fileID: place, line: 75),
      Abbr(aria: ARIA(label: "Id"), children: ["ID"], fileID: place, line: 76),
    ])
  ]
}

/// What it refuses of what stands where.
private func structures() -> [any Flow] {
  [
    Main(children: []), Main(children: [], fileID: place, line: 80),
    Section(children: [Main(hidden: true, children: [], fileID: place, line: 81)]),
    Div(id: "row", children: []), Div(id: "row", children: [], fileID: place, line: 82),
    Address(children: [
      Section(children: [], fileID: place, line: 92),
      H2(children: ["Offices"], fileID: place, line: 93),
    ]),
    P(children: [
      Img(alt: .text("Logo"), fileID: place, line: 83),
      Picture(
        sources: [ImageSource(srcset: "/a.avif"), ImageSource(srcset: "/a.webp")],
        img: Img(alt: .text("Logo"), src: "/a.png"), fileID: place, line: 84),
      Video(
        resource: .src("/a.mp4"),
        tracks: [
          Track(
            src: "/a.vtt", attributes: [Attribute(name: "default", value: nil)], fileID: place,
            line: 89),
          Track(
            src: "/b.vtt",
            attributes: [
              Attribute(name: "default", value: nil), Attribute(name: "srclang", value: "en"),
            ]),
        ], fileID: place, line: 85),
    ]),
    Table(
      colgroups: [Colgroup(cols: [Col()])],
      rows: .rows([
        Tr(cells: [
          Th(scope: .rowgroup, children: [], fileID: place, line: 86),
          Th(scope: .colgroup, children: [], fileID: place, line: 87),
        ])
      ])),
    Form(action: " ", children: [], fileID: place, line: 94),
    Fieldset(children: [
      Input(
        autocomplete: .field(.email, section: "a b"), type: .number, aria: ARIA(label: "Email"),
        fileID: place, line: 95),
      Textarea(
        autocomplete: .field(.name, contact: .work), aria: ARIA(label: "Name"), text: "",
        fileID: place, line: 96),
      Select(
        autocomplete: .field(.username, webauthn: true), aria: ARIA(label: "User"),
        options: [Option(text: "ann")], fileID: place, line: 97),
      Input(autocomplete: .on, type: .hidden, fileID: place, line: 98),
      Input(
        autocomplete: .field(.bday), type: .week, aria: ARIA(label: "Week"), fileID: place,
        line: 100),
      Input(
        autocomplete: .field(.streetAddress), type: .text, aria: ARIA(label: "Street"),
        fileID: place, line: 101),
    ]),
    (0..<130).reduce(Div(children: [])) { inner, _ in
      Div(children: [inner], fileID: place, line: 88)
    },
  ]
}

private func page(_ blank: Words, _ slug: String, _ number: Double) -> Document {
  Document(
    lang: "not a tag",
    head: Head(
      title: blank,
      children: [
        Base(href: "/"), Base(href: "/a/", fileID: place, line: 2),
        InlineScript(
          reason: blank, source: "<!--<script></script></noscript>", fileID: place, line: 3),
        Style(source: "</style></noscript>", fileID: place, line: 4),
      ], fileID: place, line: 5),
    body: Body(
      children: values(blank, slug, number) + htmx(blank, slug) + controls() + roles()
        + structures() + [Card(title: blank), Thread()], fileID: place, line: 6), fileID: place,
    line: 1)
}

@Test(.timeLimit(.minutes(1))) func aPageHoldingEveryRefusalIsWrittenAndChecked() {
  let refused = page("", "a b", .nan)
  let rendered = refused.render()
  let html = rendered.html
  #expect(html.hasPrefix("<!DOCTYPE html>"))
  #expect(html.hasSuffix("</body></html>"))
  #expect(!html.contains("on click"))
  #expect(!html.contains("onclick"))
  #expect(!html.contains("data-Wide"))
  #expect(!html.contains("javascript:"))
  #expect(!html.contains("<!--"))
  let found = refused.check()
  #expect(
    found.map(\.withValue)
      == wanted.map {
        "Pages/Home.swift:" + $0.replacingOccurrences(of: " | ", with: ": ")
      })
  let parts = wanted.map { $0.components(separatedBy: " | ") }
  #expect(found.map(\.path) == parts.map { $0[1] })
  #expect(found.map(\.fix) == parts.map { $0.count > 3 ? $0[3] : "" })
  // The render returns each init's refusal, at its line, which a site logs, the value left out (decision 61); the
  // check returns them with their paths.
  let ofInits = found.filter(\.fix.isEmpty).map { "\($0.line): \($0.rule)" }
  #expect(
    rendered.refusals.filter { $0.fileID != "Thread" }.map { "\($0.line): \($0.rule)" }.sorted()
      == ofInits.sorted())
  let logged = rendered.refusals.map(\.description)
  #expect(
    logged.filter { !$0.hasPrefix("Pages/Home.swift:") }
      == wantedInLog.map { $0.replacingOccurrences(of: " | ", with: ": ") })
  for text in [
    "Words are empty or whitespace", "ID: an id is one token", "Hx confirm: Words are empty",
    "Pages/Home.swift:7: Card title: Words are empty", "Card: a card holds one heading",
    "Rect width: give a finite number",
  ] {
    #expect(logged.contains { $0.contains(text) }, "no refusal holding \(text) in \(logged)")
  }
}

@Test func aPageWithNothingRefusedRendersNoRefusal() {
  let page = Document(
    lang: "en", head: Head(title: "Albums"),
    body: Body(children: [Div(id: "album-a", class: ["wide"], children: ["Albums"])]))
  #expect(page.render().refusals == [])
}

@Test(.timeLimit(.minutes(1))) func aPartThatContainsItselfIsWrittenToTheCapAndRefused() {
  // The Div, then a Thread and its div a level each: 65 divs to the cap.
  let html = Div(children: [Thread()]).render().html
  #expect(html == String(repeating: "<div>", count: 65) + String(repeating: "</div>", count: 65))
  let found = Div(children: [Thread()]).check().map(\.withValue)
  #expect(found.count == 1, "check() found \(found)")
  #expect(found.first?.contains("Thread contains itself") == true, "check() found \(found)")
}

@Test func aPartBelowAsManyElementsAsThePageTakesIsRefusedWithAListAsTheFix() {
  let nested = (1..<128).reduce(Div(children: [Card(title: "Plan")], fileID: place, line: 1)) {
    inner, _ in Div(children: [inner], fileID: place, line: 1)
  }
  #expect(
    nested.check().map(\.withValue) == [
      "Pages/Home.swift:1: div (Pages/Home.swift:1) > div (Pages/Home.swift:1) > div (Pages/Home.swift:1) > … > div (Pages/Home.swift:1) > div (Pages/Home.swift:1) > div (Pages/Home.swift:1) > Card: nested deeper than 128 elements and parts: a page nests tens of elements: build the deep levels as a list of siblings"
    ])
}

/// What `check()` says of the page, whole and in its order, each after "Pages/Home.swift:": the line, the path, the rule and
/// the fix, with " | " for the ": " between two. An init's refusal has its fix in its rule.
private let wanted = [
  "9 | html (Pages/Home.swift:1) > body (Pages/Home.swift:6) > Thread > … > div (Pages/Home.swift:9) > Thread > div (Pages/Home.swift:9) > Thread | nested deeper than 128 elements and parts | Thread contains itself; give its content a case that holds no Thread",
  #"1 | html | LanguageTag "not a tag": a language tag is BCP 47's: subtags of 1 to 8 ASCII letters or digits joined by "-", the first of letters, such as "en" or "zh-Hant-TW""#,
  #"5 | head | Words "" are empty or whitespace: words name something, so write them, or leave out the parameter or child they stand in"#,
  "2 | head > base:nth-of-type(2) | a second <base> | keep one base element",
  #"3 | head > script | Words "" are empty or whitespace: words name something, so write them, or leave out the parameter or child they stand in"#,
  #"3 | head > script | InlineScript source holds "<!--", which ends or changes the script element: write its "<" as \x3C in a string (\u003C in JSON)"#,
  #"3 | head > script | InlineScript source holds "<script", which ends or changes the script element: write its "<" as \x3C in a string (\u003C in JSON)"#,
  #"3 | head > script | InlineScript source holds "</script", which ends or changes the script element: write its "<" as \x3C in a string (\u003C in JSON)"#,
  #"3 | head > script | InlineScript source holds "</noscript", which ends a noscript around the script element: write its "<" as \x3C in a string (\u003C in JSON)"#,
  #"4 | head > style | Style source holds "</style", which ends the element: write its "<" as \3C in CSS"#,
  #"4 | head > style | Style source holds "</noscript", which ends a noscript around the style element: write its "<" as \3C in CSS"#,
  #"21 | body | Card title "a b": longer than a card shows: shorten it"#,
  "8 | body | Card: a card holds one heading: give it one title",
  #"12 | body > div#album-a b | Attribute name "on click": a name holds no space, quote, "<", ">", "/", "=", control character or noncharacter; write it as the parser reads it"#,
  #"13 | body > div#album-a b | Attribute name "xData": the HTML parser lowers a name (and gives SVG's its capitals back) and reads this one as "xdata", which TypedHTML knows as no attribute's: look its spelling up, and write it so only where that is the name, as of one that a script of the page reads"#,
  "14 | body > div#album-a b | Div's attributes give onclick, an event handler, which runs inline script: use htmx (hx:) or a Script file",
  "14 | body > div#album-a b | Div's attributes give x-data twice: give it once",
  #"14 | body > div#album-a b | Div's attributes give ping "javascript:x": a browser runs a javascript: address as script in the page: judge an address from data before giving it to the attribute, letting pass the schemes the page means (https:, http:, mailto:), and leave the attribute out otherwise; what a click runs goes in a Script file"#,
  #"11 | body > div#album-a b | DataAttribute name "Wide": give the part after data-, in lowercase ASCII letters, digits, "-", "_" or ".""#,
  #"11 | body > div#album-a b | Words "" are empty or whitespace: words name something, so write them, or leave out the parameter or child they stand in"#,
  "14 | body > div#album-a b | Div's dataset gives data-plan twice: give it once",
  "14 | body > div#album-a b | Div's dataset gives data-hx-get, which htmx reads as hx-get: pass it as hx: Hx(…)",
  #"14 | body > div#album-a b | ID "album-a b": an id is one token, not empty and without whitespace; write it as one word such as "email-field"; an id made of a row's key is ("row-" as ID).extended(byKey: key)"#,
  #"14 | body > div#album-a b | Class "two words": a Class is one class name; write each as its own value, as in ["card", "wide"]"#,
  #"14 | body > div#album-a b | Words "" are empty or whitespace: words name something, so write them, or leave out the parameter or child they stand in"#,
  #"10 | body > div#album-a b | Words "" are empty or whitespace: words name something, so write them, or leave out the parameter or child they stand in"#,
  #"14 | body > div#album-a b | Words "" are empty or whitespace: words name something, so write them, or leave out the parameter or child they stand in"#,
  #"14 | body > div#album-a b | Words " - Acme" hold Words that are empty or whitespace: write those words, or leave them out of the interpolation"#,
  "14 | body > div#album-a b | aria-label on <div> of role generic | WAI-ARIA prohibits it on role generic: drop it, or give the element a role that takes it",
  #"15 | body > p:nth-of-type(1) > img | Words "" are empty or whitespace: words name something, so write them, or leave out the parameter or child they stand in"#,
  #"15 | body > p:nth-of-type(1) > img | URLValue "javascript:x": a browser runs a javascript: address as script in the page: judge an address from data before making it a URLValue, letting pass the schemes the page means (https:, http:, mailto:), and write its text without a link otherwise; what a click runs goes in a Script file"#,
  #"16 | body > p:nth-of-type(1) > input#a b | FormName "": a form control's name is not empty and not isindex; write the name its form submits, such as "email""#,
  #"16 | body > p:nth-of-type(1) > input#a b | ID "a b": an id is one token, not empty and without whitespace; write it as one word such as "email-field"; an id made of a row's key is ("row-" as ID).extended(byKey: key)"#,
  #"17 | body > p:nth-of-type(1) > button | ButtonCommand.custom("a b"): a custom command begins with "--", as in "--save-draft", and holds no whitespace"#,
  #"17 | body > p:nth-of-type(1) > button | Button formaction "": it is blank, where HTML takes no blank URL: give its address, or leave formaction: out to send the form to its own action:"#,
  #"18 | body > p:nth-of-type(1) > Raw | Words "" are empty or whitespace: words name something, so write them, or leave out the parameter or child they stand in"#,
  #"20 | body > svg | ID "a b": an id is one token, not empty and without whitespace; write it as one word such as "email-field"; an id made of a row's key is ("row-" as ID).extended(byKey: key)"#,
  "20 | body > svg | SVG width nan: give a finite number",
  "20 | body > svg | SVG viewBox minX nan: give a finite number",
  "20 | body > svg | SVG viewBox minY nan: give a finite number",
  "20 | body > svg | SVG viewBox width nan: give a finite number",
  "20 | body > svg | SVG viewBox height nan: give a finite number",
  "19 | body > svg > rect | Rect width nan: give a finite number",
  "51 | body > div:nth-of-type(2) | Hx: .inherit names what an ancestor's list names, so it stands only in include, indicator or disabledElt",
  "51 | body > div:nth-of-type(2) | Hx disabledElt: htmx takes .this alone, not in a list: give it alone or name the element",
  #"51 | body > div:nth-of-type(2) | HxSelector.css("closest tr") starts with htmx's keyword closest: use .closest"#,
  #"51 | body > div:nth-of-type(2) | HxSelector.css("next") starts with htmx's keyword next: use .next or .nextSibling"#,
  #"51 | body > div:nth-of-type(2) | HxSelector.css("previous") starts with htmx's keyword previous: use .previous or .previousSibling"#,
  #"51 | body > div:nth-of-type(2) | HxSelector.css("inherit") starts with htmx's keyword inherit: use .inherit, which stands only in include, indicator or disabledElt"#,
  ##"51 | body > div:nth-of-type(2) | HxSelector.css("#list") names one id: use .id with that id, the ID the element's id takes"##,
  ##"51 | body > div:nth-of-type(2) | HxSelector.css("[title=\'a b,inherit,<\']"): htmx counts each "<" and each "/>" in its strings among the marks that it puts around a selector, and splits it, or the list that it stands in, at another comma: write them as CSS's escapes, as in .css(#"[title='a \00003c\000020b']"#) for the title "a < b" and .css(#"[title='a\00002f>b']"#) for the title "a/>b""##,
  ##"51 | body > div:nth-of-type(2) | HxSelector.css("[title=\'a b,inherit,<\']") holds the word inherit between two commas, for which htmx adds what an ancestor's include names: give .inherit as an item of the list where that is meant, or, in a string, write a comma beside the word as CSS's escape, as in .css(#"[title='a\00002cinherit,b']"#) for the title "a,inherit,b""##,
  #"51 | body > div:nth-of-type(2) | CSSSelector "<a b/>": give the CSS alone, as in "form,fieldset": the "<" before a selector and the "/>" after it are htmx's marks, which are written for you where the selector needs them"#,
  #"51 | body > div:nth-of-type(2) | URLValue "javascript:x": a browser runs a javascript: address as script in the page: judge an address from data before making it a URLValue, letting pass the schemes the page means (https:, http:, mailto:), and write its text without a link otherwise; what a click runs goes in a Script file"#,
  "51 | body > div:nth-of-type(2) | Hx params: .only([]) includes no parameter: use .noParams",
  "51 | body > div:nth-of-type(2) | Hx swapOOB: .byID(.outerHTML) is htmx's true: write .replace",
  #"51 | body > div:nth-of-type(2) | Hx confirm: Words "" are empty or whitespace: words name something, so write them, or leave out the parameter or child they stand in"#,
  "50 | body > div:nth-of-type(2) | htmx timing -1.0 seconds: give a duration of zero or more",
  ##"50 | body > div:nth-of-type(2) | HxSwap scroll: selector "a b": htmx splits hx-swap at each space: give a selector holding none, such as the element's id ("#results"), a class or "main>form""##,
  ##"50 | body > div:nth-of-type(2) | CSSSelector "#": give the selector, as in "tr""##,
  #"30 | body > div:nth-of-type(2) | HxEvent.custom("a b"): an event name holds no whitespace, comma, "[", "/" or quote, which htmx reads as the name's end or a string's start: dispatch the event under a name without them, such as "cart:updated"; give a filter as HxTrigger(_:filter:)"#,
  #"31 | body > div:nth-of-type(2) | HxEvent.custom("every"): htmx reads every as a poll, not an event: write HxTrigger.every(_:), or dispatch the event under another name"#,
  #"32 | body > div:nth-of-type(2) | HxTrigger filter " ": it is empty or whitespace: write the condition, such as "this.value!==''", or leave filter: out"#,
  ##"33 | body > div:nth-of-type(2) | HxTrigger filter "x/2": htmx starts a string at a quote and at a "/", a division's too, and reads what follows as its text up to the next: close it, write a division as a multiplication (event.clientX*0.5>1) and a "/" inside a regular expression's brackets as \/ (/[\/]/), which a Swift literal writes "\\/" or #"\/"#, or test the condition in a Script file"##,
  ##"34 | body > div:nth-of-type(2) | HxTrigger filter "a]": it holds a "[" or a "]" with no partner, and htmx reads a filter to the "]" that closes it: give each bracket its partner, write one that is text in quotes, such as key==='[', or a "/" inside a regular expression's brackets as \/ (/[\/]/), which a Swift literal writes "\\/" or #"\/"#"##,
  "35 | body > div:nth-of-type(2) | HxTrigger from: .inherit names what an ancestor's list names, so it stands only in include, indicator or disabledElt",
  #"36 | body > div:nth-of-type(2) | HxTrigger selector "(a b)": begin it with an element's name, a class or an attribute selector: one that begins with "(" or "{", or with a string that holds either, htmx reads to its first ")" or "}""#,
  #"37 | body > div:nth-of-type(2) | HxTrigger selector "a/a b": htmx starts a string at a "/" outside quotes and at a quote with no partner, and reads what follows as its text: name the elements by a class, or by an attribute selector with its value in quotes, such as [id="a/b"]"#,
  #"38 | body > div:nth-of-type(2) | HxTrigger selector "tr:not(.a) a b": htmx reads a selector in parentheses, which one with a space or a comma needs, to its first ")" or "}": give each selector an HxTrigger of its own, or name the elements by a class"#,
  "39 | body > div:nth-of-type(2) | htmx timing 0.0015 seconds: htmx reads whole milliseconds; give a multiple of 1 ms",
  "39 | body > div:nth-of-type(2) | htmx timing 2147484.0 seconds: a browser's timer waits at most 2147483647 ms (about 24.8 days); give a shorter duration",
  "40 | body > div:nth-of-type(2) | HxTrigger.every(0.0 seconds) never fires, as htmx polls at an interval above zero alone: give it one of 1 ms or more",
  #"41 | body > div:nth-of-type(2) | HxTrigger.raw "click from:next": htmx reads a selector after from:next, the next trigger's text where none is written: write one after it, or the sibling as from:nextElementSibling"#,
  ##"42 | body > div:nth-of-type(2) | HxSelector.css("a b,body") in from: is split by htmx at its commas, one in brackets or in a string too, and a piece of it is then read as another: give each selector an HxTrigger of its own, or, where the comma stands in a string or a name, write it as CSS's escape, as in .css(#"[title='a\00002c\000020b']"#) for the title "a, b" and .css(#".a\00002c  b"#), with two spaces, for a b in an element of the class "a,""##,
  ##"43 | body > div:nth-of-type(2) | HxSelector.closest("form,a b") in from: is split by htmx at its commas, one in brackets or in a string too, and what follows one is read without closest: name the elements by a class, or, where the comma stands in a string or a name, write it as CSS's escape, as in .css(#"[title='a\00002c\000020b']"#) for the title "a, b" and .css(#".a\00002c  b"#), with two spaces, for a b in an element of the class "a,""##,
  "51 | body > div:nth-of-type(2) | Hx disinherit: .only([]) disinherits nothing: leave disinherit out",
  "53 | body > div:nth-of-type(2) | Div's hx gives swapOOB: .byID(.outerHTML) with no id: htmx swaps it for the element of the same id, and swaps nothing without one: give Div its id:, or name the element to swap with .bySelector",
  #"52 | body > section#jobs | HxSync selector "tr:hover": htmx splits hx-sync at each ":" and reads what follows the first as the strategy: name the element by an id, a class or an attribute that holds none"#,
  "52 | body > section#jobs | Hx params: .not([]) excludes no parameter: use .all",
  ##"52 | body > section#jobs | Hx swapOOB: .bySelector(.beforeend, _:)'s selector "#log" names one id: give this element that id as its id:, the ID that element's id takes, and write .byID(.beforeend)"##,
  #"54 | body > section#jobs | Hx confirming("Delete?"): this Hx already asks a question: give the question once, and leave confirm: out of the Hx"#,
  "55 | body > section#jobs | Hx swappingOOB: this Hx already gives a swap out of band: give the swap once, and leave swapOOB: out of the Hx",
  "57 | body > aside:nth-of-type(1) | Aside's hx gives preserve: true with no id: htmx keeps the page's element of the id that the reply's has, and keeps nothing without one: give Aside its id:, the same in the page and in the reply",
  ##"58 | body > aside#2026 | Aside's id "2026" stands beside hx: Hx(preserve: true), and CSS takes it for no name: htmx looks by "#" and the id as it is for the place of the element it keeps, finds none or another, and leaves the kept one after the page's body, where each later swap fails too: give an id of letters, digits, "-" and "_" that begins with a letter, as "player-1", the same in the page and in the reply; an id made of a row's key is ("player-" as ID).extended(byKey: key)"##,
  "59 | body > aside#feed | Aside's hx gives both preserve: true, by which htmx keeps the page's element of this id, and a swap out of band that puts this one in its place, and htmx then loses both: leave preserve: out to replace the page's; to keep the page's where it stands, leave this whole element out of the reply; only where it stands inside what the reply swaps in, leave out the swap alone, swapOOB: or the one that a kit's part adds",
  "99 | body > aside#log | Aside's hx gives both preserve: true, by which htmx keeps the page's element of this id, and a swap out of band that deletes it, and htmx deletes it: leave preserve: out to delete it, or leave this whole element out of the reply to keep it",
  "102 | body > aside#toast | Hx swappingOOB: preserve: true in the Hx given has htmx keep the page's element, and the part that takes this Hx is swapped out of band into that element's place, by which htmx loses both: leave preserve: true out of the Hx given for the reply, and the part replaces the page's element, or leave the swapped part out of the reply, and the page's element stays",
  "104 | body > aside#news | Hx swappingOOB: preserve: true in the Hx given has htmx keep the page's element, and the part that takes this Hx is swapped out of band to delete that element, which htmx does: leave preserve: true out of the Hx given for the reply, and the part deletes the page's element, or leave the swapped part out of the reply, and the page's element stays",
  "61 | body > p:nth-of-type(2) > a:nth-of-type(1) | <a href> with no accessible name | give it text, an Img of alt text, an SVG with an SVGTitle, or aria: ARIA(label: …)",
  "60 | body > p:nth-of-type(2) > a:nth-of-type(1) > a | <a> inside <a> | move the <a> out of the <a>",
  "60 | body > p:nth-of-type(2) > a:nth-of-type(1) > a | <a href> with no accessible name | give it text, an Img of alt text, an SVG with an SVGTitle, or aria: ARIA(label: …)",
  #"62 | body > p:nth-of-type(2) > label:nth-of-type(1) > input | <input> inside a <label> for another element "none" | move the <input> out of the label, or point the label's for: at it"#,
  "64 | body > p:nth-of-type(2) > label:nth-of-type(2) > select | a second labelable <select> inside one <label> | move the <select> out of the label: a label labels one control",
  #"65 | body > p:nth-of-type(2) > button:nth-of-type(1) | aria-hidden="true" on a focusable <button> | drop it, or take the element out of the focus order"#,
  "66 | body > p:nth-of-type(2) > textarea | <textarea> with no accessible name | write a Label(for: …, children: [...]) whose for: is the <textarea>'s id: (give it one if it has none), or give the <textarea> aria: ARIA(label: …), or hidden: true where the page never shows it",
  "67 | body > p:nth-of-type(2) > button:nth-of-type(2) | <button> with no accessible name | give it text, an Img of alt text, an SVG with an SVGTitle, or aria: ARIA(label: …)",
  "68 | body > p:nth-of-type(2) > label:nth-of-type(3) > textarea | <textarea> with no accessible name | its <label> at Pages/Home.swift:69 has no words, hidden ones aside: give that label text, or give the <textarea> aria: ARIA(label: …)",
  "90 | body > p:nth-of-type(2) > a:nth-of-type(2) > span | an element with tabindex inside <a> | move the <span> out of the <a>",
  "91 | body > p:nth-of-type(2) > button:nth-of-type(3) > button | interactive content inside <button> | move the <button> out of the <button>",
  "70 | body > p:nth-of-type(3) > input | role=button on <input> | ARIA in HTML allows <input> no role: drop role:",
  "70 | body > p:nth-of-type(3) > input | aria-label on <input> | ARIA in HTML allows <input> no aria-* attribute: drop it",
  "71 | body > p:nth-of-type(3) > button:nth-of-type(1) | role=heading on <button> | ARIA in HTML allows <button> only button, checkbox, combobox, gridcell, link, menuitem, menuitemcheckbox, menuitemradio, option, radio, separator, slider, switch, tab, treeitem: use one, or another element",
  "72 | body > p:nth-of-type(3) > br | aria-label on <br> | ARIA in HTML allows <br> only aria-hidden: drop it",
  "73 | body > p:nth-of-type(3) > span | aria-label on <span> of role generic | WAI-ARIA prohibits it on role generic: drop it, or give the element a role that takes it",
  "74 | body > p:nth-of-type(3) > button:nth-of-type(2) | aria-checked on <button> of role button | role button does not support it: drop it, or give the element a role that does",
  "75 | body > p:nth-of-type(3) > svg | aria-checked on <svg>, which has no role | only global aria-* attributes stand here: drop it, or give the element a role that takes it",
  "76 | body > p:nth-of-type(3) > abbr | aria-label on <abbr> | ARIA in HTML prohibits naming <abbr>: put the text in its content, or use an element that is named",
  "80 | body > main:nth-of-type(2) | a second visible <main> | keep one main, or give the others hidden: true",
  "81 | body > section:nth-of-type(2) > main | <main> inside <section> | a main stands only in body, div or an unnamed form: move it out of the <section>",
  #"82 | body > div:nth-of-type(4) | id "row" written twice | give each element an id of its own, or build it from what makes the element unique"#,
  "92 | body > address > section | sectioning content inside <address> | move the <section> out of the <address>",
  "93 | body > address > h2 | heading content inside <address> | move the <h2> out of the <address>",
  "83 | body > p:nth-of-type(4) > img | <img> without src or srcset | give it src: or srcset:",
  #"84 | body > p:nth-of-type(4) > picture | <source> 1 is followed by another source but has no media or type, so the ones after it are never chosen | give it type:, or attributes: [Attribute(name: "media", value: …)]"#,
  "85 | body > p:nth-of-type(4) > video | a second default <track> of kind subtitles or captions in one <video> | mark one of them default",
  #"89 | body > p:nth-of-type(4) > video > track:nth-of-type(1) | <track> of kind subtitles without srclang | give it attributes: [Attribute(name: "srclang", value: "en")]"#,
  "86 | body > table > tr > th:nth-of-type(1) | <th scope=rowgroup> outside a row group | put its row in a Tbody, Thead or Tfoot, or give it scope: .row",
  "87 | body > table > tr > th:nth-of-type(2) | <th scope=colgroup> outside a column group | give the table a Colgroup over its column, or give it scope: .col",
  #"94 | body > form | Form action " ": it is blank, where HTML takes no blank URL: give its address, or leave action: out to send the form to the page itself"#,
  #"95 | body > fieldset > input:nth-of-type(1) | Autocomplete section: "a b" is not one word: give one that each control of the group has and no other does, as section: "blue", or leave section: out where the form has one group"#,
  "95 | body > fieldset > input:nth-of-type(1) | Input's autocomplete: .field(.email) on type: .number: HTML has that field in an Input of type .text, .search or .email, a Textarea or a Select: write it in one of those (type: .text with inputmode: .numeric keeps the keypad), or give the field that this control asks for; type: .hidden takes it too, for a value that the page gives and nobody types",
  "96 | body > fieldset > textarea | Autocomplete.field(.name, contact: .work): contact: stands with .tel and the fields of its parts, .email or .impp alone, and a browser reads nothing of the whole otherwise: leave contact: out",
  "97 | body > fieldset > select | Select's autocomplete: webauthn: true: a passkey is offered at an Input or a Textarea alone: leave webauthn: out",
  "98 | body > fieldset > input:nth-of-type(2) | Input's autocomplete: .on on type: .hidden: the user fills in no such input, and what stands there says what its value is: leave autocomplete: out, or write that, as .field(.transactionAmount)",
  "100 | body > fieldset > input:nth-of-type(3) | Input's autocomplete: .field(.bday) on type: .week: HTML has no field for an Input of that type: leave autocomplete: out",
  "101 | body > fieldset > input:nth-of-type(4) | Input's autocomplete: .field(.streetAddress) on type: .text: HTML has that field, of more than one line, in a Textarea or a Select: write a Textarea, or give .field(.addressLine1) in an Input of type .text, for the first line alone; type: .hidden takes it too, for a value that the page gives and nobody types",
  "88 | body > div:nth-of-type(5) > div > div | nested deeper than 128 elements: build the deep levels as a list of siblings; what children: holds is left out",
  #"7 | body > h2 | Card title: Words "" are empty or whitespace: words name something, so write them, or leave out the parameter or child they stand in"#,
  ##"61 | body > p:nth-of-type(2) > a:nth-of-type(1) | href "#nowhere" names an id no element has | give the element it means the id it names, percent-decoded, or link elsewhere"##,
  #"63 | body > p:nth-of-type(2) > label:nth-of-type(1) | for names id "none", which no element has | give the element it means that id, or drop the reference"#,
]

/// What the render says of the parts it left out, which a site logs: the place, the rule and the fix, as in `wanted`.
private let wantedInLog = [
  "Thread:0 | nested deeper than 128 elements and parts | check() names the path; build the deep levels as a list of siblings, and give a part that contains itself a case that holds none of it"
]
