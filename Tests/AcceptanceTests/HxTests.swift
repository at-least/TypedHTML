import Testing
import TypedHTML

@Test func aRequestWritesItsVerbAndURL() {
  #expect(
    Button(hx: Hx(request: .delete("/items/7")), children: []).render().html
      == #"<button hx-delete="/items/7"></button>"#)
}

@Test func aTargetByIDIsWrittenAsAnEscapedCSSIDSelector() {
  #expect(
    Div(hx: Hx(request: .get("/a"), target: .id("1st.row")), children: []).render().html
      == ##"<div hx-get="/a" hx-target="#\000031st\00002erow"></div>"##)
}

@Test func theExtendedSelectorsAreHtmxsWords() {
  #expect(
    Div(
      hx: Hx(
        target: .closest("tr"), indicator: [.inherit, .find(".spinner")],
        disabledElt: [.this], include: [.next("form input"), .previousSibling]),
      children: []
    ).render().html
      == #"<div hx-target="closest tr" hx-indicator="inherit, find .spinner" hx-disabled-elt="this" hx-include="next form input, previous"></div>"#
  )
}

@Test func aSwapWritesItsStyleThenItsModifiers() {
  #expect(
    Div(
      hx: Hx(
        swap: HxSwap(
          .outerHTML, transition: true, swapDelay: .milliseconds(100), settleDelay: .seconds(1),
          scroll: .bottomOf("#log"), show: .noScroll, focusScroll: false)),
      children: []
    ).render().html
      == #"<div hx-swap="outerHTML transition:true swap:100ms settle:1s scroll:#log:bottom show:none focus-scroll:false"></div>"#
  )
}

@Test func triggersAreCommaSeparatedWithTheirModifiers() {
  #expect(
    Input(
      name: "q",
      hx: Hx(
        request: .get("/search"),
        trigger: [
          HxTrigger(.input, changed: true, delay: .milliseconds(500)),
          HxTrigger(.custom("search-reset"), from: .element(.closest("form main"))),
          HxTrigger(.keyup, from: .document, queue: .noQueue), .every(.seconds(2)),
          .raw("click[ctrlKey]"),
        ])
    ).render().html
      == #"<input name="q" hx-get="/search" hx-trigger="input changed delay:500ms, search-reset from:closest (form main), keyup from:document queue:none, every 2s, click[ctrlKey]">"#
  )
}

/// Ten keys: the two or three of a dictionary written in no order often stand in key order by chance.
@Test func valsAndHeadersAreInKeyOrder() {
  let keys = (0..<10).map { "k\($0)" }
  let fields = Dictionary(uniqueKeysWithValues: keys.map { ($0, "x") })
  let json = "{" + keys.map { "&quot;\($0)&quot;:&quot;x&quot;" }.joined(separator: ",") + "}"
  #expect(
    Div(hx: Hx(vals: fields), children: []).render().html == "<div hx-vals=\"\(json)\"></div>")
  #expect(
    Div(hx: Hx(headers: fields), children: []).render().html
      == "<div hx-headers=\"\(json)\"></div>")
}

@Test func valsAndHeadersAreJSON() {
  #expect(
    Button(
      hx: Hx(
        request: .post("/save"), vals: ["draft": "true", "a\"b": "line\nnext"],
        headers: ["X-CSRF": "t0k"]),
      children: []
    ).render().html
      == #"<button hx-post="/save" hx-vals="{&quot;a\&quot;b&quot;:&quot;line\nnext&quot;,&quot;draft&quot;:&quot;true&quot;}" hx-headers="{&quot;X-CSRF&quot;:&quot;t0k&quot;}"></button>"#
  )
}

@Test func theRemainingAttributesWriteTheirValues() {
  #expect(
    Form(
      hx: Hx(
        select: "#result", confirm: "Delete it?", pushURL: .url("/done"), boost: false,
        params: .not(["secret", "token"]), sync: HxSync(.closest("form"), strategy: .queueLast)),
      children: []
    ).render().html
      == ##"<form hx-select="#result" hx-confirm="Delete it?" hx-push-url="/done" hx-boost="false" hx-params="not secret,token" hx-sync="closest form:queue last"></form>"##
  )
}

@Test func aBodyBoostsItsLinks() {
  #expect(
    Body(hx: Hx(pushURL: .true, boost: true), children: []).render().html
      == #"<body hx-push-url="true" hx-boost="true"></body>"#)
}

@Test func aCSSSelectorThatIsOneIDIsRefused() {
  let line = #line + 1
  let div = Div(hx: Hx(target: .css("#list")), children: [])
  #expect(
    missingRefusal(
      div, line: line,
      ending:
        ##"HxSelector.css("#list") names one id: use .id with that id, the ID the element's id takes"##
    ) == nil)
}

/// "#" names no id, so the fix is no `.id`: it is a selector that says nothing, as a blank one is.
@Test func aCSSSelectorOfAHashAloneIsRefusedAsNoSelector() {
  let line = #line + 1
  let div = Div(hx: Hx(target: .css("#"), select: "#", include: [.closest(" #")]), children: [])
  #expect(
    div.check().map(\.withValue)
      == ["#", " #", "#"].map {
        ##"AcceptanceTests/HxTests.swift:\##(line): div: CSSSelector "\##($0)": give the selector, as in "tr""##
      })
}

/// "#" and a scalar that extends it are one Character, and an id's selector all the same.
@Test func aCSSSelectorOfAnIDThatStartsWithACombiningScalarIsRefused() {
  let line = #line + 1
  let div = Div(hx: Hx(target: .css("#\u{301}a")), children: [])
  #expect(missingRefusal(div, line: line, holding: "names one id: use .id with that id") == nil)
}

private let noCaseSaysIt =
  ", which no case of HxSelector says: leave it out, and name an element of the page"

/// Each word that querySelectorAllExt and findAttributeTargets of htmx 2.0.11 read at a selector's start, alone and
/// before a space. `theWordsOfHxSelectorAreHtmxs` holds that each word a case writes is refused.
@Test(arguments: [
  ("this", ": use .this"), ("closest", ": use .closest"), ("find", ": use .find"),
  ("next", ": use .next or .nextSibling"), ("nextElementSibling", ": use .nextSibling"),
  ("previous", ": use .previous or .previousSibling"),
  ("previousElementSibling", ": use .previousSibling"),
  ("inherit", ": use .inherit, which stands only in include, indicator or disabledElt"),
  ("document", noCaseSaysIt), ("window", noCaseSaysIt), ("root", noCaseSaysIt),
  ("host", noCaseSaysIt), ("global", noCaseSaysIt),
])
func aCSSSelectorStartingWithAnHtmxKeywordIsRefused(keyword: String, fix: String) {
  for text in [keyword, "\(keyword) tr", " \(keyword) tr, a"] {
    let line = #line + 1
    let div = Div(hx: Hx(target: .css("\(text)"), include: [.css("\(text)")]), children: [])
    let want =
      "AcceptanceTests/HxTests.swift:\(line): div: HxSelector.css(\(text.debugDescription)) starts with htmx's keyword \(keyword)\(fix)"
    #expect(div.check().map(\.withValue) == [want, want])
  }
}

/// "body" is the one element to htmx's word and to CSS, and a word further on, or in a longer one, is CSS's.
@Test(arguments: ["body", "body > main", "next-steps", ".next", "main next"])
func aCSSSelectorThatHtmxReadsAsCSSIsTaken(text: String) {
  let div = Div(
    hx: Hx(
      target: .css("\(text)"),
      trigger: [HxTrigger(.click, from: .element(.css("\(text)")))],
      swapOOB: .bySelector(.innerHTML, "\(text)")), children: [])
  #expect(div.check() == [])
}

/// In `from:` the document and the window have a case, and the element itself is what a trigger listens on.
@Test(arguments: [
  ("document", ": write from: .document"), ("window", ": write from: .window"),
  ("this", ": leave from: out, as a trigger listens on its own element"),
  ("closest", ": use .closest"), ("nextElementSibling", ": use .nextSibling"),
  ("root", noCaseSaysIt),
])
func aTriggersSourceStartingWithAnHtmxKeywordIsRefused(keyword: String, fix: String) {
  for text in [keyword, "\(keyword) tr", "\(keyword),tr"] {
    let line = #line + 1
    let trigger = HxTrigger(.click, from: .element(.css("\(text)")))
    #expect(
      Div(hx: Hx(trigger: [trigger]), children: []).check().map(\.withValue) == [
        "AcceptanceTests/HxTests.swift:\(line): div: HxSelector.css(\(text.debugDescription)) starts with htmx's keyword \(keyword)\(fix)"
      ])
  }
}

/// htmx looks for an element named this, finds none and never fires.
@Test func aTriggerFromThisIsRefusedAndLeftOut() {
  let line = #line + 1
  let div = Div(hx: Hx(trigger: [HxTrigger(.click, from: .element(.this))]), children: [])
  #expect(
    div.check().map(\.withValue) == [
      "AcceptanceTests/HxTests.swift:\(line): div: HxTrigger from: .this is to htmx an element named this, and the trigger never fires: leave from: out, as a trigger listens on its own element"
    ])
  #expect(div.render().html == "<div></div>")
}

private let itsOwnCSS =
  ", which is no CSS: give the CSS of the element itself, such as a class or \"main>form\""

/// Of `scroll:`, `show:` and `.bySelector`: `show:` alone moves the window.
private let theWindowsFixes = [
  ", and scroll: moves no window: leave scroll: out, and write show: .windowTop or show: .windowBottom",
  ": use .windowTop or .windowBottom", nil,
]

/// A swap's scroll and an out-of-band swap's selector are CSS's alone, and htmx looks for its keywords there too.
@Test(arguments: ["next", "previousElementSibling", "document", "window", "global"])
func aSelectorOfASwapStartingWithAnHtmxKeywordIsRefused(keyword: String) {
  let line = #line + 2
  let swaps = [
    Hx(swap: HxSwap(.innerHTML, scroll: .topOf("\(keyword)"))),
    Hx(swap: HxSwap(.innerHTML, show: .bottomOf("\(keyword)"))),
    Hx(swapOOB: .bySelector(.innerHTML, "\(keyword) tr")),
  ]
  let subjects = [
    "HxSwap scroll: selector \"\(keyword)\"", "HxSwap show: selector \"\(keyword)\"",
    "Hx swapOOB: .bySelector's selector \"\(keyword) tr\"",
  ]
  for (index, hx) in swaps.enumerated() {
    let fix = (keyword == "window" ? theWindowsFixes[index] : nil) ?? itsOwnCSS
    #expect(
      Div(hx: hx, children: []).check().map(\.withValue) == [
        "AcceptanceTests/HxTests.swift:\(line + index): div: \(subjects[index]) starts with htmx's keyword \(keyword)\(fix)"
      ])
  }
}

@Test func anInheritedTargetIsRefused() {
  let line = #line + 1
  let div = Div(hx: Hx(target: .inherit), children: [])
  #expect(missingRefusal(div, line: line, holding: "stands only in include") == nil)
}

