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

/// `unset` and no missing attribute, by which an ancestor's would be inherited in its place: a form's target would be
/// what the page's is.
@Test(arguments: refused + [.inherit])
func aRefusedSelectorThatStandsAloneIsWrittenUnset(selector: HxSelector) {
  let hx = Hx(target: selector, sync: HxSync(selector, strategy: .abort))
  #expect(!Div(hx: hx, children: []).check().isEmpty)
  #expect(written(hx) == #"<div id="own" hx-target="unset" hx-sync="unset"></div>"#)
}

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
      == #"<div id="own" hx-indicator="unset" hx-disabled-elt="unset" hx-include="unset"></div>"#)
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

/// hx-select.html: "unset" ignores an ancestor's, and the whole reply is swapped.
@Test(arguments: ["", "#", "<h1/>"])
func aRefusedSelectIsWrittenUnset(css: String) {
  #expect(written(Hx(select: "\(css)")) == #"<div id="own" hx-select="unset"></div>"#)
}

/// The element is swapped nowhere, not by its id and not with the rest of the reply.
@Test(arguments: ["", "#", "<ul/>", "next", "[title='a/>b,c']"])
func aRefusedSelectorOfAnOutOfBandSwapSwapsNothing(css: String) {
  let swap = HxSwapOOB.bySelector(.beforeend, "\(css)")
  #expect(written(Hx(swapOOB: swap)) == #"<div id="own" hx-swap-oob="none:html"></div>"#)
  #expect(written(Hx().swappingOOB(swap)) == #"<div id="own" hx-swap-oob="none:html"></div>"#)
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
