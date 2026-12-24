import Foundation
import SourceRules
import Testing
import TypedHTML

// What each case of an enum of keywords, written by hand for htmx, a button's command or SVG, writes into the page. A swapped or misspelt word gives a valid page that does
// another thing, which neither the compiler nor check() sees. Each table holds the cases its enum declares, read from
// the source, so a new case fails here until its word stands beside it.

/// The names of the cases `name` declares in a file of Sources/TypedHTML, in its order.
func declaredCases(ofEnum name: String, in file: String) throws -> [String] {
  let source = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
    .deletingLastPathComponent().appending(path: "Sources/TypedHTML/\(file)")
  let tokens = lex(try String(contentsOf: source, encoding: .utf8))
  let start = try #require(
    tokens.indices.dropFirst().first {
      tokens[$0 - 1].code == "enum" && tokens[$0].code == name
    }, "Sources/TypedHTML/\(file) declares no enum \(name)")
  var cases: [String] = []
  var depth = 0
  for index in tokens.indices[start...] {
    switch tokens[index].code {
    case "{", "(": depth += 1
    case "}", ")":
      depth -= 1
      if depth == 0 { return cases }
    case let word?:
      // Directly in the enum's body a comma stands between two cases alone.
      if depth == 1, ["case", ","].contains(tokens[index - 1].code) { cases.append(word) }
    case nil: break
    }
  }
  return cases
}

/// What is wrong: a case with no row, a word written otherwise, or one `check()` refuses.
private func wordFaults<Value>(
  _ rows: [(value: Value, word: String)], ofEnum name: String, in file: String = "Hx.swift",
  written: (Value) -> any Node, as html: (String) -> String
) throws -> [String] {
  let declared = try declaredCases(ofEnum: name, in: file)
  let given = rows.map { String("\($0.value)".prefix { $0 != "(" }) }
  var faults = declared.isEmpty ? ["no case read of \(name) in Sources/TypedHTML/\(file)"] : []
  if given != declared {
    faults.append("\(name) declares \(declared), and the rows are \(given): give each case its row")
  }
  for row in rows {
    let node = written(row.value)
    let found = node.render().html
    if found != html(row.word) {
      faults.append("\(row.value) writes \(found), not \(html(row.word))")
    }
    faults += node.check().map(\.withValue)
  }
  return faults
}

@Test func theWordsOfHxEventAreTheEventsNames() throws {
  #expect(
    try wordFaults(
      [
        (.click, "click"), (.dblclick, "dblclick"), (.change, "change"), (.input, "input"),
        (.submit, "submit"), (.keyup, "keyup"), (.keydown, "keydown"), (.focus, "focus"),
        (.blur, "blur"), (.mouseenter, "mouseenter"), (.mouseleave, "mouseleave"), (.load, "load"),
        (.revealed, "revealed"), (.intersect, "intersect"),
        (.custom("cart:updated"), "cart:updated"),
      ] as [(HxEvent, String)], ofEnum: "HxEvent",
      written: { Div(hx: Hx(trigger: [HxTrigger($0)]), children: []) },
      as: { "<div hx-trigger=\"\($0)\"></div>" }) == [])
}

@Test func theWordsOfHxTriggerSourceAreHtmxs() throws {
  #expect(
    try wordFaults(
      [(.document, "document"), (.window, "window"), (.element(.closest("form")), "closest form")]
        as [(HxTriggerSource, String)], ofEnum: "HxTriggerSource",
      written: { Div(hx: Hx(trigger: [HxTrigger(.click, from: $0)]), children: []) },
      as: { "<div hx-trigger=\"click from:\($0)\"></div>" }) == [])
}

@Test func theWordsOfHxQueueAreHtmxs() throws {
  #expect(
    try wordFaults(
      [(.first, "first"), (.last, "last"), (.all, "all"), (.noQueue, "none")]
        as [(HxQueue, String)],
      ofEnum: "HxQueue",
      written: { Div(hx: Hx(trigger: [HxTrigger(.click, queue: $0)]), children: []) },
      as: { "<div hx-trigger=\"click queue:\($0)\"></div>" }) == [])
}

@Test func theWordsOfHxSelectorAreHtmxs() throws {
  let rows: [(HxSelector, String)] = [
    (.this, "this"), (.id("list"), "#list"), (.css("main tr"), "main tr"),
    (.closest("tr"), "closest tr"), (.find("tr"), "find tr"), (.next("tr"), "next tr"),
    (.previous("tr"), "previous tr"), (.nextSibling, "next"), (.previousSibling, "previous"),
    (.inherit, "inherit"),
  ]
  #expect(
    try wordFaults(
      rows, ofEnum: "HxSelector",
      written: { Div(hx: Hx(include: [$0]), children: []) },
      as: { "<div hx-include=\"\($0)\"></div>" }) == [])
  // Each of htmx's words given as CSS is refused, as htmx would read the word.
  for case (let selector, let word) in rows {
    if case .id = selector { continue }
    if case .css = selector { continue }
    let refusals = Div(hx: Hx(target: .css("\(word)")), children: []).check().map(\.withValue)
    let keyword = word.prefix { $0 != " " }
    let want = " starts with htmx's keyword \(keyword): use .\(keyword)"
    #expect(refusals.map { $0.contains(want) } == [true], "\(refusals)")
  }
}

@Test func theWordsOfHxSwapStyleAreHtmxs() throws {
  #expect(
    try wordFaults(
      [
        (.innerHTML, "innerHTML"), (.outerHTML, "outerHTML"), (.textContent, "textContent"),
        (.beforebegin, "beforebegin"), (.afterbegin, "afterbegin"), (.beforeend, "beforeend"),
        (.afterend, "afterend"), (.delete, "delete"), (.noSwap, "none"),
      ] as [(HxSwapStyle, String)], ofEnum: "HxSwapStyle",
      written: { Div(hx: Hx(swap: HxSwap($0)), children: []) },
      as: { "<div hx-swap=\"\($0)\"></div>" }) == [])
}