/// hx-trigger.html: "hx-trigger is not inherited"; htmx would listen on elements named <inherit>.
@Test func aTriggerFromInheritIsRefusedAndLeftOut() {
  let line = #line + 1
  let div = Div(hx: Hx(trigger: [HxTrigger(.click, from: .element(.inherit))]), children: [])
  #expect(missingRefusal(div, line: line, holding: "stands only in include") == nil)
  #expect(div.render().html == "<div></div>")
}

@Test func aCustomEventWithASpaceIsRefused() {
  let line = #line + 1
  let div = Div(hx: Hx(trigger: [HxTrigger(.custom("item saved"))]), children: [])
  #expect(missingRefusal(div, line: line, holding: "an event name holds no whitespace") == nil)
  #expect(div.render().html == "<div></div>")
}

/// htmx reads a trigger by UTF-16 unit: a "[" or a "," with a scalar that extends it is one Character and still starts a
/// filter or another trigger; U+FEFF is whitespace to its `\s`, and "/", "'" and "\"" start a string.
@Test(arguments: [
  "click[\u{FF9E}=alert(1)]", "a,\u{FF9E}load", "a\u{600} b", "a\u{FEFF}b", "cart/updated", "it's",
  "a\"b",
])
func aCustomEventsNameIsJudgedAsHtmxReadsIt(name: String) {
  let line = #line + 1
  let div = Div(hx: Hx(trigger: [HxTrigger(.custom(name), once: true)]), children: [])
  #expect(
    missingRefusal(
      div, line: line,
      ending:
        "): an event name holds no whitespace, comma, \"[\", \"/\" or quote, which htmx reads as the name's end or a string's start: dispatch the event under a name without them, such as \"cart:updated\"; give a filter as HxTrigger(_:filter:)"
    ) == nil)
  #expect(div.render().html == "<div></div>")
}

/// htmx reads "every" as a poll, whose interval ends at the next "[", and what follows there as its filter.
@Test func aCustomEventNamedEveryIsRefusedAndLeftOut() {
  let line = #line + 1
  let div = Div(hx: Hx(trigger: [HxTrigger(.custom("every"), target: "[a]")]), children: [])
  #expect(
    missingRefusal(
      div, line: line,
      ending:
        "HxEvent.custom(\"every\"): htmx reads every as a poll, not an event: write HxTrigger.every(_:), or dispatch the event under another name"
    ) == nil)
  #expect(div.render().html == "<div></div>")
}

@Test func aCustomEventsNameHtmxReadsWholeIsWritten() {
  let names = [
    "htmx:afterSwap", "cart-updated", "cart.updated", "é\u{301}", "\u{FF9E}", "a\u{85}b",
  ]
  for name in names {
    let div = Div(hx: Hx(trigger: [HxTrigger(.custom(name))]), children: [])
    #expect(div.render().html == "<div hx-trigger=\"\(name)\"></div>")
    #expect(div.check() == [])
  }
}

/// Decision 53: a refused trigger is left out, the others written; htmx runs what follows "[" as script.
/// Decision 58: the refusal names `HxTrigger(_:filter:)`, not `HxTrigger.raw`.
@Test func aRefusedTriggerIsLeftOut() throws {
  let div = Div(
    hx: Hx(trigger: [HxTrigger(.custom("x[alert(1)]")), .every(.zero), HxTrigger(.click)]),
    children: [])
  #expect(div.render().html == #"<div hx-trigger="click"></div>"#)
  let refusals = div.check()
  #expect(refusals.count == 2)
  #expect(try #require(refusals.first).rule.contains("HxTrigger(_:filter:)"))
}

/// A negative duration's milliseconds would overflow; the modifier is left out.
@Test func aNegativeTimingIsRefusedAndLeftOut() {
  let line = #line + 1
  let div = Div(hx: Hx(swap: HxSwap(.innerHTML, swapDelay: .seconds(Int64.min))), children: [])
  #expect(missingRefusal(div, line: line, holding: "give a duration of zero or more") == nil)
  #expect(div.render().html == #"<div hx-swap="innerHTML"></div>"#)
}

@Test func eachRequestVerbWritesItsOwnAttribute() {
  let requests: [HxRequest] = [.get("/a"), .post("/a"), .put("/a"), .patch("/a"), .delete("/a")]
  #expect(
    requests.map { Div(hx: Hx(request: $0), children: []).render().html } == [
      #"<div hx-get="/a"></div>"#, #"<div hx-post="/a"></div>"#, #"<div hx-put="/a"></div>"#,
      #"<div hx-patch="/a"></div>"#, #"<div hx-delete="/a"></div>"#,
    ], "each verb writes hx-<verb>")
}

@Test func hxWritesItsAttributesInTheInitsOrder() {
  #expect(
    Div(
      hx: Hx(
        request: .post("/save"), target: .closest("tr"), swap: HxSwap(.outerHTML),
        trigger: [HxTrigger(.submit)], select: "main", vals: ["a": "1"], confirm: "Sure?",
        indicator: [.find(".spinner")], pushURL: .false, boost: false, disabledElt: [.this],
        include: [.closest("form")], params: .noParams, headers: ["X": "y"],
        sync: HxSync(.closest("form"), strategy: .abort)),
      children: []
    ).render().html
      == #"<div hx-post="/save" hx-target="closest tr" hx-swap="outerHTML" hx-trigger="submit" hx-select="main" hx-vals="{&quot;a&quot;:&quot;1&quot;}" hx-confirm="Sure?" hx-indicator="find .spinner" hx-push-url="false" hx-boost="false" hx-disabled-elt="this" hx-include="closest form" hx-params="none" hx-headers="{&quot;X&quot;:&quot;y&quot;}" hx-sync="closest form:abort"></div>"#,
    "Hx writes its attributes in its parameters' order, so a page writes the same bytes")
}

@Test func aTriggerTargetWithASpaceIsParenthesized() {
  #expect(
    Div(hx: Hx(trigger: [HxTrigger(.click, target: "tr td")]), children: []).render().html
      == #"<div hx-trigger="click target:(tr td)"></div>"#,
    "htmx reads target: up to a space unless the selector is in parentheses")
}

@Test func aTriggerFromAnIDNeedsNoParentheses() {
  #expect(
    Div(
      hx: Hx(trigger: [
        HxTrigger(.click, from: .element(.id("1a"))), HxTrigger(.click, from: .element(.id("a1"))),
      ]), children: []
    ).render().html == ##"<div hx-trigger="click from:#\000031a, click from:#a1"></div>"##)
}

/// hx-trigger.html: triggers are "separated by commas", so a comma in a selector would start another.
@Test func aTriggerSelectorWithACommaIsParenthesized() {
  #expect(
    Div(
      hx: Hx(trigger: [HxTrigger(.click, from: .element(.css("th,td")), target: "a,b")]),
      children: []
    ).render().html == #"<div hx-trigger="click from:(th,td) target:(a,b)"></div>"#)
}

private let cutShort =
  "htmx reads a selector in parentheses, which one with a space or a comma needs, to its first \")\" or \"}\": give each selector an HxTrigger of its own, or name the elements by a class"

