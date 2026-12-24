import Testing
import TypedHTML

@Test func aDecorativeImageWritesAnEmptyAltAndNoEndTag() {
  #expect(Img(alt: .decorative, src: "/rule.png").render().html == #"<img alt="" src="/rule.png">"#)
}

@Test func anImagesTextAlternativeIsEscaped() {
  #expect(
    Img(alt: .text(#"A "cat" & a dog"#), src: "/pets.png").render().html
      == #"<img alt="A &quot;cat&quot; &amp; a dog" src="/pets.png">"#)
}

@Test func aTrueBooleanAttributeIsItsBareName() {
  #expect(
    Input(checked: true, type: .checkbox).render().html == #"<input checked type="checkbox">"#)
}

@Test func aFalseBooleanAttributeWritesNothing() {
  #expect(Input(checked: false, type: .checkbox).render().html == #"<input type="checkbox">"#)
}

@Test func anEnumeratedAttributeWritesItsKeyword() {
  #expect(
    Button(type: .submit, children: ["Send"]).render().html
      == #"<button type="submit">Send</button>"#)
}

@Test func aKeywordWithAHyphenKeepsItsSpelling() {
  #expect(Input(type: .datetimeLocal).render().html == #"<input type="datetime-local">"#)
}

@Test func aLabelRefersToItsControlByOneID() {
  let email: ID = "email"
  let html = Div(children: [
    Label(for: email, children: ["Email"]),
    Input(name: "email", type: .email, id: email),
  ]).render().html
  #expect(
    html
      == #"<div><label for="email">Email</label><input name="email" type="email" id="email"></div>"#
  )
}

@Test func anInterpolatedIDIsWrittenAsItsText() {
  let job = 7
  let row: ID = "job-\(job)"
  #expect(Label(for: row, children: []).render().html == #"<label for="job-7"></label>"#)
}

@Test func aListOfIDsIsSpaceSeparated() {
  #expect(Output(for: ["a", "b"]).render().html == #"<output for="a b"></output>"#)
}

@Test func attributeValuesAndTextAreEscaped() {
  #expect(
    A(href: URLValue(#"/find?q="x"&n=<1>"#), children: ["<x> & y"]).render().html
      == #"<a href="/find?q=&quot;x&quot;&amp;n=&lt;1&gt;">&lt;x&gt; &amp; y</a>"#)
}

@Test func classesAreWrittenSpaceSeparated() {
  #expect(Div(class: ["card", "wide"]).render().html == #"<div class="card wide"></div>"#)
}

@Test func globalAttributesFollowTheElementsOwnInTheInitsOrder() {
  #expect(
    A(
      href: "/", id: "home", class: ["nav"], hidden: true, lang: "en", title: "Home", tabindex: 0,
      dir: .rtl,
      children: []
    ).render().html
      == #"<a href="/" id="home" class="nav" hidden lang="en" title="Home" tabindex="0" dir="rtl"></a>"#
  )
}

@Test func phrasingNestsInAParagraph() {
  let html = P(children: [
    "See ",
    A(href: "/guide", children: [Span(class: ["key"], children: ["the guide"])]),
    ".",
  ]).render().html
  #expect(html == #"<p>See <a href="/guide"><span class="key">the guide</span></a>.</p>"#)
}

@Test func aBlockLinkHoldsFlowInADiv() {
  let html = Div(children: [
    ABlock(href: "/post", children: [H2(children: ["Post"]), P(children: [])])
  ])
  .render().html
  #expect(html == #"<div><a href="/post"><h2>Post</h2><p></p></a></div>"#)
}

@Test func aTextOnlyElementEscapesItsText() {
  #expect(Textarea(text: "a < b & c").render().html == "<textarea>a &lt; b &amp; c</textarea>")
}

@Test func anElementWithNoChildrenThatIsNotVoidWritesItsEndTag() {
  #expect(Iframe(src: "/frame").render().html == #"<iframe src="/frame"></iframe>"#)
}

@Test func aMeterRequiresItsValue() {
  #expect(Meter(value: "0.5", children: []).render().html == #"<meter value="0.5"></meter>"#)
}

@Test func aClassHoldingASpaceIsRefused() {
  let classes: [Class] = ["card wide"]
  let line = #line + 1
  let div = Div(class: classes)
  #expect(missingRefusal(div, line: line, holding: "a Class is one class name") == nil)
}

@Test func anEmptyIDIsRefused() {
  let id: ID = ""
  let line = #line + 1
  let div = Div(id: id)
  #expect(missingRefusal(div, line: line, holding: "an id is one token") == nil)
  #expect(div.render().html == #"<div id=""></div>"#)
}

/// Decision 55.
@Test func aButtonWritesItsCommandAndTheElementItCommands() {
  let page = Div(children: [
    Button(command: .showModal, commandfor: "settings", children: ["Settings"]),
    Button(command: .custom("--save-draft"), commandfor: "settings", children: ["Save"]),
    Dialog(id: "settings", children: ["…"]),
  ])
  #expect(
    page.render().html
      == #"<div><button command="show-modal" commandfor="settings">Settings</button><button command="--save-draft" commandfor="settings">Save</button><dialog id="settings">…</dialog></div>"#
  )
  #expect(page.check() == [])
}

@Test(arguments: ["save", "-save", "--", "--save draft", ""])
func aCustomCommandWithoutItsDashesOrANameOfOneWordIsRefused(name: String) {
  let line = #line + 1
  let button = Button(command: .custom(name), commandfor: "settings", children: ["Save"])
  #expect(
    missingRefusal(
      button, line: line,
      ending:
        #"ButtonCommand.custom("\#(name)"): a custom command begins with "--", as in "--save-draft", and holds no whitespace"#
    ) == nil)
}

@Test func aCommandforNamingNoElementIsRefused() {
  let page = Document(
    lang: "en", head: Head(title: "Settings"),
    body: Body(children: [
      Button(
        command: .showModal, commandfor: "gone", children: ["Open"], fileID: "Pages/Settings.swift",
        line: 12)
    ]))
  #expect(
    page.check().map(\.withValue) == [
      #"Pages/Settings.swift:12: body > button: commandfor names id "gone", which no element has: give the element it means that id, or drop the reference"#
    ])
}