@Test func theWordsOfHxScrollAreHtmxs() throws {
  #expect(
    try wordFaults(
      [
        (.top, "top"), (.bottom, "bottom"), (.topOf("#log"), "#log:top"),
        (.bottomOf("#log"), "#log:bottom"),
      ] as [(HxScroll, String)], ofEnum: "HxScroll",
      written: { Div(hx: Hx(swap: HxSwap(.innerHTML, scroll: $0)), children: []) },
      as: { "<div hx-swap=\"innerHTML scroll:\($0)\"></div>" }) == [])
}

@Test func theWordsOfHxShowAreHtmxs() throws {
  #expect(
    try wordFaults(
      [
        (.top, "top"), (.bottom, "bottom"), (.topOf("#log"), "#log:top"),
        (.bottomOf("#log"), "#log:bottom"), (.windowTop, "window:top"),
        (.windowBottom, "window:bottom"), (.noScroll, "none"),
      ] as [(HxShow, String)], ofEnum: "HxShow",
      written: { Div(hx: Hx(swap: HxSwap(.innerHTML, show: $0)), children: []) },
      as: { "<div hx-swap=\"innerHTML show:\($0)\"></div>" }) == [])
}

@Test func theWordsOfHxParamsAreHtmxs() throws {
  #expect(
    try wordFaults(
      [
        (.all, "*"), (.noParams, "none"), (.only(["name", "email"]), "name,email"),
        (.not(["secret", "token"]), "not secret,token"),
      ] as [(HxParams, String)], ofEnum: "HxParams",
      written: { Div(hx: Hx(params: $0), children: []) },
      as: { "<div hx-params=\"\($0)\"></div>" }) == [])
}

@Test func theWordsOfHxSyncStrategyAreHtmxs() throws {
  #expect(
    try wordFaults(
      [
        (.drop, "drop"), (.abort, "abort"), (.replace, "replace"), (.queue, "queue"),
        (.queueFirst, "queue first"), (.queueLast, "queue last"), (.queueAll, "queue all"),
      ] as [(HxSyncStrategy, String)], ofEnum: "HxSyncStrategy",
      written: { Div(hx: Hx(sync: HxSync(.this, strategy: $0)), children: []) },
      as: { "<div hx-sync=\"this:\($0)\"></div>" }) == [])
}

/// Decision 55. The generator holds the set of the words to the page's, not which case writes which.
@Test func theWordsOfButtonCommandAreItsCasesOwn() throws {
  #expect(
    try wordFaults(
      [
        (.togglePopover, "toggle-popover"), (.showPopover, "show-popover"),
        (.hidePopover, "hide-popover"), (.close, "close"), (.requestClose, "request-close"),
        (.showModal, "show-modal"), (.custom("--save-draft"), "--save-draft"),
      ] as [(ButtonCommand, String)], ofEnum: "ButtonCommand", in: "ButtonCommand.swift",
      written: { Button(command: $0, children: ["Save"]) },
      as: { "<button command=\"\($0)\">Save</button>" }) == [])
}

@Test func theWordsOfStrokeLinecapAreSVGs() throws {
  #expect(
    try wordFaults(
      [(.butt, "butt"), (.round, "round"), (.square, "square")] as [(StrokeLinecap, String)],
      ofEnum: "StrokeLinecap", in: "SVG.swift", written: { SVG(strokeLinecap: $0, children: []) },
      as: { svg("stroke-linecap=\"\($0)\"") }) == [])
}

@Test func theWordsOfStrokeLinejoinAreSVGs() throws {
  #expect(
    try wordFaults(
      [
        (.miter, "miter"), (.miterClip, "miter-clip"), (.round, "round"), (.bevel, "bevel"),
        (.arcs, "arcs"),
      ] as [(StrokeLinejoin, String)],
      ofEnum: "StrokeLinejoin", in: "SVG.swift", written: { SVG(strokeLinejoin: $0, children: []) },
      as: { svg("stroke-linejoin=\"\($0)\"") }) == [])
}

@Test func theWordsOfSVGAlignmentAreSVGs() throws {
  #expect(
    try wordFaults(
      [
        (.xMinYMin, "xMinYMin"), (.xMidYMin, "xMidYMin"), (.xMaxYMin, "xMaxYMin"),
        (.xMinYMid, "xMinYMid"), (.xMidYMid, "xMidYMid"), (.xMaxYMid, "xMaxYMid"),
        (.xMinYMax, "xMinYMax"), (.xMidYMax, "xMidYMax"), (.xMaxYMax, "xMaxYMax"),
      ] as [(SVGAlignment, String)], ofEnum: "SVGAlignment", in: "SVG.swift",
      written: { SVG(preserveAspectRatio: .align($0, .meet), children: []) },
      as: { svg("preserveAspectRatio=\"\($0) meet\"") }) == [])
}

@Test func theWordsOfSVGMeetOrSliceAreSVGs() throws {
  #expect(
    try wordFaults(
      [(.meet, "meet"), (.slice, "slice")] as [(SVGMeetOrSlice, String)],
      ofEnum: "SVGMeetOrSlice", in: "SVG.swift",
      written: { SVG(preserveAspectRatio: .align(.xMidYMid, $0), children: []) },
      as: { svg("preserveAspectRatio=\"xMidYMid \($0)\"") }) == [])
}

private func svg(_ attribute: String) -> String {
  "<svg xmlns=\"http://www.w3.org/2000/svg\" \(attribute)></svg>"
}