/// htmx would listen to "tr:not(.a" and to an event named "td)".
@Test func aTriggerSelectorThatParenthesesCutShortIsRefusedAndLeftOut() {
  let line = #line + 1
  let from = Div(hx: Hx(trigger: [HxTrigger(.click, from: .element(.css("tr:not(.a),td")))]))
  #expect(
    missingRefusal(
      from, line: line, ending: #"HxTrigger selector "tr:not(.a),td": "# + cutShort) == nil)
  #expect(from.render().html == "<div></div>")
  let targetLine = #line + 1
  let target = Div(hx: Hx(trigger: [HxTrigger(.click, target: "tr:not(.a) td")]))
  #expect(
    missingRefusal(
      target, line: targetLine, ending: #"HxTrigger selector "tr:not(.a) td": "# + cutShort) == nil)
  let braceLine = #line + 1
  let brace = Div(hx: Hx(trigger: [HxTrigger(.click, target: #"[data-x="}"] td"#)]))
  #expect(
    missingRefusal(
      brace, line: braceLine, ending: #"HxTrigger selector "[data-x="}"] td": "# + cutShort) == nil)
  #expect(brace.render().html == "<div></div>")
  let alone = Div(hx: Hx(trigger: [HxTrigger(.click, from: .element(.closest("tr:not(.a)")))]))
  #expect(alone.render().html == #"<div hx-trigger="click from:closest tr:not(.a)"></div>"#)
  #expect(alone.check() == [])
}

/// htmx reads a trigger by UTF-16 unit, so a ")", a "}", a comma or a space that a neighbour joins to one Character
/// still ends the selector or starts another trigger.
@Test(arguments: [
  "a, b)\u{301}z,load[alert`1`]",
  "a,\u{FF9E}[1)},\u{FF9E}=this.alert(1),\u{FF9E}={\u{FF9E}:(1]",
  "a b}\u{301}", "a\u{600} b)", "a\u{FEFF}b)",
])
func aTriggerSelectorIsJudgedAsHtmxReadsIt(selector: String) {
  let line = #line + 2
  let triggers = [
    HxTrigger(.click, target: "\(selector)"),
    HxTrigger(.click, from: .element(.closest("\(selector)"))),
  ]
  for (offset, trigger) in triggers.enumerated() {
    let div = Div(hx: Hx(trigger: [trigger]), children: [])
    #expect(missingRefusal(div, line: line + offset, ending: "\": " + cutShort) == nil)
    #expect(div.render().html == "<div></div>")
  }
}

/// A space or a comma that one Character hides, and U+FEFF, which htmx's `\s` holds, need parentheses too.
@Test func aTriggerSelectorsHiddenSpaceOrCommaIsParenthesized() {
  for selector in ["a\u{600} b", "a,\u{FF9E}b", "a\u{FEFF}b"] {
    #expect(
      Div(hx: Hx(trigger: [HxTrigger(.click, target: "\(selector)")]), children: []).render().html
        == "<div hx-trigger=\"click target:(\(selector))\"></div>")
  }
}

/// htmx starts a string at "/" and at a quote, and reads to its next, the triggers after it included.
@Test(arguments: ["a/b", "[href^='/x]", "[title=\"a]", #"#a\"b"#, #"[title="a\"]"#])
func aTriggerSelectorThatStartsAStringItDoesNotEndIsRefused(selector: String) {
  let line = #line + 1
  let div = Div(hx: Hx(trigger: [HxTrigger(.click, target: "\(selector)")]), children: [])
  #expect(
    missingRefusal(
      div, line: line,
      ending:
        "HxTrigger selector \"\(selector)\": htmx starts a string at a \"/\" outside quotes and at a quote with no partner, and reads what follows as its text: name the elements by a class, or by an attribute selector with its value in quotes, such as [id=\"a/b\"]"
    ) == nil)
  #expect(div.render().html == "<div></div>")
}

/// An id from a page's data holds what htmx splits a value at, starts a string at or trims: written as six hexadecimal
/// digits, none of it is there to read, so a list, `sync:` and `from:` take every id, and the digits need no space after
/// them. querySelector finds the element by each, in a browser too.
@Test(arguments: [
  ("a,body", #"a\00002cbody"#), ("a:b", #"a\00003ab"#), ("a/b", #"a\00002fb"#),
  ("a<b/>", #"a\00003cb\00002f\00003e"#), ("a\"'b", #"a\000022\000027b"#),
  ("(a)[b]{c}", #"\000028a\000029\00005bb\00005d\00007bc\00007d"#), ("a\\b", #"a\00005cb"#),
  ("a,\u{301}b", "a\\00002c\u{301}b"), ("a\u{A0}", #"a\0000a0"#), ("\u{FEFF}a", #"\00feffa"#),
  ("-", #"\00002d"#), ("-1x", #"-\000031x"#), ("--", "--"), ("é_1", "é_1"),
])
func anIDIsWrittenSoThatHtmxReadsNothingInIt(id: String, written: String) {
  let named = HxSelector.id("\(id)")
  let div = Div(
    hx: Hx(
      target: named, trigger: [HxTrigger(.click, once: true, from: .element(named))],
      include: [named, .css("a")], sync: HxSync(named, strategy: .abort)), children: [])
  #expect(div.check() == [])
  #expect(
    div.render().html
      == "<div hx-target=\"#\(written)\" hx-trigger=\"click once from:#\(written)\" hx-include=\"#\(written), a\" hx-sync=\"#\(written):abort\"></div>"
  )
}

@Test func aTriggerSelectorThatBeginsWithABracketIsRefused() {
  for selector in ["(a)", "{a}", "(a b", "'{'a", "\"(\"a"] {
    let line = #line + 1
    let div = Div(hx: Hx(trigger: [HxTrigger(.click, target: "\(selector)")]), children: [])
    #expect(
      missingRefusal(
        div, line: line,
        ending:
          "HxTrigger selector \"\(selector)\": begin it with an element's name, a class or an attribute selector: one that begins with \"(\" or \"{\", or with a string that holds either, htmx reads to its first \")\" or \"}\""
      ) == nil)
    #expect(div.render().html == "<div></div>")
  }
}

@Test func aTriggerSelectorWhoseStringsEndIsWritten() {
  let line =
    #"<div hx-trigger="click target:[href=&quot;/a&quot;], click target:([title='a, b'] i)"></div>"#
  let div = Div(
    hx: Hx(trigger: [
      HxTrigger(.click, target: #"[href="/a"]"#), HxTrigger(.click, target: "[title='a, b'] i"),
    ]), children: [])
  #expect(div.render().html == line)
  #expect(div.check() == [])
}

private let splitAtASpace =
  ": htmx splits hx-swap at each space: give a selector holding none, such as the element's id (\"#results\"), a class or \"main>form\""

/// htmx splits hx-swap by JavaScript's `\s`, and what follows a space is a modifier of its own.
@Test func aScrollSelectorsHiddenSpaceIsRefusedAndLeftOut() {
  for selector in ["a\u{600} show:none", "a\u{FEFF}show:none"] {
    let line = #line + 1
    let div = Div(hx: Hx(swap: HxSwap(.innerHTML, scroll: .topOf("\(selector)"))), children: [])
    #expect(
      missingRefusal(
        div, line: line, ending: "HxSwap scroll: selector \"\(selector)\"" + splitAtASpace) == nil)
    #expect(div.render().html == #"<div hx-swap="innerHTML"></div>"#)
  }
}

/// htmx trims a selector by JavaScript's whitespace, U+FEFF among it, before it looks for its keyword.
@Test func aSelectorIsBlankOrAKeywordsAsHtmxTrimsIt() {
  let line = #line + 1
  let keyword = Div(hx: Hx(target: .css("\u{FEFF}closest tr")), children: [])
  #expect(missingRefusal(keyword, line: line, holding: "use .closest") == nil)
  let blank = Div(hx: Hx(target: .closest("\u{FEFF}")), children: [])
  #expect(missingRefusal(blank, line: line + 2, holding: "give the selector") == nil)
}

@Test(arguments: [0, 1])
func aBlankRawTriggerIsRefusedAndLeftOut(index: Int) {
  let line = #line + 1
  let trigger = [HxTrigger.raw(""), HxTrigger.raw(" \u{FEFF}")][index]
  let div = Div(hx: Hx(trigger: [trigger, HxTrigger(.click)]), children: [])
  #expect(
    missingRefusal(
      div, line: line,
      ending:
        ": it is empty or whitespace, which htmx reads as no trigger: write the trigger, such as \"intersect threshold:0.5\", or leave it out of the list"
    ) == nil)
  #expect(div.render().html == #"<div hx-trigger="click"></div>"#)
}

/// htmx 2.0.11's trigger parser drops the token after a bare "next" or "previous" and reads a selector, the modifiers or
/// the comma after it among it; it reads a sibling's DOM name to its end.
@Test(arguments: [
  (HxSelector.nextSibling, "nextElementSibling"), (.previousSibling, "previousElementSibling"),
])
func aTriggerFromASiblingKeepsWhatFollowsIt(sibling: HxSelector, written: String) {
  let div = Div(
    hx: Hx(trigger: [
      HxTrigger(.click, from: .element(sibling), target: "a, b", consume: true),
      HxTrigger(.click, from: .element(sibling), consume: true),
      HxTrigger(.click, from: .element(sibling)), HxTrigger(.keyup),
    ]), children: [])
  #expect(
    div.render().html
      == "<div hx-trigger=\"click from:\(written) target:(a, b) consume, click from:\(written) consume, click from:\(written), keyup\"></div>"
  )
  #expect(div.check() == [])
}

@Test func aSwitchOfATriggerOrASwapIsWritten() {
  #expect(
    Div(hx: Hx(swap: HxSwap(.innerHTML, transition: false, ignoreTitle: false)), children: [])
      .render().html == #"<div hx-swap="innerHTML transition:false ignoreTitle:false"></div>"#)
  #expect(
    Div(
      hx: Hx(
        swap: HxSwap(.innerHTML, ignoreTitle: true),
        trigger: [HxTrigger(.click, once: true, consume: true)]), children: []
    ).render().html
      == #"<div hx-swap="innerHTML ignoreTitle:true" hx-trigger="click once consume"></div>"#)
}

/// htmx would read "form:top" as a modifier of its own, one it does not know, and scroll to nothing.
@Test func aScrollSelectorThatIsBlankOrHoldsASpaceIsRefusedAndLeftOut() {
  let line = #line + 1
  let scroll = Div(hx: Hx(swap: HxSwap(.innerHTML, scroll: .bottomOf("main form"))))
  #expect(
    missingRefusal(
      scroll, line: line, ending: "HxSwap scroll: selector \"main form\"" + splitAtASpace) == nil)
  #expect(scroll.render().html == #"<div hx-swap="innerHTML"></div>"#)
  let showLine = #line + 1
  let show = Div(hx: Hx(swap: HxSwap(.innerHTML, show: .topOf("main\tform"), focusScroll: true)))
  #expect(
    missingRefusal(
      show, line: showLine, ending: "HxSwap show: selector \"main\tform\"" + splitAtASpace) == nil)
  #expect(show.render().html == #"<div hx-swap="innerHTML focus-scroll:true"></div>"#)
  for blank in ["", "#"] {
    let blankLine = #line + 1
    let left = Div(hx: Hx(swap: HxSwap(.innerHTML, show: .topOf("\(blank)"))))
    #expect(
      left.check().map(\.withValue) == [
        #"AcceptanceTests/HxTests.swift:\#(blankLine): div: CSSSelector "\#(blank)": give the selector, as in "tr""#
      ])
    #expect(left.render().html == #"<div hx-swap="innerHTML"></div>"#)
  }
  let child = Div(hx: Hx(swap: HxSwap(.innerHTML, show: .topOf("main>form"))))
  #expect(child.render().html == #"<div hx-swap="innerHTML show:main&gt;form:top"></div>"#)
  #expect(child.check() == [])
}

@Test func anIDStartingWithADashAndADigitIsEscaped() {
  #expect(
    Div(hx: Hx(target: .id("-1x")), children: []).render().html
      == ##"<div hx-target="#-\000031x"></div>"##, "CSS.escape escapes a digit after a leading dash"
  )
}

@Test func aNegativeTimingIsRefused() {
  let line = #line + 1
  let div = Div(hx: Hx(swap: HxSwap(.innerHTML, swapDelay: .seconds(-1))), children: [])
  #expect(missingRefusal(div, line: line, holding: "give a duration of zero or more") == nil)
}

@Test func aCustomEventWithACommaIsRefused() {
  let line = #line + 1
  let div = Div(hx: Hx(trigger: [HxTrigger(.custom("saved,closed"))]), children: [])
  #expect(
    missingRefusal(div, line: line, holding: "an event name holds no whitespace, comma") == nil)
}

@Test func aTimingOfPartOfAMillisecondIsRefused() {
  let line = #line + 1
  let div = Div(hx: Hx(trigger: [HxTrigger.every(.microseconds(1500))]), children: [])
  #expect(
    missingRefusal(
      div, line: line,
      holding: "htmx timing 0.0015 seconds: htmx reads whole milliseconds; give a multiple of 1 ms")
      == nil)
}

@Test func anEmptyListOfParamsToIncludeIsRefused() {
  let line = #line + 1
  let div = Div(hx: Hx(params: .only([])), children: [])
  #expect(
    missingRefusal(
      div, line: line, holding: "Hx params: .only([]) includes no parameter: use .noParams") == nil)
}

@Test func anEmptyListOfParamsToExcludeIsRefused() {
  let line = #line + 1
  let div = Div(hx: Hx(params: .not([])), children: [])
  #expect(
    missingRefusal(div, line: line, holding: "Hx params: .not([]) excludes no parameter: use .all")
      == nil)
  #expect(div.render().html == #"<div hx-params="none"></div>"#)
}

/// A browser's timer reads its delay as a 32-bit integer of milliseconds: a longer one wraps and fires at once.
@Test func aTimingLongerThanABrowserTimerWaitsIsRefused() {
  let every = HxTrigger.every(.seconds(Int64.max / 1000 + 1) + .milliseconds(1))
  let line = #line - 1
  let div = Div(hx: Hx(trigger: [every]), children: [])
  #expect(
    missingRefusal(
      div, line: line,
      holding:
        "a browser's timer waits at most 2147483647 ms (about 24.8 days); give a shorter duration")
      == nil)
}

@Test func aTimingOfWholeSecondsLongerThanABrowserTimerWaitsIsRefused() {
  let line = #line + 1
  let div = Div(hx: Hx(swap: HxSwap(.innerHTML, settleDelay: .seconds(2_147_484))), children: [])
  #expect(
    missingRefusal(
      div, line: line,
      holding: "htmx timing 2147484.0 seconds: a browser's timer waits at most 2147483647 ms")
      == nil)
}

