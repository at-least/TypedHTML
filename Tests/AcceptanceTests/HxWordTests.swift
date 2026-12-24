import Testing
import TypedHTML

// Decision 27: a text of a page's data that htmx 2.0.11 reads as a word of its own.

private let place: StaticString = "Pages/Jobs.swift"

/// getClosestAttributeValue gives nothing for "unset", so the request has no hx-params and sends every parameter; with
/// another name beside it, or after "not ", it is a name.
@Test func aListOfUnsetAloneIsRefusedAndSendsNoParameter() {
  let div = Div(hx: Hx(params: .only(["unset"]), fileID: place, line: 42), children: [])
  #expect(
    div.check().map(\.withValue) == [
      "Pages/Jobs.swift:42: div: Hx params .only name \"unset\": htmx reads the list that begins with it as no hx-params, which sends every parameter: write .all, or give the parameter another name"
    ])
  #expect(div.render().html == #"<div hx-params="none"></div>"#)
  for params in [HxParams.only(["unset", "id"]), .only(["id", "unset"]), .not(["unset"])] {
    #expect(Div(hx: Hx(params: params), children: []).check() == [])
  }
}

private let asksNothing =
  "Words \"unset\" ask nothing, as htmx reads them as no question and sends the request: ask in other words, or, to ask nothing under an ancestor that asks, leave the question out and put this element alone in one whose Hx has disinherit: .only([.confirm])"

/// The question is asked all the same: "unset " is no word of htmx's.
@Test func aQuestionOfUnsetIsRefusedAndAsked() {
  let asked = Div(hx: Hx(confirm: "unset", fileID: place, line: 42), children: [])
  let added = Div(
    hx: Hx(boost: true).confirming("unset", fileID: place, line: 42), children: [])
  #expect(
    asked.check().map(\.withValue) == ["Pages/Jobs.swift:42: div: Hx confirm: " + asksNothing])
  #expect(
    added.check().map(\.withValue) == ["Pages/Jobs.swift:42: div: " + asksNothing])
  #expect(asked.render().html == #"<div hx-confirm="unset "></div>"#)
  #expect(added.render().html == #"<div hx-confirm="unset " hx-boost="true"></div>"#)
  #expect(Div(hx: Hx(confirm: "unset it?"), children: []).check() == [])
}

/// htmx asks nothing for an empty hx-confirm and sends the request, and asks for a space, though it says nothing.
@Test(arguments: [("", " "), (" ", " "), ("\u{200B}", "\u{200B}")])
func aBlankQuestionIsRefusedAndAsked(blank: Words, written: String) {
  for hx in [Hx(confirm: blank), Hx().confirming(blank)] {
    let div = Div(hx: hx, children: [])
    #expect(div.check().count == 1)
    #expect(div.render().html == "<div hx-confirm=\"\(written)\"></div>")
  }
}

/// htmx takes an empty hx-push-url for none, and pushes an ancestor's, or the request's address.
@Test func anEmptyAddressToPushIsRefusedAndNotPushed() {
  let div = Div(hx: Hx(pushURL: .url(""), fileID: place, line: 42), children: [])
  #expect(
    div.check().map(\.withValue) == [
      "Pages/Jobs.swift:42: div: HxPushURL.url(\"\"): htmx reads it as no hx-push-url, and pushes an ancestor's or the request's address: give the address, or write .false to push none"
    ])
  #expect(div.render().html == #"<div hx-push-url="false"></div>"#)
}

/// An address relative to the page's, which htmx compares with its words first.
@Test(arguments: ["unset", "true", "false"])
func anAddressToPushThatIsAWordOfHtmxsIsRefusedAndNotPushed(word: String) {
  let div = Div(hx: Hx(pushURL: .url(URLValue(word)), fileID: place, line: 42), children: [])
  #expect(
    div.check().map(\.withValue) == [
      "Pages/Jobs.swift:42: div: HxPushURL.url(\"\(word)\"): htmx reads it as a word of its own, not as an address: write it after \"./\""
    ])
  #expect(div.render().html == #"<div hx-push-url="false"></div>"#)
  let relative = Div(hx: Hx(pushURL: .url(URLValue("./" + word))), children: [])
  #expect(relative.check() == [])
}
