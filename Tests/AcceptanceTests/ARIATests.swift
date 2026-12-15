import Testing
import TypedHTML

@Test func ariaIsWrittenAfterRoleInTheSpecificationsOrder() {
  let menu: ID = "menu"
  let hint: ID = "hint"
  #expect(
    Button(
      type: .button,
      aria: ARIA(controls: [menu], describedby: [hint], expanded: false, haspopup: .menu),
      children: ["Menu"]
    ).render().html
      == #"<button type="button" aria-controls="menu" aria-describedby="hint" aria-expanded="false" aria-haspopup="menu">Menu</button>"#
  )
}

@Test func aRoleIsWrittenAsItsKeyword() {
  #expect(
    Div(role: .tablist, aria: ARIA(label: "Plans"), children: []).render().html
      == #"<div role="tablist" aria-label="Plans"></div>"#)
}

@Test func aTrueFalseStateWritesOnlyTrue() {
  #expect(
    Div(aria: ARIA(busy: true, modal: false), children: []).render().html
      == #"<div aria-busy="true"></div>"#)
}

@Test func aTristateWritesItsKeyword() {
  #expect(
    Div(role: .checkbox, aria: ARIA(checked: .mixed), children: []).render().html
      == #"<div role="checkbox" aria-checked="mixed"></div>"#)
}

@Test func theCurrentPageAndALiveRegionAreKeywords() {
  #expect(
    A(href: "/", aria: ARIA(current: .page), children: ["Home"]).render().html
      == #"<a href="/" aria-current="page">Home</a>"#)
  #expect(
    P(aria: ARIA(live: .polite, relevant: [.additions, .text]), children: []).render().html
      == #"<p aria-live="polite" aria-relevant="additions text"></p>"#)
}

@Test func anEmptyIDAReferenceNamesIsRefusedAtTheARIA() {
  let line = #line + 1
  let div = Div(aria: ARIA(describedby: [""]), children: [])
  #expect(missingRefusal(div, line: line, holding: "an id is one token") == nil)
}