/// `Duration.components` traps on each of these, whose seconds an Int64 does not hold: a page that doubles a delay
/// reaches them.
@Test(arguments: [
  (
    Duration(attoseconds: .max),
    ": a browser's timer waits at most 2147483647 ms (about 24.8 days); give a shorter duration"
  ),
  (
    Duration.seconds(UInt64.max),
    ": a browser's timer waits at most 2147483647 ms (about 24.8 days); give a shorter duration"
  ),
  (Duration(attoseconds: .min), ": give a duration of zero or more"),
])
func aTimingPastAnInt64OfSecondsIsRefused(duration: Duration, rest: String) {
  let hx = Hx(
    swap: HxSwap(
      .innerHTML, swapDelay: duration, settleDelay: duration, fileID: "Pages/Jobs.swift", line: 42),
    trigger: [
      .every(duration, fileID: "Pages/Jobs.swift", line: 42),
      HxTrigger(
        .input, delay: duration, throttle: duration, fileID: "Pages/Jobs.swift", line: 42),
    ])
  let div = Div(hx: hx, children: [])
  let want = Array(
    repeating: "Pages/Jobs.swift:42: htmx timing \(duration)\(rest)", count: 5)
  #expect(div.render().refusals.map(\.withValue) == want)
  #expect(div.check().count == 5)
  #expect(div.render().html == #"<div hx-swap="innerHTML"></div>"#)
}

@Test func theLongestTimingABrowserTimerWaitsIsWritten() {
  #expect(
    Div(hx: Hx(trigger: [.every(.milliseconds(2_147_483_647))]), children: []).render().html
      == #"<div hx-trigger="every 2147483647ms"></div>"#)
}

@Test func anEveryOfZeroIsRefused() {
  let line = #line + 1
  let div = Div(hx: Hx(trigger: [HxTrigger.every(.zero)]), children: [])
  #expect(
    missingRefusal(
      div, line: line,
      holding:
        "HxTrigger.every(0.0 seconds) never fires, as htmx polls at an interval above zero alone: give it one of 1 ms or more"
    ) == nil)
}

/// Only every refuses zero: a delay, throttle, swap or settle of zero waits for nothing, as asked.
@Test func aTimingOfZeroIsWrittenWhereItWaits() {
  #expect(
    Div(
      hx: Hx(
        swap: HxSwap(.innerHTML, swapDelay: .zero, settleDelay: .zero),
        trigger: [HxTrigger(.input, delay: .zero, throttle: .zero)]), children: []
    ).render().html
      == #"<div hx-swap="innerHTML swap:0s settle:0s" hx-trigger="input delay:0s throttle:0s"></div>"#
  )
}

@Test func anOutOfBandSwapWritesTrueAStyleOrAStyleAndASelector() {
  #expect(
    Div(id: "alerts", hx: Hx(swapOOB: .replace), children: []).render().html
      == #"<div id="alerts" hx-swap-oob="true"></div>"#)
  #expect(
    Div(id: "log", hx: Hx(swapOOB: .byID(.beforeend)), children: []).render().html
      == #"<div id="log" hx-swap-oob="beforeend"></div>"#)
  #expect(
    Div(hx: Hx(swapOOB: .bySelector(.beforeend, "#table tbody")), children: []).render().html
      == #"<div hx-swap-oob="beforeend:#table tbody"></div>"#)
}

/// htmx looks for the element by "#" and the CSS.escape of its id, splits that at each comma and takes the whitespace off
/// its end, so `true` for the id "a,body" replaced the body.
@Test(arguments: [
  ("a,body", #"a\00002cbody"#), ("1,2", #"\000031\00002c2"#),
  ("a\u{A0}", #"a\0000a0"#),
])
func anOutOfBandSwapByAnIDThatHtmxWouldSplitNamesTheElement(id: String, written: String) {
  for (swap, style) in [
    (HxSwapOOB.replace, "outerHTML"), (.byID(.innerHTML), "innerHTML"),
    (.byID(.textContent), "textContent"), (.byID(.beforeend), "beforeend"),
    (.byID(.delete), "delete"), (.byID(.noSwap), "none"),
  ] {
    let div = Div(id: "\(id)", hx: Hx(swapOOB: swap), children: [])
    #expect(div.check() == [])
    #expect(
      div.render().html == "<div id=\"\(id)\" hx-swap-oob=\"\(style):#\(written)\"></div>")
  }
}

/// "#" is no selector, at which htmx's swap ends and leaves out the rest of the reply, whatever the style.
@Test func anOutOfBandSwapByABlankIDSwapsNothing() {
  let blank = ""
  for swap in [HxSwapOOB.replace, .byID(.innerHTML), .byID(.noSwap)] {
    let div = Div(id: "\(blank)", hx: Hx(swapOOB: swap), children: [])
    #expect(div.check().count == 1)
    #expect(div.render().html == #"<div id="" hx-swap-oob="none::not(*)"></div>"#)
  }
}

@Test func anOutOfBandSwapByItsOwnIDWithNoIDIsRefused() {
  let line = #line + 1
  let div = Tbody(hx: Hx(swapOOB: .replace), rows: [])
  #expect(
    missingRefusal(
      div, line: line,
      ending:
        "Tbody's hx gives swapOOB: .replace with no id: htmx swaps it for the element of the same id, and swaps nothing without one: give Tbody its id:, or name the element to swap with .bySelector"
    ) == nil)
}

@Test func anOutOfBandSwapByAStyleWithNoIDIsRefused() {
  let line = #line + 1
  let div = Div(hx: Hx(swapOOB: .byID(.beforeend)), children: [])
  #expect(
    missingRefusal(
      div, line: line, holding: "Div's hx gives swapOOB: .byID(.beforeend) with no id: ") == nil)
}

@Test func anOutOfBandSwapOfOuterHTMLByIDIsRefused() {
  let line = #line + 1
  let div = Div(id: "log", hx: Hx(swapOOB: .byID(.outerHTML)), children: [])
  #expect(
    missingRefusal(
      div, line: line,
      ending:
        "Hx swapOOB: .byID(.outerHTML) is htmx's true: write .replace") == nil)
}

@Test func disinheritWritesAStarOrTheAttributesNames() {
  #expect(
    Div(
      hx: Hx(request: .get("/account"), select: "#account", disinherit: .only([.select, .swap])),
      children: []
    ).render().html
      == ##"<div hx-get="/account" hx-select="#account" hx-disinherit="hx-select hx-swap"></div>"##)
  #expect(
    Div(hx: Hx(boost: true, disinherit: .all), children: []).render().html
      == #"<div hx-boost="true" hx-disinherit="*"></div>"#)
}

@Test func disinheritingNothingIsRefused() {
  let line = #line + 1
  let div = Div(hx: Hx(disinherit: .only([])), children: [])
  #expect(
    missingRefusal(
      div, line: line,
      ending:
        "Hx disinherit: .only([]) disinherits nothing: leave disinherit out") == nil)
}

@Test func anOutOfBandSwapInAttributesNamesHx() {
  let line = #line + 1
  let div = Div(attributes: [Attribute(name: "hx-swap-oob", value: "true")], children: [])
  #expect(
    missingRefusal(
      div, line: line,
      ending:
        "Div's attributes give hx-swap-oob: pass it as hx: Hx(…)") == nil)
}

/// hx-swap-oob.html's "Slippery SVGs": an element with no hx: is swapped out of band too.
@Test func anElementWithoutHxTakesAnOutOfBandSwapInAttributes() {
  #expect(
    Circle(r: 35, id: "circle1", attributes: [Attribute(name: "hx-swap-oob", value: "true")])
      .render().html == #"<circle r="35" id="circle1" hx-swap-oob="true"/>"#)
  #expect(
    Col(attributes: [Attribute(name: "hx-swap-oob", value: "true")]).render().html
      == #"<col hx-swap-oob="true">"#)
}

private let swapsNothing = #"hx-swap-oob="none::not(*)""#

/// The value is the site's own text there, so the site names the element in it, as the message shows. The element swaps
/// nothing then, where one with no attribute would go into the reply's own swap.
@Test func anOutOfBandSwapInAttributesByAnIDThatHtmxWouldSplitIsRefused() {
  let circle = { (id: String, value: String) in
    Circle(
      r: 1, id: "\(id)", attributes: [Attribute(name: "hx-swap-oob", value: value)],
      fileID: "Pages/Jobs.swift", line: 42)
  }
  for id in ["a,b", "a\u{A0}"] {
    let refused = circle(id, "true")
    #expect(
      refused.check().map(\.withValue) == [
        ##"Pages/Jobs.swift:42: circle#\##(id): Circle's id "\##(id)" holds a comma, at which htmx splits what it finds the element of hx-swap-oob by, or whitespace, which it takes off its end: name the element in the attribute's value after the style, with CSS's escape, as in value: #"outerHTML:#a\00002cb"# for true and the id "a,b""##
      ])
    #expect(refused.render().html == "<circle r=\"1\" id=\"\(id)\" \(swapsNothing)/>")
  }
  #expect(circle("a,b", #"outerHTML:#a\00002cb"#).check() == [])
  #expect(circle("ab", "true").check() == [])
}

/// The example keeps the style that stands there. One that is not htmx's own is the page's text, which no refusal shows.
@Test(arguments: [
  ("innerHTML", "innerHTML"), ("outerHTML", "outerHTML"), ("textContent", "textContent"),
  ("beforebegin", "beforebegin"), ("afterbegin", "afterbegin"), ("beforeend", "beforeend"),
  ("afterend", "afterend"), ("delete", "delete"), ("none", "none"), ("morph", "outerHTML"),
  (":x", "outerHTML"),
])
func theFixOfAnOutOfBandSwapInAttributesKeepsTheStyle(given: String, shown: String) {
  let circle = Circle(
    r: 1, id: "a,b", attributes: [Attribute(name: "hx-swap-oob", value: given)])
  let example =
    ##"as in value: #"\##(shown):#a\00002cb"# for \##(given == shown ? given : "true") and the id "a,b""##
  #expect(circle.check().map { $0.withValue.hasSuffix(example) } == [true])
  #expect(circle.render().html == "<circle r=\"1\" id=\"a,b\" \(swapsNothing)/>")
}

/// `#` and no id is no selector: htmx throws and swaps nothing of the reply.
@Test(arguments: ["true", "beforeend", ""])
func anOutOfBandSwapInAttributesByABlankIDSwapsNothing(value: String) {
  let blank = ""
  let circle = { (value: String) in
    Circle(r: 1, id: "\(blank)", attributes: [Attribute(name: "hx-swap-oob", value: value)])
  }
  #expect(circle(value).check().map(\.value) == [""])
  let twice = Attribute(name: "hx-swap-oob", value: value)
  #expect(Circle(r: 1, id: "\(blank)", attributes: [twice, twice]).check().count == 2)
  #expect(circle(value).render().html == #"<circle r="1" id="" \#(swapsNothing)/>"#)
  #expect(
    circle("innerHTML:p").render().html == #"<circle r="1" id="" hx-swap-oob="innerHTML:p"/>"#)
}

