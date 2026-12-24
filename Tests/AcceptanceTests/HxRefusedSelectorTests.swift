import Testing
import TypedHTML

// Decision 53: what is written where a selector is refused, which htmx 2.0.11 would read otherwise than it is given.

/// The start tag as htmx reads its attributes.
private func written(_ hx: Hx) -> String {
  Div(id: "own", hx: hx, children: []).render().html
    .replacing("&lt;", with: "<").replacing("&gt;", with: ">")
}

private let refused: [HxSelector] = [
  .css(""), .closest(" "), .css("#"), .css("<form/>"), .css("document"), .css("closest tr"),
  .css("[title='a/>b,c']"), .find("[title='a/>b,c']"), .id(""),
]

/// With a target that nothing is, htmx reports `htmx:targetError` and sends no request. With `unset` the element is its own
/// target, or the body is under `hx-boost`. An `hx-sync` with a selector that finds nothing throws, and `unset` is none.
@Test(arguments: refused + [.inherit])
func aRefusedTargetFindsNothingAndARefusedSyncIsUnset(selector: HxSelector) {
  let hx = Hx(target: selector, sync: HxSync(selector, strategy: .abort))
  #expect(!Div(hx: hx, children: []).check().isEmpty)
  #expect(written(hx) == #"<div id="own" hx-target=":not(*)" hx-sync="unset"></div>"#)
}

/// Where none is left the list finds nothing, which htmx logs. At `unset` a descendant's `.inherit` throws, and its
/// request is not sent.
@Test(arguments: refused)
func aRefusedSelectorOfAListIsLeftOutAlone(selector: HxSelector) {
  let list = [HxSelector.css("p"), selector, .find("a,b")]
  #expect(
    written(Hx(indicator: list, disabledElt: list, include: list))
      == "<div id=\"own\" hx-indicator=\"p, find <a,b/>\" hx-disabled-elt=\"p, find <a,b/>\" hx-include=\"p, find <a,b/>\"></div>"
  )
  let alone = [selector]
  #expect(
    written(Hx(indicator: alone, disabledElt: alone, include: alone))
      == #"<div id="own" hx-indicator=":not(*)" hx-disabled-elt=":not(*)" hx-include=":not(*)"></div>"#
  )
}

@Test func aSelectorThatAListAloneRefusesIsLeftOutOfIt() {
  #expect(
    written(
      Hx(include: [
        .this, .find("a"), .css("[title='<']"), .css("[title='a,inherit,b']"), .css("p"),
      ]))
      == #"<div id="own" hx-include="find a, p"></div>"#)
}

@Test func aSyncsSelectorWithAColonIsWrittenUnset() {
  #expect(
    written(Hx(sync: HxSync(.closest("form:not(.busy)"), strategy: .drop)))
      == #"<div id="own" hx-sync="unset"></div>"#)
}

/// `unset` is htmx's word where it is the whole attribute. Else it is an element's name, and htmx throws where it finds
/// none, so the request is not sent.
@Test func aSyncOfUnsetThatIsNotTheWholeAttributeIsRefused() {
  let refusals = { (sync: HxSync) in
    Div(hx: Hx(sync: sync, fileID: "Pages/Jobs.swift", line: 42), children: []).check()
      .map(\.withValue)
  }
  for (css, sync) in [
    ("unset", HxSync(.css("unset"), strategy: .abort)),
    (" unset", HxSync(.css(" unset"), strategy: .drop)), ("unset ", HxSync(.css("unset "))),
  ] {
    #expect(
      refusals(sync) == [
        "Pages/Jobs.swift:42: div: HxSync selector \"\(css)\" is to htmx an element named unset beside a strategy or a space, and where it finds none it sends no request: write HxSync(.css(\"unset\")), with no strategy, to drop an ancestor's hx-sync, or name the element whose requests this one waits for"
      ])
    #expect(written(Hx(sync: sync)) == #"<div id="own" hx-sync="unset"></div>"#)
  }
  #expect(refusals(HxSync(.css("unset"))) == [])
  #expect(refusals(HxSync(.closest("unset"), strategy: .abort)) == [])
}

/// Nothing of the reply is swapped in. With `unset` the whole reply is, and a part that loads itself from the page that
/// holds it brings itself in again without end.
@Test(arguments: ["", "#", "<h1/>"])
func aRefusedSelectFindsNothing(css: String) {
  #expect(written(Hx(select: "\(css)")) == #"<div id="own" hx-select=":not(*)"></div>"#)
}

/// The element is swapped nowhere, not by its id and not with the rest of the reply. The swap finds no element, as `none` at
/// one that is found still takes the page's `hx-preserve`d elements of the ids that it holds.
@Test(arguments: ["", "#", "<ul/>", "next", "[title='a/>b,c']"])
func aRefusedSelectorOfAnOutOfBandSwapSwapsNothing(css: String) {
  let swap = HxSwapOOB.bySelector(.beforeend, "\(css)")
  #expect(written(Hx(swapOOB: swap)) == #"<div id="own" hx-swap-oob="none::not(*)"></div>"#)
  #expect(written(Hx().swappingOOB(swap)) == #"<div id="own" hx-swap-oob="none::not(*)"></div>"#)
}

/// htmx finds the element that these name: their spelling alone is refused, or the id where the element takes it.
@Test func aSelectorThatHtmxReadsAsItIsMeantIsWrittenThoughRefused() {
  let hx = Hx(
    target: .css("#list"), include: [.id("a b")], swapOOB: .bySelector(.innerHTML, "#log"))
  #expect(Div(hx: hx, children: []).check().count == 3)
  #expect(
    written(hx)
      == ##"<div id="own" hx-target="#list" hx-include="#a\000020b" hx-swap-oob="innerHTML:#log"></div>"##
  )
}