/// Whatever refuses it, and under each name that htmx reads as it; once, and not beside one that is written.
@Test func aRefusedOutOfBandSwapOutsideHxSwapsNothing() {
  let given = Attribute(name: "hx-swap-oob", value: "true")
  let data = DataAttribute(name: "hx-swap-oob", value: "true")
  let nothing = "<div id=\"log\" \(swapsNothing)></div>"
  #expect(Div(id: "log", attributes: [given], children: []).render().html == nothing)
  #expect(Div(id: "log", attributes: [given, given], children: []).render().html == nothing)
  #expect(Div(id: "log", dataset: [data], children: []).render().html == nothing)
  #expect(
    Div(
      id: "log", attributes: [Attribute(name: "data-hx-swap-oob", value: "true")], children: []
    ).render().html == nothing)
  #expect(
    Circle(r: 1, id: "log", dataset: [data]).render().html
      == "<circle r=\"1\" id=\"log\" \(swapsNothing)/>")
  let written = #"id="log" hx-swap-oob="true""#
  #expect(
    Circle(r: 1, id: "log", dataset: [data], attributes: [given, given]).render().html
      == "<circle r=\"1\" \(written)/>")
  #expect(
    Div(id: "log", hx: Hx(swapOOB: .replace), attributes: [given], children: []).render().html
      == "<div \(written)></div>")
}

/// A browser lowers `HX-Swap-Oob`, so it is `hx-swap-oob` to htmx; `hxSwapOob` is nothing to it, and was meant for it.
@Test(
  arguments: ["HX-Swap-Oob", "hxSwapOob", "data-HX-Swap-Oob", "dataHxSwapOob"] as [StaticString])
func anOutOfBandSwapUnderANameWithACapitalSwapsNothing(name: StaticString) {
  let given = Attribute(name: name, value: "true")
  let div = Div(id: "log", attributes: [given], children: [])
  #expect(div.check().count == 1)
  #expect(div.render().html == "<div id=\"log\" \(swapsNothing)></div>")
  let circle = Circle(r: 1, id: "log", attributes: [given])
  #expect(circle.check().count == 1)
  #expect(circle.render().html == "<circle r=\"1\" id=\"log\" \(swapsNothing)/>")
  let data = Div(id: "log", dataset: [DataAttribute(name: name, value: "true")], children: [])
  #expect(data.render().html == "<div id=\"log\" \(swapsNothing)></div>")
  let written = Circle(
    r: 1, id: "log", attributes: [given, Attribute(name: "hx-swap-oob", value: "beforeend")])
  #expect(written.render().html == #"<circle r="1" id="log" hx-swap-oob="beforeend"/>"#)
}

@Test func anOutOfBandSelectorOfWhitespaceIsRefused() {
  let line = #line + 1
  let div = Div(hx: Hx(swapOOB: .bySelector(.beforeend, " ")), children: [])
  #expect(
    missingRefusal(div, line: line, holding: #"CSSSelector " ": give the selector, as in "tr""#)
      == nil)
}

@Test func anOutOfBandSelectorThatIsOneIDIsRefused() {
  let line = #line + 1
  let div = Div(hx: Hx(swapOOB: .bySelector(.noSwap, "#log")), children: [])
  #expect(
    missingRefusal(
      div, line: line,
      ending:
        ##"Hx swapOOB: .bySelector(.noSwap, _:)'s selector "#log" names one id: give this element that id as its id:, the ID that element's id takes, and write .byID(.noSwap)"##
    ) == nil)
}

@Test func anOutOfBandOuterHTMLSelectorThatIsOneIDNamesReplace() {
  let line = #line + 1
  let div = Div(hx: Hx(swapOOB: .bySelector(.outerHTML, "#log")), children: [])
  #expect(
    missingRefusal(
      div, line: line,
      ending:
        "takes, and write .replace") == nil)
}

@Test func disinheritWritesEachInheritedAttributesName() {
  #expect(
    Div(
      hx: Hx(
        disinherit: .only([
          .target, .swap, .select, .vals, .confirm, .indicator, .pushURL, .boost, .disabledElt,
          .include, .params, .headers, .sync,
        ])), children: []
    ).render().html
      == #"<div hx-disinherit="hx-target hx-swap hx-select hx-vals hx-confirm hx-indicator hx-push-url hx-boost hx-disabled-elt hx-include hx-params hx-headers hx-sync"></div>"#
  )
}

@Test func disinheritInAttributesNamesHx() {
  let line = #line + 1
  let div = Div(attributes: [Attribute(name: "hx-disinherit", value: "*")], children: [])
  #expect(
    missingRefusal(
      div, line: line,
      ending:
        "Div's attributes give hx-disinherit: pass it as hx: Hx(…)") == nil)
}

/// Only hx-swap-oob and hx-preserve are taken on an element with no hx:.
@Test func disinheritOnAnElementWithoutHxIsRefused() {
  let line = #line + 1
  let div = Col(attributes: [Attribute(name: "hx-disinherit", value: "*")])
  #expect(
    missingRefusal(
      div, line: line,
      ending:
        "Col's attributes give hx-disinherit, but Col takes no htmx attributes") == nil)
}

@Test func anOutOfBandSwapInADatasetNamesWhatTakesIt() {
  let line = #line + 1
  let div = Div(dataset: [DataAttribute(name: "hx-swap-oob", value: "true")], children: [])
  #expect(
    missingRefusal(
      div, line: line,
      ending:
        "Div's dataset gives data-hx-swap-oob, which htmx reads as hx-swap-oob: pass it as hx: Hx(…)"
    ) == nil)
  let colLine = #line + 1
  let col = Col(dataset: [DataAttribute(name: "hx-swap-oob", value: "true")])
  #expect(
    missingRefusal(
      col, line: colLine,
      ending:
        #"Col's dataset gives data-hx-swap-oob, which htmx reads as hx-swap-oob: pass it as attributes: [Attribute(name: "hx-swap-oob", value: …)]"#
    ) == nil)
}

/// Every attribute `Hx` writes but the two a kit's part adds, which are the caller's.
private func everyAttribute(confirm: Words? = nil, swapOOB: HxSwapOOB? = nil) -> Hx {
  Hx(
    request: .post("/save"), target: .closest("tr"), swap: HxSwap(.outerHTML),
    trigger: [.every(.seconds(5))], select: "main", vals: ["a": "1"], confirm: confirm,
    indicator: [.find(".spinner")], pushURL: .false, boost: false, disabledElt: [.this],
    include: [.closest("form")], params: .noParams, headers: ["X": "y"],
    sync: HxSync(.closest("form"), strategy: .abort), swapOOB: swapOOB,
    disinherit: .only([.select]))
}

private func rows(_ hx: Hx) -> Tbody {
  Tbody(id: "rows", hx: hx, rows: [])
}

/// Decision 51: a kit's part holding the question adds it to the page's Hx, every other attribute kept.
@Test func anHxConfirmingAQuestionWritesItBesideItsOwnAttributes() {
  let before = rows(everyAttribute(swapOOB: .replace)).render().html
  let after = rows(everyAttribute(swapOOB: .replace).confirming("Delete this job?"))
  #expect(
    after.render().html.replacing(#" hx-confirm="Delete this job?""#, with: "") == before)
  #expect(
    after.render().html
      == rows(everyAttribute(confirm: "Delete this job?", swapOOB: .replace)).render().html)
  #expect(after.check() == [])
}

/// Decision 51: a kit's part handed out for a reply adds the swap to the page's Hx, every other attribute kept.
@Test func anHxSwappingOutOfBandWritesTheSwapBesideItsOwnAttributes() {
  let before = rows(everyAttribute(confirm: "Sure?")).render().html
  let after = rows(everyAttribute(confirm: "Sure?").swappingOOB(.replace))
  #expect(after.render().html.replacing(#" hx-swap-oob="true""#, with: "") == before)
  #expect(
    after.render().html
      == rows(everyAttribute(confirm: "Sure?", swapOOB: .replace)).render().html)
  #expect(after.check() == [])
}

@Test func anHxSwappingOutOfBandKeepsWhatItsInitAndItsValuesRefused() {
  let page = Hx(
    target: .inherit, trigger: [.every(.zero, fileID: "Site/Page.swift", line: 8)],
    fileID: "Site/Page.swift", line: 7)
  let before = rows(page).check()
  #expect(before.map(\.line) == [7, 8])
  #expect(rows(page.swappingOOB(.replace)).check() == before)
}

@Test func swappingAnHxThatAlreadySwapsOutOfBandIsRefusedAndTheNewSwapWritten() {
  let line = #line + 1
  let log = Div(id: "log", hx: Hx(swapOOB: .replace).swappingOOB(.byID(.beforeend)), children: [])
  #expect(
    log.check().map(\.description) == [
      "\(#fileID):\(line): div: Hx swappingOOB: this Hx already gives a swap out of band: give the swap once, and leave swapOOB: out of the Hx"
    ])
  #expect(log.render().html == #"<div id="log" hx-swap-oob="beforeend"></div>"#)
}

@Test func swappingOutOfBandByWhatTheInitRefusesIsRefusedAtTheLineGiven() {
  func refusals(_ swap: HxSwapOOB) -> [String] {
    let hx = Hx().swappingOOB(swap, fileID: "Site/Page.swift", line: 7)
    return Div(id: "log", hx: hx, children: []).check().map(\.withValue)
  }
  #expect(
    refusals(.byID(.outerHTML)) == [
      "Site/Page.swift:7: div#log: Hx swapOOB: .byID(.outerHTML) is htmx's true: write .replace"
    ])
  #expect(
    refusals(.bySelector(.beforeend, "#log")) == [
      ##"Site/Page.swift:7: div#log: Hx swapOOB: .bySelector(.beforeend, _:)'s selector "#log" names one id: give this element that id as its id:, the ID that element's id takes, and write .byID(.beforeend)"##
    ])
}

@Test func swappingOutOfBandByItsOwnIDWithNoIDIsRefused() {
  let line = #line + 1
  let body = Tbody(hx: Hx(request: .get("/rows")).swappingOOB(.replace), rows: [])
  #expect(
    missingRefusal(body, line: line, holding: "Tbody's hx gives swapOOB: .replace with no id: ")
      == nil)
}

@Test func anElementThatHtmxKeepsAcrossSwapsWritesPreserveLast() {
  let player = Div(id: "player", hx: Hx(disinherit: .all, preserve: true), children: [])
  #expect(
    player.render().html
      == #"<div id="player" hx-disinherit="*" hx-preserve="true"></div>"#)
  #expect(player.check() == [])
}

/// htmx asks for the attribute alone, so `hx-preserve="false"` would keep the element too.
@Test func anElementThatIsNotKeptWritesNoPreserve() {
  #expect(
    Div(id: "player", hx: Hx(preserve: false), children: []).render().html
      == #"<div id="player"></div>"#)
}

@Test func preserveWithNoIDIsRefusedAndLeftOut() {
  let line = #line + 1
  let player = Video(hx: Hx(preserve: true), resource: .src("/a.mp4"))
  #expect(
    missingRefusal(
      player, line: line,
      ending:
        ": Video's hx gives preserve: true with no id: htmx keeps the page's element of the id that the reply's has, and keeps nothing without one: give Video its id:, the same in the page and in the reply"
    ) == nil)
  #expect(!player.render().html.contains("hx-preserve"))
}

/// htmx 2.0.11's `restorePreservedElements` looks for "#" and the id, with no `CSS.escape`: in Chromium 156 it throws at
/// `1a` and `a.b`, the kept element left after the page's body, and throws again at each later swap, and at `a,body` it
/// takes out the page's body.
@Test(arguments: ["1a", "-1", "-", "a.b", "a:b", "a,body", "a/b", "user[1]"])
func preserveBesideAnIDThatIsNoNameInCSSIsRefusedAndLeftOut(id: String) {
  let line = #line + 1
  let player = Div(id: "\(id)", hx: Hx(preserve: true), children: [])
  #expect(
    missingRefusal(
      player, line: line,
      ending:
        ##": Div's id "\##(id)" stands beside hx: Hx(preserve: true), and CSS takes it for no name: htmx looks by "#" and the id as it is for the place of the element it keeps, finds none or another, and leaves the kept one after the page's body, where each later swap fails too: give an id of letters, digits, "-" and "_" that begins with a letter, as "player-1", the same in the page and in the reply; an id made of a row's key is ("player-" as ID).extended(byKey: key)"##
    ) == nil)
  #expect(player.check().count == 1)
  #expect(player.render().html == "<div id=\"\(id)\"></div>")
}

/// Decision 48: the id is at fault, so one that a kit named is refused under its name, at its line, with no element that
/// the page never wrote. One extended from the page's id has no line of its own but under a name given to the whole.
@Test func preserveBesideANamedIDThatIsNoNameInCSSIsRefusedNamingTheKitsParameter() {
  let rule =
    ##" stands beside hx: Hx(preserve: true), and CSS takes it for no name: htmx looks by "#" and the id as it is for the place of the element it keeps, finds none or another, and leaves the kept one after the page's body, where each later swap fails too: give an id of letters, digits, "-" and "_" that begins with a letter, as "player-1", the same in the page and in the reply; an id made of a row's key is ("player-" as ID).extended(byKey: key)"##
  let id: ID = "2026"
  let named = Div(
    id: id.named("Toast id", fileID: "Pages/Home.swift", line: 12), hx: Hx(preserve: true),
    children: [], fileID: "Kit/Toast.swift", line: 1)
  #expect(
    named.check().map(\.withValue) == [
      #"Pages/Home.swift:12: div#2026: Toast id: ID "2026""# + rule
    ])
  #expect(named.render().html == #"<div id="2026"></div>"#)
  let extended = Div(
    id: id.extended(by: "-box"), hx: Hx(preserve: true), children: [],
    fileID: "Kit/Toast.swift", line: 1)
  #expect(
    extended.check().map(\.withValue) == [
      #"Kit/Toast.swift:1: div#2026-box: Div's id "2026-box""# + rule
    ])
}

/// What no value is at fault for names the element, under a name of the id too.
@Test func aNamedIDLeavesTheOtherRefusalsOfPreserveTheElements() {
  let id: ID = "log"
  let both = Div(
    id: id.named("Toast id", fileID: "Pages/Home.swift", line: 12),
    hx: Hx(swapOOB: .replace, preserve: true), children: [], fileID: "Kit/Toast.swift", line: 1)
  #expect(both.check().count == 1)
  #expect(
    missingRefusal(
      both, line: 1, holding: ": Div's hx gives both preserve: true, ", fileID: "Kit/Toast.swift")
      == nil)
}

/// A name in CSS is no matter of ASCII, and U+00A0 is no whitespace there.
@Test(arguments: ["a", "player-1", "_x", "--x", "-a", "播放器", "e\u{301}", "a\u{A0}b"])
func preserveBesideAnIDThatIsANameInCSSIsWritten(id: String) {
  let player = Div(id: "\(id)", hx: Hx(preserve: true), children: [])
  #expect(player.check() == [])
  #expect(player.render().html == "<div id=\"\(id)\" hx-preserve=\"true\"></div>")
}

/// The id's own refusal says it.
@Test(arguments: ["", "a b"]) func preserveBesideARefusedIDIsLeftOutWithNoRefusalOfItsOwn(
  id: String
) {
  let player = Div(id: "\(id)", hx: Hx(preserve: true), children: [])
  #expect(player.check().count == 1)
  #expect(player.render().html == "<div id=\"\(id)\"></div>")
}

/// htmx 2.0.11 puts the page's element in place of the reply's before it swaps the reply's in for the page's.
@Test func preserveOfAnElementThatReplacesThePagesIsRefusedAndTheSwapWritten() {
  let line = #line + 1
  let both = Div(id: "log", hx: Hx(swapOOB: .replace, preserve: true), children: [])
  let rule =
    "Div's hx gives both preserve: true, by which htmx keeps the page's element of this id, and a swap out of band that puts this one in its place, and htmx then loses both: leave preserve: out to replace the page's; to keep the page's where it stands, leave this whole element out of the reply; only where it stands inside what the reply swaps in, leave out the swap alone, swapOOB: or the one that a kit's part adds"
  #expect(missingRefusal(both, line: line, ending: rule) == nil)
  #expect(both.render().html == #"<div id="log" hx-swap-oob="true"></div>"#)
  // The spelling that is refused for `.replace`, and written.
  let named = Div(
    id: "log", hx: Hx(swapOOB: .bySelector(.outerHTML, "#log"), preserve: true), children: [])
  #expect(named.check().map(\.rule).last == rule)
  #expect(named.render().html == ##"<div id="log" hx-swap-oob="outerHTML:#log"></div>"##)
}

/// htmx 2.0.11 reads what stands inside an element that is not swapped in itself, and then deletes the page's.
@Test func preserveOfAnElementThatDeletesThePagesIsRefusedAndTheSwapWritten() {
  let line = #line + 1
  let both = Div(id: "log", hx: Hx(swapOOB: .byID(.delete), preserve: true), children: [])
  let rule =
    "Div's hx gives both preserve: true, by which htmx keeps the page's element of this id, and a swap out of band that deletes it, and htmx deletes it: leave preserve: out to delete it, or leave this whole element out of the reply to keep it"
  #expect(missingRefusal(both, line: line, ending: rule) == nil)
  #expect(both.check().count == 1)
  #expect(both.render().html == #"<div id="log" hx-swap-oob="delete"></div>"#)
  let named = Div(
    id: "log", hx: Hx(swapOOB: .bySelector(.delete, "#log"), preserve: true), children: [])
  #expect(named.check().map(\.rule).last == rule)
  #expect(Div(id: "log", hx: Hx(swapOOB: .byID(.delete)), children: []).check() == [])
}

private let losesBoth =
  "preserve: true in the Hx given has htmx keep the page's element, and the part that takes this Hx is swapped out of band into that element's place, by which htmx loses both: leave preserve: true out of the Hx given for the reply, and the part replaces the page's element, or leave the swapped part out of the reply, and the page's element stays"
private let deletesIt =
  "preserve: true in the Hx given has htmx keep the page's element, and the part that takes this Hx is swapped out of band to delete that element, which htmx does: leave preserve: true out of the Hx given for the reply, and the part deletes the page's element, or leave the swapped part out of the reply, and the page's element stays"

/// Decision 69: the call that adds the swap knows that it loses what the `Hx` keeps, so it refuses it at the line given,
/// and the element that takes the `Hx` says nothing more, with an id or without.
@Test(
  arguments: [
    (.replace, losesBoth, "true"), (.byID(.delete), deletesIt, "delete"),
  ] as [(HxSwapOOB, String, String)])
func swappingOutOfBandAnElementThatTheHxKeepsIsRefusedOnceAtTheCall(
  swap: HxSwapOOB, rule: String, written: String
) {
  let page = Hx(request: .get("/log"), confirm: "Sure?", preserve: true)
  let added = page.swappingOOB(swap, fileID: "Pages/Jobs.swift", line: 12)
  let log = Div(id: "log", hx: added, children: [], fileID: "Kit/Log.swift", line: 1)
  #expect(
    log.check().map(\.description) == ["Pages/Jobs.swift:12: div: Hx swappingOOB: \(rule)"])
  #expect(log.render().refusals.count == 1)
  #expect(
    log.render().html
      == #"<div id="log" hx-get="/log" hx-confirm="Sure?" hx-swap-oob="\#(written)"></div>"#)
  #expect(
    Div(children: [KitRefusal(refusing: added)]).check().map(\.rule) == ["Hx swappingOOB: \(rule)"])
  let withNoID = Div(hx: added, children: []).check().map(\.rule)
  #expect(withNoID.count == 2, "\(withNoID)")
  #expect(withNoID.contains { $0.hasPrefix("Div's hx gives swapOOB: ") }, "\(withNoID)")
}

/// The swap that the call refuses for its spelling is written, and loses the element as the right one does.
@Test func swappingOutOfBandByTheOtherSpellingOfReplaceIsRefusedForThatAndForTheKeptElement() {
  let log = Div(
    id: "log", hx: Hx(preserve: true).swappingOOB(.byID(.outerHTML)), children: [])
  #expect(
    log.check().map(\.rule) == [
      "Hx swapOOB: .byID(.outerHTML) is htmx's true: write .replace",
      "Hx swappingOOB: \(losesBoth)",
    ])
  #expect(log.render().html == #"<div id="log" hx-swap-oob="outerHTML"></div>"#)
}

/// A swap of what the element holds keeps the element itself, and one by a selector puts the kept one there.
@Test func preserveBesideAnotherSwapOutOfBandIsWritten() {
  let line = Div(id: "log", hx: Hx(preserve: true).swappingOOB(.byID(.beforeend)), children: [])
  #expect(line.check() == [])
  #expect(line.render().html == #"<div id="log" hx-swap-oob="beforeend" hx-preserve="true"></div>"#)
  let moved = Div(
    id: "log", hx: Hx(swapOOB: .bySelector(.outerHTML, "main .slot"), preserve: true), children: [])
  #expect(moved.check() == [])
  #expect(
    moved.render().html
      == #"<div id="log" hx-swap-oob="outerHTML:main .slot" hx-preserve="true"></div>"#)
}

@Test func anHxConfirmingAQuestionKeepsPreserve() {
  let form = Div(id: "f", hx: Hx(preserve: true).confirming("Sure?"), children: [])
  #expect(form.render().html == #"<div id="f" hx-confirm="Sure?" hx-preserve="true"></div>"#)
}

@Test func preserveInAttributesOrADatasetNamesHx() {
  let untyped = [Attribute(name: "hx-preserve", value: "true")]
  let given = Div(id: "a", attributes: untyped, children: [], line: 1)
  let data = Div(
    id: "a", dataset: [DataAttribute(name: "hx-preserve", value: "true")], children: [], line: 2)
  #expect(
    missingRefusal(
      given, line: 1, ending: ": Div's attributes give hx-preserve: pass it as hx: Hx(…)") == nil)
  #expect(
    missingRefusal(
      data, line: 2,
      ending: "data-hx-preserve, which htmx reads as hx-preserve: pass it as hx: Hx(…)") == nil)
}

/// Decision 69: htmx's head-support extension keeps what a head holds by the attribute alone, with no id, and htmx keeps
/// an SVG shape by its id.
@Test func anElementWithoutHxIsKeptByTheAttribute() {
  let kept = [Attribute(name: "hx-preserve", value: "true")]
  let head = Head(
    title: "Jobs",
    children: [
      Link(href: "/map.css", rel: "stylesheet", attributes: kept),
      Script(src: "/map.js", attributes: kept), Style(attributes: kept, source: "p{margin:0}"),
    ])
  #expect(head.check() == [])
  #expect(
    head.render().html.hasSuffix(
      #"<link href="/map.css" rel="stylesheet" hx-preserve="true"><script src="/map.js" hx-preserve="true"></script><style hx-preserve="true">p{margin:0}</style></head>"#
    ), "\(head.render().html)")
  let shapes = SVG(children: [Circle(r: 1, id: "pin", attributes: kept)])
  #expect(shapes.check() == [])
  #expect(shapes.render().html.contains(#"id="pin" hx-preserve="true""#))
  #expect(Col(attributes: kept).render().html == #"<col hx-preserve="true">"#)
}

@Test func preserveInADatasetOfAnElementWithoutHxNamesAttributes() {
  let line = #line + 1
  let col = Col(dataset: [DataAttribute(name: "hx-preserve", value: "true")])
  #expect(
    missingRefusal(
      col, line: line,
      ending:
        #"Col's dataset gives data-hx-preserve, which htmx reads as hx-preserve: pass it as attributes: [Attribute(name: "hx-preserve", value: …)]"#
    ) == nil)
  #expect(!col.render().html.contains("hx-preserve"))
}

@Test func confirmingAnHxThatAlreadyAsksIsRefused() {
  let line = #line + 1
  let button = Button(hx: Hx(confirm: "Sure?").confirming("Delete this job?"), children: ["Delete"])
  #expect(
    missingRefusal(
      button, line: line,
      ending:
        #"Hx confirming("Delete this job?"): this Hx already asks a question: give the question once, and leave confirm: out of the Hx"#
    ) == nil)
}

@Test func confirmingWithNoWordsIsRefusedAtTheLineGiven() {
  let button = Button(
    hx: Hx().confirming(" ", fileID: "Site/Page.swift", line: 7), children: ["Delete"])
  #expect(
    missingRefusal(
      button, line: 7, holding: #"Words " " are empty or whitespace"#, fileID: "Site/Page.swift")
      == nil)
}

@Test func anHxWhoseQuestionIsBlankIsRefusedUnderItsParametersName() {
  let line = #line + 1
  let button = Button(hx: Hx(request: .delete("/jobs/7"), confirm: " "), children: ["Delete"])
  #expect(
    missingRefusal(
      button, line: line,
      ending:
        #"Hx confirm: Words " " are empty or whitespace: words name something, so write them, or leave out the parameter or child they stand in"#
    ) == nil)
  #expect(button.render().html == #"<button hx-delete="/jobs/7" hx-confirm=" ">Delete</button>"#)
}

/// Decision 58: an event filter is typed beside its modifiers, raw left for what is untyped.
@Test func aTriggersFilterIsWrittenAfterItsEvent() {
  let input = Input(
    name: "quantity",
    hx: Hx(trigger: [
      HxTrigger(.input, filter: "this.value!==''", changed: true, delay: .milliseconds(500))
    ]))
  #expect(
    input.render().html
      == #"<input name="quantity" hx-trigger="input[this.value!==''] changed delay:500ms">"#)
  #expect(input.check() == [])
}

/// htmx 2.0.11 counts a filter's brackets outside its strings, and starts a string at "/" as at a quote.
@Test func aFilterThatHtmxReadsToItsEndIsWritten() {
  let filters: [StaticString] = [
    "keys[0]", "a[b[0]]", "x/2>1/3", "k=='/'", "/a b/.test(x)", "/it's/.test(x)", "key==='['",
    #"k=='\''"#, "'a]b'==x",
  ]
  for filter in filters {
    let div = Div(
      hx: Hx(trigger: [HxTrigger(.click, filter: filter, once: true)]), children: [])
    #expect(div.check() == [])
    #expect(div.render().html.contains("once"))
  }
}

/// Unclosed, a string or a "[" goes on in what stands after the filter, whose own text then starts a trigger.
@Test func aFilterWhoseStringDoesNotEndIsRefusedAndTheTriggerLeftOut() {
  let filters: [StaticString] = ["event.clientX/2>1", "it's", "a==\"b", #"k=='\'"#, "/a"]
  for filter in filters {
    let line = #line + 1
    let trigger = HxTrigger(.click, filter: filter, target: "[href=\"/],load[alert`1`]x\"]")
    let div = Div(hx: Hx(trigger: [trigger, HxTrigger(.keyup)]), children: [])
    #expect(
      missingRefusal(
        div, line: line,
        ending:
          "HxTrigger filter \(filter.description.debugDescription): htmx starts a string at a quote and at a \"/\", a division's too, and reads what follows as its text up to the next: close it, write a division as a multiplication (event.clientX*0.5>1) and a \"/\" inside a regular expression's brackets as \\/ (/[\\/]/), which a Swift literal writes \"\\\\/\" or #\"\\/\"#, or test the condition in a Script file"
      ) == nil)
    #expect(div.render().html == #"<div hx-trigger="keyup"></div>"#)
  }
}

@Test func aFilterHoldingABracketWithNoPartnerIsRefusedAndTheTriggerLeftOut() {
  let filters: [StaticString] = ["keys[0", "keys]0", "a]b[c", "a]\u{301}b", "/[/]/.test(x/2)"]
  for filter in filters {
    let line = #line + 1
    let div = Div(hx: Hx(trigger: [HxTrigger(.click, filter: filter)]), children: [])
    #expect(
      missingRefusal(
        div, line: line,
        ending:
          "it holds a \"[\" or a \"]\" with no partner, and htmx reads a filter to the \"]\" that closes it: give each bracket its partner, write one that is text in quotes, such as key==='[', or a \"/\" inside a regular expression's brackets as \\/ (/[\\/]/), which a Swift literal writes \"\\\\/\" or #\"\\/\"#"
      ) == nil)
    #expect(div.render().html == "<div></div>")
  }
}

@Test func aBlankFilterIsRefusedAndTheTriggerLeftOut() {
  let line = #line + 1
  let div = Div(hx: Hx(trigger: [HxTrigger(.click, filter: " ")]), children: [])
  #expect(
    missingRefusal(
      div, line: line,
      ending:
        #"HxTrigger filter " ": it is empty or whitespace: write the condition, such as "this.value!==''", or leave filter: out"#
    ) == nil)
  #expect(div.render().html == "<div></div>")
}

@Test func aRawTriggerThatHtmxReadsToItsEndIsWritten() {
  let texts: [StaticString] = [
    "click[ctrlKey]", "click[ ctrlKey ]", "intersect threshold:0.5 root:(main .list)",
    "every 2s [keys[0]]",
    "click[x/2>1/3] once, keyup from:closest (form main) delay:1s",
    "click from:nextElementSibling", "click from:next .row", "input changed", "every 1s, click",
    "click from:next  once", "click from:next (once b)", "click from:closest tr:not(.a) once",
    "click from:tr:not(.a)", "click from:(tr a[title='('])",
    "click from:{form main} once", "click target:(a, b)", "click[ctrlKey]once",
    "click from:next (  )",
    "click from:tr:not(.a):not(.b) once", "click[/[^\\/]+/.test(x)]",
    #"click[/[\/]/.test(x)]"#, #"click from:.a\(b"#, #"click from:closest .a\(b once"#,
    #"click from:(.a\(b c) once"#, #"click from:closest (.a\,b)"#, #"click from:tr:not(.a\)b)"#,
    "click from:([title='a b'])", #"click from:[title="a(b"] once"#,
    #"click from:closest [title="a(b"]"#,
    "click from:next  delay:1s", "every 1.5s", "every 2m[a]", "every 500", "click delay:.5s",
    "click throttle:1e3ms delay:0s", "click queue:all, intersect threshold:0.5",
    "click delay:0 throttle:0ms", "every 1.1s", "every 0.3s", "every 1.005s", "every 2.007s",
    "every 0.5m",
    "every 0.00005m", "every 1e3ms", "every 2147483647", "every 2147483647ms",
    "every 2147483.647s", "every 35791.3941m", "click delay:2147483.647s throttle:2147483647ms",
  ]
  for text in texts {
    let div = Div(hx: Hx(trigger: [.raw(text), HxTrigger(.keyup)]), children: [])
    #expect(div.check() == [])
    #expect(div.render().html.hasSuffix(", keyup\"></div>"))
  }
}

/// Each would take the trigger after it, or part of it, for its own.
@Test func aRawTriggerThatHtmxReadsPastIsRefusedAndLeftOut() {
  let modifiers =
    "once, changed, consume, delay:, throttle:, from:, target:, queue:, root: or threshold:, or a comma before another trigger"
  let selector =
    "close it, or name a selector's elements by a class, or by an attribute selector with its value in quotes, such as [id=\"a/b\"]"
  let filter = "htmx reads a filter to the \"]\" that closes its \"[\", and none does: close it"
  let blank =
    " is empty or whitespace: write the condition, such as [this.value!==''], or leave the brackets out"
  let event =
    "htmx reads an event's name first in each trigger: write one before a \"[\", and a comma only between two triggers"
  let next = "write one after it, or the sibling as from:nextElementSibling"
  let previous = "write one after it, or the sibling as from:previousElementSibling"
  let cut =
    "htmx reads a selector in parentheses, which one with a space or a comma needs, to its first \")\" or \"}\": give each selector an HxTrigger of its own, or name the elements by a class"
  let droppedString =
    " where a selector begins with it, as it does each string, from a quote or a \"/\" to its next, that holds a \"(\" or a \"{\": begin the selector with an element's name, a class or an attribute selector, such as [title=\"a(b\"]"
  let name =
    "an event name holds no whitespace, comma, \"[\", \"/\" or quote, which htmx reads as the name's end or a string's start: dispatch the event under a name without them, such as \"cart:updated\"; give a filter as HxTrigger(_:filter:)"
  let brackets =
    "a \"/\" inside a regular expression's brackets as \\/ (/[\\/]/), which a Swift literal writes \"\\\\/\" or #\"\\/\"#"
  let openString =
    "close it, write a division as a multiplication (event.clientX*0.5>1) and \(brackets), or test the condition in a Script file"
  let filterEnd = " after it: write \(brackets), or after the filter " + modifiers
  let interval =
    "htmx reads an interval after every, a number above zero and ms, s or m, and none stands there: write one, such as every 2s"
  let unit =
    "write the unit right after the number, such as every 2s, and leave out what else follows"
  let everys =
    " as the interval of every, which takes a number above zero and ms, s or m: write one there, such as every 2s"
  let tooLong =
    ", a browser's timer waits at most 2147483647 ms (about 24.8 days); give a shorter duration"
  let part = ", htmx reads whole milliseconds; give a multiple of 1 ms"
  let whole =
    "write the whole selector in parentheses, such as from:(form .row) or from:closest (form .row)"
  let afterSelector = ", or after the selector " + modifiers
  let dropped = ", and drops what follows it: write " + modifiers
  let texts: [(StaticString, String)] = [
    ("click[event.clientX/2>1]", openString),
    ("click from:a/b", selector), ("click target:'a", selector), ("click[a", filter),
    ("click[ ]", "\"click[ ]\": the filter after click" + blank),
    ("every 1s [\t]", "the filter after every" + blank),
    ("click[\u{3000}\u{FEFF}] once", "the filter after click" + blank),
    ("click[\u{200B}]", "the filter after click" + blank),
    ("click[]", "the filter after click" + blank),
    ("click[a], keyup[ ] from:a/b", "the filter after keyup" + blank),
    ("click]b [", "htmx has no modifier [" + dropped),
    ("click from:(form main", "to the next \")\" or \"}\", and none follows: close it"),
    ("click from:next", next), ("click from:previous", previous), ("click,", event),
    (
      "click from:next once",
      "htmx reads once as the selector of from:next, and no modifier: " + next
    ),
    (
      "click from:previous delay:500ms",
      "htmx reads delay:500ms as the selector of from:previous, and no modifier: " + previous
    ),
    ("click from:next target:(a, b)", next), ("click from:closest", "such as from:closest form"),
    ("click from:find consume", "and no modifier: write one after it, such as from:find form"),
    (
      "click from:closest  once",
      "from:closest has no selector: write one after it, such as from:closest form"
    ),
    ("click from:(tr:not(.a))", cut), ("click target:(tr:not(.a), b)", cut),
    ("click from:next (a:not(.b) c)", cut), ("cart/updated", name), ("cart/a b/c", name),
    ("'cart", name),
    ("click from:(tr:not(.a)", cut), ("click from:tr:not(.a, .b)", cut),
    ("click from:next tr:not(.a, .b)", cut), ("click target:tr:not(.a .b)", cut),
    ("click from:tr:not([id=a/b])", selector), ("click from:(a/b)", selector),
    (
      "click from:find (  )",
      "from:find has no selector: write one after it, such as from:find form"
    ),
    ("click[/[/]/.test(x/2)]", "and has no modifier /.test(x/" + filterEnd),
    ("click[/[/]/.test(x)]", openString),
    ("click[/[^/]+/.test(x)]", "and has no modifier +" + filterEnd),
    ("click[/^[^/]+$/.test(x)] once", "and has no modifier +" + filterEnd),
    ("every 2s [/[^/]*$/.test(x)]", brackets),
    (
      "click[a]'b'",
      "htmx ends a filter at the \"]\" that closes its \"[\", and has no modifier 'b'" + filterEnd
    ),
    ("click[a] from:a/b", selector),
    ("click foo, input[a/2>1]", "htmx has no modifier foo" + dropped),
    (",click", event), ("[a]", event), ("click foo", "htmx has no modifier foo" + dropped),
    ("click delay", "write it as delay:…"),
    (#"click from:(.a\)b)"#, cut), (#"click from:(tr:not(.a\()"#, cut),
    (
      "click from:closest  form",
      "of from:closest after one space, and more than one stands there: write one space, as in from:closest form"
    ),
    (
      "click from:next  .row",
      "of from:next after one space, and more than one stands there: write one space, as in from:next form"
    ),
    ("click from:find  (tr a)", "write one space, as in from:find form"),
    ("click from:[title='a b']", "and has no modifier 'a b' after it: " + whole + afterSelector),
    ("click from:closest form .x", "and has no modifier . after it: " + whole + afterSelector),
    ("click target:form main", "in parentheses, such as target:(form .row)" + afterSelector),
    ("intersect root:closest .list", "in parentheses, such as root:(form .row)" + afterSelector),
    ("click from:form once main", "htmx has no modifier main" + dropped),
    ("every", interval), ("every, click", interval), ("every [a]", interval),
    ("every once", "htmx reads once" + everys), ("every 1h", "htmx reads 1h" + everys),
    ("every 0s", "htmx reads 0s" + everys), ("every -1s", "htmx reads -1s" + everys),
    ("every 2 s", unit), ("every 5 minutes, click", unit), ("every 500 once", unit),
    ("every 36000m", "\"every 36000m\": in every 36000m" + tooLong),
    ("every 2147483648", "in every 2147483648" + tooLong),
    ("every 2147483648ms", "in every 2147483648ms" + tooLong),
    ("every 2147483.648s", "in every 2147483.648s" + tooLong),
    // No decimal of minutes is the limit itself, which 3 does not divide: these two are the nearest of whole ms.
    ("every 35791.39415m", "in every 35791.39415m" + tooLong),
    ("every 1e999s", "in every 1e999s" + tooLong),
    ("click delay:36000m", "in delay:36000m" + tooLong),
    ("click once throttle:36000m, load", "in throttle:36000m" + tooLong),
    ("every 0.4ms", "in every 0.4ms" + part), ("every 1.5ms [a]", "in every 1.5ms" + part),
    ("every 0.0005s", "in every 0.0005s" + part), ("every 0.4", "in every 0.4" + part),
    ("click delay:0.4ms", "in delay:0.4ms" + part),
    ("click delay:0.5 once", "in delay:0.5" + part),
    ("click throttle:1.5ms", "in throttle:1.5ms" + part),
    ("every 0.5 s", unit),
    (
      "click delay:0.5 s",
      "write the unit right after the number, such as delay:500ms, or after the time " + modifiers
    ),
    (
      "click delay:2 s",
      "write the unit right after the number, such as delay:500ms, or after the time " + modifiers
    ),
    (
      "click throttle:2 s",
      "write the unit right after the number, such as throttle:500ms, or after the time "
        + modifiers
    ),
    (#"click from:"a(" .btn)"#, #"htmx drops "a(""# + droppedString),
    ("click from:closest /a(/ .btn)", "htmx drops /a(/" + droppedString),
    ("click target:'{a' .btn} once", "htmx drops '{a'" + droppedString),
    (#"click from:"a(""#, #"htmx drops "a(""# + droppedString),
    (#"click from:"a( .btn)"#, selector),
    (#"click from:.a\,b"#, "an escaped one too: " + whole),
    (#"click from:closest .a\,b once"#, "an escaped one too: " + whole),
    (
      #"click target:.a\ b"#,
      "an escaped one too: write the whole selector in parentheses, such as target:(form .row)"
    ),
    (
      "click delay:once",
      "htmx reads once as the value of delay:, which takes a number, zero or more, and ms, s or m: write one there, such as delay:500ms"
    ),
    (
      "click throttle:2S",
      "htmx reads 2S as the value of throttle:, which takes a number, zero or more, and ms, s or m: write one there, such as throttle:500ms"
    ),
    (
      "click delay: 500ms",
      "htmx reads a value right after delay:, and none stands there: write one there, such as delay:500ms"
    ),
    ("click delay:-1s", "write one there, such as delay:500ms"),
    (
      "click queue:once",
      "htmx reads once as the value of queue:, and no modifier: write one there, such as queue:last"
    ),
    ("intersect threshold:once", "write one there, such as threshold:0.5"),
    (
      "click from:once",
      "htmx reads once as the value of from:, and no modifier: write one there, such as from:body"
    ),
    (
      "click target: once",
      "htmx reads a value right after target:, and none stands there: write one there, such as target:.row"
    ),
    ("intersect root:()", "write one there, such as root:.list"),
    (
      "every 1s once",
      "htmx reads every, its interval and a filter, and no modifier after them: leave out what follows"
    ),
  ]
  for (text, rule) in texts {
    let line = #line + 1
    let div = Div(hx: Hx(trigger: [.raw(text), HxTrigger(.keyup)]), children: [])
    #expect(missingRefusal(div, line: line, ending: rule) == nil)
    #expect(div.render().html == #"<div hx-trigger="keyup"></div>"#)
  }
}

/// htmx splits hx-sync at each ":" and takes the first two pieces: here the selector "closest form" and the strategy
/// "not(.busy)", which is none.
@Test(arguments: [
  (HxSelector.closest("form:not(.busy)"), "form:not(.busy)"), (.css("form:hover"), "form:hover"),
])
func aColonInASyncsSelectorIsRefused(selector: HxSelector, written: String) {
  for sync in [HxSync(selector), HxSync(selector, strategy: .abort)] {
    let line = #line + 1
    let div = Div(hx: Hx(sync: sync), children: [])
    #expect(
      div.check().map(\.withValue) == [
        "AcceptanceTests/HxTests.swift:\(line): div: HxSync selector \"\(written)\": htmx splits hx-sync at each \":\" and reads what follows the first as the strategy: name the element by an id, a class or an attribute that holds none"
      ])
  }
}

private let commaInAName =
  ": htmx splits hx-params at each comma: give each parameter as a name of its own, and give one whose name holds a comma another name"
private let blankName =
  ": it is empty or whitespace, which names no parameter: leave it out of the list"
private let spacedName =
  ": htmx takes the whitespace off a name's ends, and this one is then another: write it without"

/// htmx's filterValues splits the list at each comma and trims each piece: a name from data that it reads otherwise is
/// a parameter sent that was to be left out, or left out that was to be sent.
@Test(arguments: [
  ("a,b", commaInAName), ("", blankName), ("\u{FEFF}", blankName), (" a", spacedName),
  ("a\u{A0}", spacedName),
])
func aParametersNameHtmxReadsOtherwiseIsRefused(name: String, rest: String) {
  for params in [HxParams.only(["id", name]), .not(["id", name])] {
    let line = #line + 1
    let div = Div(hx: Hx(params: params), children: [])
    #expect(
      div.check().map(\.withValue) == [
        "AcceptanceTests/HxTests.swift:\(line): div: Hx params name \"\(name)\"\(rest)"
      ])
    // Decision 53: "not a,b" would send the parameter "a,b", and "a,b" the parameters "a" and "b".
    #expect(div.render().html == #"<div hx-params="none"></div>"#)
  }
}

/// The whole value is one of htmx's words, or begins with "not ", so the list is read as another. No parameter is sent
/// then, as to send what the page did not name is what the refusal is there to stop.
@Test(arguments: [
  (["*"], "every parameter: write .all"), (["none"], "no parameter: write .noParams"),
  (["not x", "id"], "a list of the parameters to leave out: write .not([…])"),
])
func aListThatHtmxReadsAsItsWordIsRefusedAndSendsNoParameter(names: [String], read: String) {
  let line = #line + 1
  let div = Div(hx: Hx(params: .only(names)), children: [])
  #expect(
    div.check().map(\.withValue) == [
      "AcceptanceTests/HxTests.swift:\(line): div: Hx params .only name \"\(names[0])\": htmx reads the list that begins with it as \(read), or give the parameter another name"
    ])
  #expect(div.render().html == #"<div hx-params="none"></div>"#)
}

/// An empty hx-params is no hx-params to htmx, which then sends every parameter.
@Test func aListOfNoNameSendsNoParameter() {
  for names in [[], [""]] {
    #expect(
      Div(hx: Hx(params: .only(names)), children: []).render().html
        == #"<div hx-params="none"></div>"#)
  }
}

/// htmx compares the whole value with its words, so one of them is a name where another stands before it, and after
/// "not ".
@Test func aWordOfHtmxsThatItReadsAsANameIsTaken() {
  for params in [
    HxParams.only(["id", "none", "*", "not x"]), .only(["*", "id"]), .not(["*"]), .not(["none"]),
    .not(["not x"]),
  ] {
    #expect(Div(hx: Hx(params: params), children: []).check() == [])
  }
}
